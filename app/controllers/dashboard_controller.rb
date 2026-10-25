# frozen_string_literal: true

class DashboardController < ApplicationController
  def index
    @targets = MediaTarget.includes(:media_assets).all
    @counts = MediaAsset.group(:status).count
    @recent_assets = MediaAsset.order(updated_at: :desc).limit(25)
    @catalog_assets = MediaAsset.includes(:media_target).order(recorded_at: :desc, updated_at: :desc).limit(256)

    # Analytics & Distributions
    @assets_by_target = @targets.to_h { |t| [t.series_name, t.media_assets.size] }
    @sync_distribution = MediaAsset.group(:sync_state).count
    @recording_timeline = MediaAsset.where.not(recorded_at: nil).group("DATE(recorded_at)").count
    @total_assets = MediaAsset.count
    @total_transcripts = MediaAsset.where.not(transcript_text: [nil, ""]).count

    # Content & Best Practices Quality Audit
    dash = "%\u2014%"
    @overlength_titles = MediaAsset.where("LENGTH(title) > 100")
    @overlength_descriptions = MediaAsset.where("LENGTH(description) > 5000")
    @em_dash_violations = MediaAsset.where("title LIKE ? OR description LIKE ? OR social_copy LIKE ?", dash, dash, dash)
    @missing_transcripts = MediaAsset.where(status: :processed).where("transcript_text IS NULL OR transcript_text = ''")
    @drifted_assets = MediaAsset.where(sync_state: "drift_detected")
    @audit_score = calculate_audit_score

    # Workshop & Teleprompter
    @recent_versions = MediaAssetVersion.includes(:media_asset).order(created_at: :desc).limit(15)
    @recent_events = MediaAssetEvent.includes(:media_asset).order(created_at: :desc).limit(20)
    @teleprompter_assets = MediaAsset.where.not(transcript_text: [nil, ""]).order(updated_at: :desc).limit(30)
  end

  private

  def calculate_audit_score
    total = MediaAsset.count
    return 100 if total.zero?

    violations = @overlength_titles.count + @overlength_descriptions.count + @em_dash_violations.count
    [((total - violations).to_f / total * 100).round, 0].max
  end
end
