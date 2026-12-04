# frozen_string_literal: true

module Ztranscribe
  class MediaSource < Record
    self.table_name = "media_sources"

    has_many :pipeline_runs, class_name: "Ztranscribe::PipelineRun", foreign_key: :media_source_id, dependent: :destroy
    has_many :panoramic_correlations, class_name: "Ztranscribe::PanoramicCorrelation", foreign_key: :media_source_id, dependent: :destroy

    STAGE_ORDER = %w[primed raw cleaned boundaries distilled timeline diarized embedded published promoted].freeze

    def current_stage
      done = pipeline_runs.select { |r| r.status == "done" && r.chunk_index.nil? }.map(&:stage)
      STAGE_ORDER.reverse_each.find { |s| done.include?(s) } || "-"
    end

    def raw_progress
      windows = pipeline_runs.select { |r| r.stage == "raw" && !r.chunk_index.nil? }
      return nil if windows.empty?

      [windows.count { |r| r.status == "done" }, windows.size]
    end

    def in_flight?
      %w[queued running].include?(ingest_status)
    end
  end
end
