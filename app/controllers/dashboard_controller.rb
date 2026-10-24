# frozen_string_literal: true

class DashboardController < ApplicationController
  def index
    @targets = MediaTarget.includes(:media_assets).all
    @recent_assets = MediaAsset.order(updated_at: :desc).limit(25)
    @counts = MediaAsset.group(:status).count
  end
end
