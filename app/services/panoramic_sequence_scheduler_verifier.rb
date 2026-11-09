# frozen_string_literal: true

class PanoramicSequenceSchedulerVerifier
  class VerificationError < StandardError; end

  class << self
    def verify_current_system!
      config_report = audit_configuration
      evaluation_report = PanoramicMultiPlaylistVerifier.audit_recent(limit: 50)

      all_passed = config_report[:valid] && evaluation_report["violations"].empty?

      {
        "status" => all_passed ? "verified" : "violation_detected",
        "configuration" => config_report,
        "evaluation_audit" => evaluation_report,
        "verified_at" => Time.current.iso8601
      }
    end

    def audit_configuration
      sequence = PipelineConfigService.playlist_sequence
      targets = MediaTarget.where(test_only: false).to_a
      target_slugs = targets.map(&:slug)

      errors = []
      errors << "playlist_sequence cannot be empty" if sequence.empty?
      errors << "playlist_sequence contains duplicates: #{sequence - sequence.uniq}" if sequence.size != sequence.uniq.size

      unconfigured = target_slugs - sequence
      configured_missing_from_db = sequence - target_slugs

      {
        valid: errors.empty?,
        configured_sequence: sequence,
        database_targets: target_slugs,
        unconfigured_targets_falling_back: unconfigured,
        configured_targets_not_in_db: configured_missing_from_db,
        errors: errors
      }
    end

    def prove_scheduling_capabilities!(verbose: false)
      temp_dir = Dir.mktmpdir("panoramic_scheduling_proof")
      temp_state = File.join(temp_dir, "publish_round_robin.json")

      # Create isolated test targets representing different channel profiles
      t_workbench = MediaTarget.create!(slug: "p-workbench", series_name: "Panoramic Workbench", playlist_id: "PL_PW", test_only: true)
      t_flagship = MediaTarget.create!(slug: "p-flagship", series_name: "Panoramic Flagship", playlist_id: "PL_PF", test_only: true)
      t_errata = MediaTarget.create!(slug: "p-errata", series_name: "Panoramic Errata", playlist_id: "PL_PE", test_only: true)
      t_chatty = MediaTarget.create!(slug: "p-chatty", series_name: "Panoramic Chatty Stream", playlist_id: "PL_PC", test_only: true)

      test_targets = [t_workbench, t_flagship, t_errata, t_chatty]

      # Create synthetic videos:
      # Workbench has 1 video
      wb_vid = MediaAsset.create!(media_target: t_workbench, filename: "wb1.mp4", status: :enriched, recorded_at: 1.day.ago)
      # Flagship has 1 video
      flag_vid = MediaAsset.create!(media_target: t_flagship, filename: "fl1.mp4", status: :enriched, recorded_at: 2.days.ago)
      # Errata has 0 videos (empty playlist)
      # Chatty has 3 videos (oldest, middle, newest)
      ch_vid1 = MediaAsset.create!(media_target: t_chatty, filename: "ch1.mp4", status: :enriched, recorded_at: 3.days.ago)
      ch_vid2 = MediaAsset.create!(media_target: t_chatty, filename: "ch2.mp4", status: :enriched, recorded_at: 2.days.ago)
      ch_vid3 = MediaAsset.create!(media_target: t_chatty, filename: "ch3.mp4", status: :enriched, recorded_at: 1.day.ago)

      RoundRobinPublishSelectorService.custom_state_file = temp_state
      RoundRobinPublishSelectorService.reset_state!

      # Simulation: 5 dispatch cycles
      dispatched_order = []
      5.times do |cycle_num|
        candidate = RoundRobinPublishSelectorService.next_candidate!(targets_scope: test_targets)
        break unless candidate

        dispatched_order << candidate
        candidate.update!(status: :processed)
      end

      history = RoundRobinPublishSelectorService.recent_evaluations
      verification = PanoramicMultiPlaylistVerifier.verify_sequence(history, targets: test_targets)

      # Proof assertions:
      assertions = []
      # 1. First two dispatched must be Workbench then Flagship (highest significance)
      first_two_slugs = dispatched_order.first(2).map { |a| a.media_target.slug }
      order_proved = (first_two_slugs == %w[p-workbench p-flagship])
      assertions << { name: "high_significance_priority_precedence", passed: order_proved }

      # 2. Chatty stream cannot publish consecutive videos while other playlists have candidates
      chatty_not_monopolized = (dispatched_order[0] != ch_vid1 && dispatched_order[1] != ch_vid1 && dispatched_order[2] == ch_vid1)
      assertions << { name: "chatty_stream_fair_share_rotation", passed: chatty_not_monopolized }

      # 3. Chatty stream videos published in strict ascending FIFO order
      chatty_vids = dispatched_order.select { |a| a.media_target_id == t_chatty.id }
      fifo_proved = (chatty_vids == [ch_vid1, ch_vid2, ch_vid3])
      assertions << { name: "intra_playlist_fifo_sequence", passed: fifo_proved }

      # 4. Errata was evaluated as NOOP (absence proof)
      errata_noops = history.select { |e| e["target_slug"] == "p-errata" && e["outcome"] == "noop" }
      absence_proved = errata_noops.any? && errata_noops.all? { |e| e["candidate_id"].nil? && e["enriched_count"].zero? }
      assertions << { name: "empty_playlist_noop_absence_proof", passed: absence_proved }

      # 5. Full sequence integrity passed Panoramic verifier
      assertions << { name: "panoramic_ring_sequence_verification", passed: verification["status"] == "verified" }

      all_passed = assertions.all? { |a| a[:passed] }

      report = {
        "status" => all_passed ? "verified" : "proof_failed",
        "scenario" => "Multi-Playlist Fair-Share Scheduling with Configured Significance",
        "dispatched_sequence" => dispatched_order.map { |a| { "id" => a.id, "target" => a.media_target.slug, "title" => a.filename } },
        "total_evaluations" => history.size,
        "selected_evaluations" => history.count { |e| e["outcome"] == "selected" },
        "noop_evaluations" => history.count { |e| e["outcome"] == "noop" },
        "assertions" => assertions,
        "panoramic_audit" => verification,
        "verified_at" => Time.current.iso8601
      }

      puts JSON.pretty_generate(report) if verbose
      report
    ensure
      RoundRobinPublishSelectorService.custom_state_file = nil
      # Cleanup synthetic records and temporary state
      test_targets&.each do |target|
        MediaAsset.where(media_target_id: target.id).delete_all
        target.delete
      end
      FileUtils.rm_rf(temp_dir) if temp_dir
    end
  end
end
