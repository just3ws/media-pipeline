# frozen_string_literal: true

class IntelligenceController < ApplicationController
  def search
    query = params[:q].presence || params[:query]
    limit = (params[:limit] || 15).to_i
    target_id = params[:target_id].presence

    results = MediaSearchService.search(query, limit: limit, target_id: target_id)
    render json: {
      query: query,
      total_matches: results.size,
      results: results
    }
  end

  def timeline
    topics = params[:topics].presence || params[:q].presence || params[:query]
    result = TranscriptTimelineService.query(
      topics: topics,
      target_id: params[:target_id].presence,
      target_slug: params[:target].presence,
      from: params[:from].presence,
      to: params[:to].presence,
      max_distance: params[:max_distance].presence,
      limit: (params[:limit] || TranscriptTimelineService::DEFAULT_LIMIT).to_i,
      include_overlaps: params[:include_overlaps].to_s == "true"
    )
    render json: result
  end

  def palette
    q = params[:q].to_s.strip
    assets = palette_assets(q)
    targets = palette_targets(q)
    moments = q.length >= 3 ? palette_moments(q) : []

    render json: {
      query: q,
      assets: assets,
      targets: targets,
      moments: moments,
      docs: palette_docs(q)
    }
  end

  def ask
    question = params[:q].presence || params[:question]
    target_id = params[:target_id].presence

    if question.blank?
      render json: { error: "Question parameter is required" }, status: :unprocessable_content
      return
    end

    intelligence = MediaIntelligenceService.ask(question, target_id: target_id)
    render json: {
      question: question,
      answer: intelligence[:answer],
      citations: intelligence[:citations]
    }
  end

  private

  def palette_assets(query)
    scope = MediaAsset.includes(:media_target)
    assets = if query.blank?
      scope.order(Arel.sql("CASE WHEN status = 'blocked' THEN 0 ELSE 1 END, updated_at DESC")).limit(6)
    elsif (id_match = query.match(/\A#?(\d+)\z/))
      exact = scope.where(id: id_match[1].to_i).to_a
      exact.presence || scope.where("filename ILIKE :q OR title ILIKE :q", q: "%#{ActiveRecord::Base.sanitize_sql_like(query)}%").limit(6)
    else
      pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query)}%"
      scope.where("title ILIKE :q OR filename ILIKE :q OR video_id ILIKE :q", q: pattern)
        .order(updated_at: :desc)
        .limit(6)
    end

    assets.map do |a|
      {
        id: a.id,
        title: a.title.presence || a.filename,
        filename: a.filename,
        status: a.status,
        series_name: a.media_target&.series_name,
        series_slug: a.media_target&.slug,
        video_id: a.video_id,
        recorded_date: a.recorded_at&.strftime("%Y-%m-%d"),
        url: "/media_assets/#{a.id}"
      }
    end
  end

  def palette_targets(query)
    scope = MediaTarget.order(:series_name)
    if query.present?
      pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query)}%"
      scope = scope.where("series_name ILIKE :q OR slug ILIKE :q", q: pattern)
    end
    scope.limit(6).map do |t|
      {
        id: t.id,
        slug: t.slug,
        series_name: t.series_name,
        url: "/media_assets?target_id=#{t.id}"
      }
    end
  end

  def palette_moments(query)
    MediaSearchService.search(query, limit: 4).map do |m|
      secs = m[:start_seconds].to_i
      {
        asset_id: m[:asset_id],
        title: m[:title],
        series_name: m[:series_name],
        timestamp: format("%02d:%02d", secs / 60, secs % 60),
        excerpt: m[:content].to_s.truncate(120),
        url: "/media_assets/#{m[:asset_id]}",
        youtube_url: m[:youtube_url]
      }
    end
  rescue StandardError
    []
  end

  def palette_docs(query)
    return [] unless Rails.env.development? || Rails.env.test?

    needle = query.downcase
    items = []
    Dir.glob(Rails.root.join("docs/audit/*.md").to_s).sort.each do |path|
      slug = File.basename(path, ".md")
      next if needle.present? && !slug.downcase.include?(needle)

      items << { kind: "chapter", title: slug.tr("-", " "), badge: "audit chapter", url: "/_docs/chapters/#{slug}" }
    end
    Dir.glob(Rails.root.join("docs/diagrams/rendered/*.svg").to_s).sort.each do |path|
      slug = File.basename(path, ".svg")
      next if needle.present? && !slug.downcase.include?(needle)

      items << { kind: "diagram", title: slug.tr("-", " "), badge: "SVG diagram", url: "/_docs/diagrams/#{slug}" }
    end
    items.first(8)
  end
end
