# frozen_string_literal: true

class MediaAssetsController < ApplicationController
  before_action :set_media_asset, only: [:show, :edit, :update, :propagate]

  def index
    @scope = MediaAsset.includes(:media_target).order(updated_at: :desc)
    @scope = @scope.where(status: params[:status]) if params[:status].present?

    if params[:target].present?
      target = MediaTarget.find_by(slug: params[:target])
      @scope = target ? @scope.where(media_target_id: target.id) : @scope.none
    end

    if params[:search].present?
      pattern = "%#{params[:search]}%"
      @scope = @scope.where("title LIKE ? OR filename LIKE ?", pattern, pattern)
    end

    @assets = @scope.limit(100)

    respond_to do |format|
      format.html
      format.tsv do
        tsv_data = generate_tsv(@scope.limit(500))
        send_data tsv_data, filename: "media_assets_#{Time.current.strftime('%Y%m%d_%H%M%S')}.tsv", type: "text/tab-separated-values"
      end
    end
  end

  def show
  end

  def edit
  end

  def update
    previous_attrs = {
      title: @media_asset.title,
      description: @media_asset.description,
      tags: @media_asset.tags,
      privacy: @media_asset.privacy
    }

    commit_action = params[:commit_action].presence || (params[:commit]&.include?("Push") ? "save_and_push" : "save_local")

    if @media_asset.update(media_asset_params)
      sync_message = nil

      if @media_asset.video_id.present?
        if commit_action == "save_and_push"
          begin
            @media_asset.sync_to_youtube!
            sync_message = "Propagated updates to YouTube (video #{@media_asset.video_id})."
          rescue StandardError => e
            sync_message = "Local changes saved, but YouTube sync failed: #{e.message}"
          end
        else
          sync_message = "Saved locally. YouTube video #{@media_asset.video_id} was not updated (use 'Save & Push to YouTube Now' or 'Propagate' when ready)."
        end
      else
        sync_message = "Saved pre-flight metadata. Pipeline will preserve your custom settings when processing begins."
      end

      # Update sidecar on disk and sync to canonical static site knowledge system
      @media_asset.export_sidecar_yaml! if @media_asset.file_path.present?
      SiteSyncService.sync_asset!(@media_asset)

      flash[:notice] = ["Asset ##{@media_asset.id} saved cleanly.", sync_message].compact.join(" ")
      redirect_to media_asset_path(@media_asset)
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def propagate
    if @media_asset.video_id.blank?
      redirect_to media_asset_path(@media_asset), alert: "Cannot propagate: video has not been uploaded to YouTube yet."
      return
    end

    begin
      @media_asset.sync_to_youtube!
      @media_asset.export_sidecar_yaml! if @media_asset.file_path.present?
      SiteSyncService.sync_asset!(@media_asset)
      redirect_to media_asset_path(@media_asset), notice: "Successfully propagated title, description, and tags to YouTube!"
    rescue StandardError => e
      redirect_to media_asset_path(@media_asset), alert: "Failed to propagate to YouTube: #{e.message}"
    end
  end

  def verify_sync
    res = SyncValidatorService.validate_asset(@media_asset)
    if res[:status] == "in_sync"
      redirect_to media_asset_path(@media_asset), notice: "Verified: local asset and YouTube video are in complete sync."
    elsif res[:status] == "drift_detected"
      redirect_to media_asset_path(@media_asset), alert: "Drift detected between local database and YouTube: #{res[:diffs].join(', ')}."
    else
      redirect_to media_asset_path(@media_asset), alert: "Sync verification result: #{res[:status]} (#{res[:error] || res[:diffs]&.join(', ')})"
    end
  end

  private

  def set_media_asset
    @media_asset = MediaAsset.find(params[:id])
  end

  def media_asset_params
    p = params.require(:media_asset).permit(
      :title,
      :description,
      :privacy,
      :media_target_id,
      :social_copy,
      :publication_notes,
      :lessons_learned,
      :published_at,
      :tags_list,
      tags: []
    )
    if p[:tags_list].present?
      p[:tags] = p[:tags_list].split(",").map(&:strip).reject(&:blank?)
      p.delete(:tags_list)
    end
    p
  end

  def youtube_metadata_changed?(prev)
    prev[:title] != @media_asset.title ||
      prev[:description] != @media_asset.description ||
      prev[:tags] != @media_asset.tags ||
      prev[:privacy] != @media_asset.privacy
  end

  def generate_tsv(records)
    rows = []
    rows << %w[ID STATUS TARGET VIDEO_ID UPDATED_AT TITLE LESSONS_LEARNED SOCIAL_COPY].join("\t")

    records.each do |a|
      title = (a.title || a.filename).to_s.gsub(/[\r\n\t]/, " ")
      lessons = (a.lessons_learned || "").to_s.gsub(/[\r\n\t]/, " ")
      social = (a.social_copy || "").to_s.gsub(/[\r\n\t]/, " ")

      rows << [
        a.id,
        a.status,
        a.media_target&.slug || "unknown",
        a.video_id || "none",
        a.updated_at.strftime("%Y-%m-%d %H:%M"),
        title,
        lessons,
        social
      ].join("\t")
    end

    rows.join("\n")
  end
end
