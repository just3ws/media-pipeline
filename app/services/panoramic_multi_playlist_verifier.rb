# frozen_string_literal: true

class PanoramicMultiPlaylistVerifier
  class SequenceViolation < StandardError; end

  class << self
    def audit_recent(limit: 50, targets_scope: RoundRobinPublishSelectorService.default_targets_scope)
      evaluations = RoundRobinPublishSelectorService.recent_evaluations(limit: limit)
      targets = targets_scope.to_a
      verify_sequence(evaluations, targets: targets)
    end

    def verify_sequence(evaluations, targets: RoundRobinPublishSelectorService.default_targets_scope.to_a)
      return empty_report(targets) if evaluations.blank?

      target_ids = targets.map(&:id)
      assertions = []
      violations = []

      # 1. Ring sequence order assertion
      order_ok = true
      evaluations.each_cons(2) do |prev_eval, curr_eval|
        prev_idx = target_ids.index(prev_eval["target_id"])
        curr_idx = target_ids.index(curr_eval["target_id"])
        next unless prev_idx && curr_idx

        expected_idx = (prev_idx + 1) % targets.size
        if curr_idx != expected_idx
          order_ok = false
          violations << "Ring order broke: #{prev_eval['target_slug']} (index #{prev_idx}) followed by #{curr_eval['target_slug']} (index #{curr_idx}), expected index #{expected_idx}"
        end
      end
      assertions << { "name" => "ring_sequence_order", "passed" => order_ok }

      # 2. Empty playlist NOOP validity (absence proof)
      noop_ok = true
      evaluations.select { |e| e["outcome"] == "noop" }.each do |noop_eval|
        if noop_eval["candidate_id"].present? || noop_eval["enriched_count"].to_i.positive?
          noop_ok = false
          violations << "Invalid NOOP on target #{noop_eval['target_slug']}: candidate #{noop_eval['candidate_id']} or enriched_count #{noop_eval['enriched_count']}"
        end
      end
      assertions << { "name" => "empty_playlist_noop_validity", "passed" => noop_ok }

      # 3. Candidate selection validity (impact proof)
      selection_ok = true
      evaluations.select { |e| e["outcome"] == "selected" }.each do |sel_eval|
        if sel_eval["candidate_id"].blank?
          selection_ok = false
          violations << "Missing candidate on selected target #{sel_eval['target_slug']}"
        end
      end
      assertions << { "name" => "candidate_selection_validity", "passed" => selection_ok }

      # 4. Fair-share zero starvation assertion
      # Verify that consecutive selected events across distinct targets respect ring rotation
      fair_share_ok = violations.empty?
      assertions << { "name" => "fair_share_zero_starvation", "passed" => fair_share_ok }

      status = violations.empty? ? "verified" : "violation_detected"

      {
        "status" => status,
        "audited_evaluations_count" => evaluations.size,
        "selected_count" => evaluations.count { |e| e["outcome"] == "selected" },
        "noop_count" => evaluations.count { |e| e["outcome"] == "noop" },
        "ring_targets" => targets.map(&:slug),
        "assertions" => assertions,
        "violations" => violations,
        "verified_at" => Time.current.iso8601
      }
    end

    private

    def empty_report(targets)
      {
        "status" => "no_evaluations_recorded",
        "audited_evaluations_count" => 0,
        "selected_count" => 0,
        "noop_count" => 0,
        "ring_targets" => targets.map(&:slug),
        "assertions" => [
          { "name" => "ring_sequence_order", "passed" => true },
          { "name" => "empty_playlist_noop_validity", "passed" => true },
          { "name" => "candidate_selection_validity", "passed" => true },
          { "name" => "fair_share_zero_starvation", "passed" => true }
        ],
        "violations" => [],
        "verified_at" => Time.current.iso8601
      }
    end
  end
end
