# frozen_string_literal: true

module Ztranscribe
  class PipelineRun < Record
    self.table_name = "pipeline_runs"

    belongs_to :media_source, class_name: "Ztranscribe::MediaSource", foreign_key: :media_source_id

    def read_artifact
      return nil if artifact_path.blank?

      path = File.expand_path(artifact_path)
      return nil unless File.file?(path)

      File.binread(path).force_encoding("UTF-8")
    end
  end
end
