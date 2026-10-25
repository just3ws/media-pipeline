# frozen_string_literal: true

class DashboardController < ApplicationController
  def index
    @targets = MediaTarget.includes(:media_assets).all
    @recent_assets = MediaAsset.order(updated_at: :desc).limit(25)
    @counts = MediaAsset.group(:status).count
    @assets_by_target = @targets.to_h { |t| [t.series_name, t.media_assets.size] }
    @sync_distribution = MediaAsset.group(:sync_state).count
    @recording_timeline = MediaAsset.where.not(recorded_at: nil).group("DATE(recorded_at)").count
  end
end
