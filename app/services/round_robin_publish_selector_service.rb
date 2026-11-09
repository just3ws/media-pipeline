# frozen_string_literal: true

require "json"
require "fileutils"

class RoundRobinPublishSelectorService
  class << self
    def next_candidate!(targets_scope: default_targets_scope)
      select_candidate(targets_scope: targets_scope, commit: true)
    end

    def peek_candidate(targets_scope: default_targets_scope)
      select_candidate(targets_scope: targets_scope, commit: false)
    end

    def default_targets_scope
      MediaTarget.where(test_only: false).order(:id)
    end

    def state_file
      if defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test?
        Rails.root.join("tmp/test_state/publish_round_robin.json").to_s
      else
        File.join(PipelineConfigService.state_dir, "publish_round_robin.json")
      end
    end

    def last_dispatched_target_id
      if File.exist?(state_file)
        begin
          data = JSON.parse(File.read(state_file))
          return data["last_target_id"] if data.is_a?(Hash) && data["last_target_id"].present?
        rescue StandardError => e
          Rails.logger.warn("RoundRobinPublishSelectorService: Failed to parse state file #{state_file}: #{e.message}")
        end
      end

      # Fallback: initialize from the most recently processed asset
      MediaAsset.where(status: :processed).order(updated_at: :desc).first&.media_target_id
    end

    def record_last_dispatched_target_id!(target_id)
      FileUtils.mkdir_p(File.dirname(state_file))
      payload = {
        "last_target_id" => target_id,
        "updated_at" => Time.current.iso8601
      }
      File.write(state_file, JSON.pretty_generate(payload))
    rescue StandardError => e
      Rails.logger.error("RoundRobinPublishSelectorService: Failed to write state file #{state_file}: #{e.message}")
    end

    def reset_state!
      FileUtils.rm_f(state_file)
    end

    private

    def select_candidate(targets_scope:, commit:)
      targets = targets_scope.to_a
      return nil if targets.empty?

      last_id = last_dispatched_target_id
      current_index = targets.find_index { |t| t.id == last_id } || -1

      (1..targets.size).each do |offset|
        target = targets[(current_index + offset) % targets.size]
        candidate = MediaAsset.where(media_target_id: target.id, status: :enriched)
                              .order(recorded_at: :asc, created_at: :asc, id: :asc)
                              .first

        if candidate
          record_last_dispatched_target_id!(target.id) if commit
          return candidate
        end
        # Empty playlists are a NOOP: simply continue round-robin iteration to the next target
      end

      nil
    end
  end
end
