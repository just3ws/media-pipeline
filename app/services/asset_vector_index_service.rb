# frozen_string_literal: true

class AssetVectorIndexService
  class << self
    def index_asset!(media_asset)
      chunks_data = TranscriptChunkerService.chunk(media_asset)
      return false if chunks_data.empty?

      # Index individual chunks
      ActiveRecord::Base.transaction do
        media_asset.chunks.destroy_all

        chunks_data.each do |chunk_data|
          vector = EmbeddingService.embed(chunk_data[:content])
          media_asset.chunks.create!(
            chunk_index: chunk_data[:chunk_index],
            start_seconds: chunk_data[:start_seconds],
            end_seconds: chunk_data[:end_seconds],
            content: chunk_data[:content],
            embedding: vector
          )
        end

        # Index overall asset embedding (Title + Description + Spoken excerpt)
        summary_text = [
          media_asset.title,
          media_asset.description,
          media_asset.chunks.first&.content
        ].compact.join("\n\n").truncate(2000)

        asset_vector = EmbeddingService.embed(summary_text)
        media_asset.update_columns(embedding: asset_vector, updated_at: Time.current)
      end

      Rails.logger.info("[AssetVectorIndexService] Successfully indexed asset ##{media_asset.id} (#{media_asset.chunks.count} chunks)")
      true
    rescue StandardError => e
      Rails.logger.error("[AssetVectorIndexService] Failed to index asset ##{media_asset.id}: #{e.message}")
      false
    end

    def index_all_unindexed!
      indexed_count = 0
      MediaAsset.where(embedding: nil).where.not(transcript_text: [nil, ""]).find_each do |asset|
        indexed_count += 1 if index_asset!(asset)
      end
      indexed_count
    end
  end
end
