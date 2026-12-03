# frozen_string_literal: true

module Ztranscribe
  class PanoramicCorrelation < Record
    self.table_name = "panoramic_correlations"

    belongs_to :media_source, class_name: "Ztranscribe::MediaSource", foreign_key: :media_source_id
  end
end
