# frozen_string_literal: true

require "json"
require "fileutils"

class RoundRobinPublishSelectorService
  MAX_HISTORY = 100

  class << self
    attr_accessor :custom_state_file

    def next_candidate!(targets_scope: default_targets_scope)
      select_candidate(targets_scope: targets_scope, commit: true)
    end

    def peek_candidate(targets_scope: default_targets_scope)
      select_candidate(targets_scope: targets_scope, commit: false)
    end

    def default_targets_scope
      configured_order = PipelineConfigService.playlist_sequence
      targets = MediaTarget.where(test_only: false).to_a
      targets.sort_by do |target|
        idx = configured_order.index(target.slug)
        idx.nil? ? 9999 + target.id : idx
      end
    end

    def state_file
      return custom_state_file if custom_state_file.present?

      if defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test?
        Rails.root.join("tmp/test_state/publish_round_robin.json").to_s
      else
        File.join(PipelineConfigService.state_dir, "publish_round_robin.json")
      end
    end

    def last_dispatched_target_id
      load_state["last_target_id"] || fallback_target_id
    end

    def recent_evaluations(limit: 50)
      Array(load_state["recent_ring_evaluations"]).last(limit)
    end

    def record_last_dispatched_target_id!(target_id, evaluations: [])
      current = load_state
      existing_history = Array(current["recent_ring_evaluations"])
      combined_history = (existing_history + evaluations).last(MAX_HISTORY)

      payload = {
        "last_target_id" => target_id,
        "last_dispatched_at" => Time.current.iso8601,
        "recent_ring_evaluations" => combined_history
      }
      write_state!(payload)
    end

    def reset_state!
      FileUtils.rm_f(state_file)
    end

    def status_payload
      targets = default_targets_scope.to_a
      last_id = last_dispatched_target_id
      last_target = targets.find { |t| t.id == last_id }

      peeked = peek_candidate(targets_scope: default_targets_scope)
      history = recent_evaluations(limit: 20)

      {
        "last_target_id" => last_id,
        "last_target_slug" => last_target&.slug,
        "next_target_id" => peeked&.media_target_id,
        "next_target_slug" => peeked&.media_target&.slug,
        "ring_targets" => targets.map { |t| { "id" => t.id, "slug" => t.slug, "series_name" => t.series_name } },
        "recent_evaluations" => history,
        "panoramic_verification" => PanoramicMultiPlaylistVerifier.verify_sequence(history, targets: targets)
      }
    end

    private

    def load_state
      return {} unless File.exist?(state_file)

      JSON.parse(File.read(state_file)) rescue {}
    end

    def write_state!(payload)
      FileUtils.mkdir_p(File.dirname(state_file))
      File.write(state_file, JSON.pretty_generate(payload))
    rescue StandardError => e
      Rails.logger.error("RoundRobinPublishSelectorService: Failed to write state file #{state_file}: #{e.message}")
    end

    def fallback_target_id
      MediaAsset.where(status: :processed).order(updated_at: :desc).first&.media_target_id
    end

    def select_candidate(targets_scope:, commit:)
      targets = targets_scope.to_a
      return nil if targets.empty?

      last_id = last_dispatched_target_id
      current_index = targets.find_index { |t| t.id == last_id } || -1

      evaluations = []
      winning_candidate = nil
      winning_target = nil

      (1..targets.size).each do |offset|
        target = targets[(current_index + offset) % targets.size]
        candidate = MediaAsset.where(media_target_id: target.id, status: :enriched)
                              .order(recorded_at: :asc, created_at: :asc, id: :asc)
                              .first

        if candidate
          attempt = {
            "ring_slot" => offset,
            "target_id" => target.id,
            "target_slug" => target.slug,
            "series_name" => target.series_name,
            "outcome" => "selected",
            "candidate_id" => candidate.id,
            "candidate_title" => candidate.title,
            "enriched_count" => MediaAsset.where(media_target_id: target.id, status: :enriched).count,
            "evaluated_at" => Time.current.iso8601
          }
          evaluations << attempt
          Rails.logger.info(
            "RoundRobinPublishSelectorService: [Round-Robin Ring] Target '#{target.slug}' (ID #{target.id}, slot #{offset}/#{targets.size}) " \
            "evaluated: SELECTED candidate Asset ##{candidate.id} (#{candidate.title})."
          )
          winning_candidate = candidate
          winning_target = target
          break
        else
          # Empty playlist: NOOP
          attempt = {
            "ring_slot" => offset,
            "target_id" => target.id,
            "target_slug" => target.slug,
            "series_name" => target.series_name,
            "outcome" => "noop",
            "candidate_id" => nil,
            "candidate_title" => nil,
            "enriched_count" => 0,
            "evaluated_at" => Time.current.iso8601
          }
          evaluations << attempt
          Rails.logger.info(
            "RoundRobinPublishSelectorService: [Round-Robin Ring] Target '#{target.slug}' (ID #{target.id}, slot #{offset}/#{targets.size}) " \
            "evaluated: NOOP (0 enriched videos waiting). Advancing ring sequence."
          )
        end
      end

      if commit
        target_to_record = winning_target&.id || last_id
        record_last_dispatched_target_id!(target_to_record, evaluations: evaluations) if target_to_record
      end

      winning_candidate
    end
  end
end
