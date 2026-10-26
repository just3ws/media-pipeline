# frozen_string_literal: true

class MediaSearchService
  RRF_K = 60

  class << self
    def search(query, limit: 10, target_id: nil)
      sanitized = query.to_s.strip
      return [] if sanitized.blank?

      # 1. Lexical Search
      lexical_scope = MediaAssetChunk.includes(media_asset: :media_target).lexical_search(sanitized)
      lexical_scope = lexical_scope.joins(:media_asset).where(media_assets: { media_target_id: target_id }) if target_id.present?
      lexical_results = lexical_scope.limit(limit * 2).to_a

      # 2. Vector Search
      query_vector = EmbeddingService.embed(sanitized)
      vector_results = []
      if query_vector.present?
        vector_scope = MediaAssetChunk.includes(media_asset: :media_target).where.not(embedding: nil)
        vector_scope = vector_scope.joins(:media_asset).where(media_assets: { media_target_id: target_id }) if target_id.present?
        vector_results = vector_scope.nearest_neighbors(:embedding, query_vector, distance: "cosine").first(limit * 2)
      end

      # 3. Reciprocal Rank Fusion (RRF)
      scores = {}
      match_types = Hash.new { |h, k| h[k] = Set.new }
      chunks_by_id = {}

      lexical_results.each_with_index do |chunk, rank|
        id = chunk.id
        chunks_by_id[id] = chunk
        match_types[id] << :lexical
        scores[id] = (scores[id] || 0.0) + (1.0 / (RRF_K + rank + 1))
      end

      vector_results.each_with_index do |chunk, rank|
        id = chunk.id
        chunks_by_id[id] = chunk
        match_types[id] << :vector
        scores[id] = (scores[id] || 0.0) + (1.0 / (RRF_K + rank + 1))
      end

      ranked_ids = scores.keys.sort_by { |id| -scores[id] }.first(limit)

      ranked_ids.map do |id|
        chunk = chunks_by_id[id]
        asset = chunk.media_asset
        start_sec = chunk.start_seconds.to_i

        youtube_url = if asset&.video_id.present?
          "https://youtu.be/#{asset.video_id}?t=#{start_sec}s"
        end

        {
          chunk_id: chunk.id,
          asset_id: asset&.id,
          title: asset&.title.presence || asset&.filename,
          video_id: asset&.video_id,
          series_name: asset&.media_target&.series_name,
          start_seconds: chunk.start_seconds,
          end_seconds: chunk.end_seconds,
          content: chunk.content,
          score: scores[id].round(4),
          matches: match_types[id].to_a,
          youtube_url: youtube_url
        }
      end
    end
  end
end
