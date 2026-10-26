# frozen_string_literal: true

class MediaAssetChunk < ApplicationRecord
  belongs_to :media_asset

  has_neighbors :embedding

  validates :chunk_index, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :content, presence: true

  scope :lexical_search, ->(query) {
    sanitized = query.to_s.strip
    return none if sanitized.blank?

    where("search_vector @@ websearch_to_tsquery('english', ?)", sanitized)
      .order(Arel.sql("ts_rank_cd(search_vector, websearch_to_tsquery('english', #{connection.quote(sanitized)})) DESC"))
  }
end
