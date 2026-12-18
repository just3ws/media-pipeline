# frozen_string_literal: true

require "fileutils"
require "open3"

class MediaAssetsController < ApplicationController
  before_action :set_media_asset, only: [:recover_interruption, :reprocess, :cancel, :complete_cancel_after_upload, :restore, :show, :edit, :update, :propagate, :verify_sync, :set_privacy, :mark_duplicate, :toggle_evergreen, :complete_editorial_review, :mike_said_so_override, :bypass_publication_guard, :sync_captions, :sync_playlist, :refresh_stats, :reveal_source, :thumbnail, :screencap, :refresh_screencaps]

  def recover_interruption
    MediaInterruptionRecoveryService.call(@media_asset)
    redirect_to @media_asset, notice: "Interrupted work recovered; uncertain uploads require reconciliation."
  rescue ArgumentError => error
    redirect_to @media_asset, alert: error.message
  end

  def reprocess
    @media_asset.reprocess_by_operator!(stage: params.fetch(:stage, "metadata"))
    redirect_to @media_asset, notice: "Explicit reprocessing queued; existing YouTube identity retained."
  rescue ArgumentError => error
    redirect_to @media_asset, alert: error.message
  end

  def cancel
    @media_asset.cancel_by_operator!
    redirect_to @media_asset, notice: (@media_asset.cancel_requested_at ? "Cancellation requested; active work will stop at its next safe checkpoint." : "Asset canceled. Source and history retained.")
  rescue ArgumentError => error
    redirect_to @media_asset, alert: error.message
  end

  def restore
    @media_asset.restore_by_operator!
    redirect_to @media_asset, notice: "Asset restored to its previous queue state."
  rescue ArgumentError => error
    redirect_to @media_asset, alert: error.message
  end

  def complete_cancel_after_upload
    @media_asset.complete_cancel_after_remote_upload!
    redirect_to @media_asset, notice: "Asset canceled. The verified YouTube video and Drive source were retained."
  rescue ArgumentError => error
    redirect_to @media_asset, alert: error.message
  end

  def index
    @scope = MediaAsset.includes(:media_target).order(updated_at: :desc)
    @scope = @scope.where(status: params[:status]) if params[:status].present?

    if params[:target].present?
      target = MediaTarget.find_by(slug: params[:target])
      @scope = target ? @scope.where(media_target_id: target.id) : @scope.none
    end

    if params[:search].present?
      search = params[:search].strip
      pattern = "%#{search}%"
      text_search = MediaAsset.where("title LIKE ? OR filename LIKE ? OR video_id LIKE ?", pattern, pattern, pattern)
      asset_id = search.delete_prefix("#")
      text_search = text_search.or(MediaAsset.where(id: asset_id)) if asset_id.match?(/\A\d+\z/)
      @scope = @scope.merge(text_search)
    end

    @scope = @scope.where.not(transcript_text: [nil, ""]) if params[:transcript] == "present"
    @scope = @scope.where(transcript_text: [nil, ""]) if params[:transcript] == "missing"
    if params[:transcript] == "unverified"
      @scope = @scope.where.not(id: MediaAssetEvent.where(event_type: "transcription_completed").select(:media_asset_id))
    end
    @scope = @scope.where(evergreen_candidate: true, evergreen: false) if params[:evergreen] == "candidate"
    @scope = @scope.where(evergreen: true) if params[:evergreen] == "pinned"

    @assets = @scope.limit(100)
    @youtube_videos_by_id = YoutubeVideo.where(video_id: @assets.filter_map(&:video_id)).index_by(&:video_id)
    @transcript_counts = {
      total: MediaAsset.count,
      present: MediaAsset.where.not(transcript_text: [nil, ""]).count,
      missing: MediaAsset.where(transcript_text: [nil, ""]).count,
      vtt_present: MediaAsset.where.not(transcript_vtt: [nil, ""]).count,
      ztranscribe_runs: MediaAssetEvent.where(event_type: "transcription_completed").distinct.count(:media_asset_id)
    }
    @transcription_events_by_asset = MediaAssetEvent
      .where(media_asset_id: @assets.map(&:id), event_type: "transcription_completed")
      .order(:created_at).group_by(&:media_asset_id).transform_values(&:last)
    respond_to do |format|
      format.html
      format.tsv do
        tsv_data = generate_tsv(@scope.limit(500))
        send_data tsv_data, filename: "media_assets_#{Time.current.strftime('%Y%m%d_%H%M%S')}.tsv", type: "text/tab-separated-values"
      end
    end
  end

  def show
    @prev_asset_id = MediaAsset.where("id < ?", @media_asset.id).order(id: :desc).limit(1).pick(:id)
    @next_asset_id = MediaAsset.where("id > ?", @media_asset.id).order(id: :asc).limit(1).pick(:id)
    @editorial_review = @media_asset.editorial_review || @media_asset.build_editorial_review
    @profanity_review_data = ProfanityReviewService.review_data_for(@media_asset)
    @profanity_matches = ProfanityReviewService.matches_from_data(@profanity_review_data)
    @profanity_filter_config = PipelineConfigService.profanity_filter
    @profanity_bleep_event = @media_asset.media_asset_events
      .where(event_type: "profanity_bleep_applied").order(created_at: :desc, id: :desc).first
    @publication_guard_report = MediaPublicationGuardService.new.call(@media_asset)
    @transcription_event = @media_asset.media_asset_events
      .where(event_type: "transcription_completed").order(created_at: :desc, id: :desc).first
    @transcription_event ||= @media_asset.media_asset_events
      .where(event_type: "transcription_reused").order(created_at: :desc, id: :desc).first
    @duplicate_canonical_candidates = if @media_asset.duplicate? || @media_asset.canceled? || %w[hydrating processing enriching publishing uploaded].include?(@media_asset.status)
      MediaAsset.none
    else
      MediaAsset.where(media_target_id: @media_asset.media_target_id)
        .where.not(id: @media_asset.id)
        .where.not(status: [:duplicate, :canceled])
        .where(cancel_requested_at: nil)
        .order(updated_at: :desc)
        .limit(100)
    end
  end

  def bypass_publication_guard
    PublicationGuardOverrideService.new.call(
      asset: @media_asset,
      rule: guard_override_params.fetch(:rule, ""),
      rationale: guard_override_params.fetch(:rationale, "")
    )
    redirect_to media_asset_path(@media_asset), notice: "Transcription guard bypass recorded. The asset was returned to the publication queue without transcript or captions."
  rescue ArgumentError => error
    redirect_to media_asset_path(@media_asset), alert: "Publication guard was not bypassed: #{error.message}"
  end

  def edit
    @editorial_review = @media_asset.editorial_review || @media_asset.build_editorial_review
  end

  def complete_editorial_review
    @media_asset.complete_editorial_review!(editorial_review_params, reviewer: "local_operator")
    redirect_to media_asset_path(@media_asset), notice: "Editorial review saved. Publication is released only when every required check is cleared."
  rescue ActiveRecord::RecordInvalid, ArgumentError => error
    redirect_to media_asset_path(@media_asset), alert: "Editorial review was not accepted: #{error.message}"
  end

  def mike_said_so_override
    @media_asset.mike_said_so_override!(
      confirmation: params[:confirmation],
      rationale: params[:rationale],
      operator: params[:operator].presence || "mike@just3ws.com",
      channel: "ui",
      scope: params[:scope].presence || "all"
    )
    redirect_to media_asset_path(@media_asset), notice: "Mike said so override recorded and queued for publication."
  rescue ArgumentError => error
    redirect_to media_asset_path(@media_asset), alert: "Override rejected: #{error.message}"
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
      title_review_approved = if commit_action == "approve_title"
        @media_asset.approve_title_review!(source: "dashboard")
      else
        previous_attrs[:title] != @media_asset.title &&
          @media_asset.approve_title_review!(source: "dashboard")
      end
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
      flash[:notice] += " Title review approved; asset released to the publish queue." if title_review_approved
      redirect_to media_asset_path(@media_asset)
    else
      render :edit, status: :unprocessable_content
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

  def set_privacy
    new_privacy = params[:privacy].to_s.downcase
    unless %w[public unlisted private].include?(new_privacy)
      redirect_to media_asset_path(@media_asset), alert: "Invalid privacy setting: #{new_privacy}"
      return
    end

    begin
      @media_asset.update_privacy!(new_privacy, sync_remote: true)
      notice = if @media_asset.video_id.present?
        "YouTube confirmed #{new_privacy.upcase} visibility; the local record and site catalog were updated."
      else
        "Set #{new_privacy.upcase} as the requested privacy for the next upload. No remote video is attached."
      end
      redirect_to media_asset_path(@media_asset), notice: notice
    rescue YoutubeClient::QuotaExceededError => e
      redirect_to media_asset_path(@media_asset), alert: "YouTube did not confirm the visibility change; local privacy remains #{@media_asset.privacy}. Quota exceeded: #{e.message}"
    rescue StandardError => e
      redirect_to media_asset_path(@media_asset), alert: "Visibility operation did not complete cleanly: #{e.message}. Catalog privacy is #{@media_asset.privacy}; run Validate Sync to compare it with YouTube."
    end
  end

  def mark_duplicate
    canonical_asset = MediaAsset.find_by(id: params[:canonical_asset_id], media_target_id: @media_asset.media_target_id)
    raise ArgumentError, "Choose a canonical asset from this target." unless canonical_asset

    remote_private = @media_asset.mark_duplicate_by_operator!(canonical_asset: canonical_asset, source: "dashboard")
    notice = remote_private ? "Video is private on YouTube and linked as a duplicate." : "Asset is private and linked as a duplicate. No YouTube video is attached."
    redirect_to media_asset_path(@media_asset), notice: notice
  rescue ArgumentError => e
    redirect_to media_asset_path(@media_asset), alert: e.message
  rescue SiteSyncService::SyncError => e
    redirect_to media_asset_path(@media_asset), alert: "Duplicate is private and linked, but public site retraction failed: #{e.message}"
  rescue StandardError => e
    redirect_to media_asset_path(@media_asset), alert: "Duplicate action could not be completed: #{e.message}. Check YouTube visibility and the local record before retrying."
  end

  def toggle_evergreen
    target_state = params.key?(:evergreen) ? ActiveModel::Type::Boolean.new.cast(params[:evergreen]) : !@media_asset.evergreen?

    begin
      @media_asset.toggle_evergreen!(target_state, sync_remote: true)
      if @media_asset.video_id.blank?
        redirect_to media_asset_path(@media_asset), notice: (target_state ? "Recorded as an evergreen candidate. It is not pinned until publication and YouTube confirmation." : "Removed evergreen candidate intent.")
      elsif target_state
        redirect_to media_asset_path(@media_asset), notice: "Asset ##{@media_asset.id} pinned as EVERGREEN (stays permanently public in the active series playlist and exempt from rolling horizon retirement)."
      else
        redirect_to media_asset_path(@media_asset), notice: "Asset ##{@media_asset.id} unpin requested. The last confirmed pin remains until the next ephemerality reconciliation."
      end
    rescue YoutubeClient::QuotaExceededError => e
      redirect_to media_asset_path(@media_asset), alert: "YouTube did not confirm the evergreen pin; the confirmed local state was left unchanged. Quota exceeded: #{e.message}"
    rescue StandardError => e
      requested = @media_asset.evergreen_requested? ? "pinned" : "unpinned"
      confirmed = @media_asset.evergreen? ? "pinned" : "unpinned"
      redirect_to media_asset_path(@media_asset), alert: "Evergreen operation did not complete cleanly: #{e.message}. Requested state is #{requested}; last confirmed state is #{confirmed}."
    end
  end

  def sync_captions
    if @media_asset.video_id.blank?
      redirect_to media_asset_path(@media_asset), alert: "Cannot sync captions: video has not been uploaded to YouTube."
      return
    end
    if @media_asset.transcript_vtt.blank?
      redirect_to media_asset_path(@media_asset), alert: "Cannot sync captions: WebVTT transcript is empty."
      return
    end

    begin
      @media_asset.sync_captions_to_youtube!
      redirect_to media_asset_path(@media_asset), notice: "Successfully uploaded WebVTT captions to YouTube video #{@media_asset.video_id}."
    rescue YoutubeClient::QuotaExceededError => e
      redirect_to media_asset_path(@media_asset), alert: "YouTube quota exceeded while uploading captions: #{e.message}"
    rescue StandardError => e
      redirect_to media_asset_path(@media_asset), alert: "Failed to upload captions: #{e.message}"
    end
  end

  def sync_playlist
    if @media_asset.video_id.blank?
      redirect_to media_asset_path(@media_asset), alert: "Cannot sync playlist: video has not been uploaded to YouTube."
      return
    end

    begin
      target_playlist = params[:playlist_id].presence || @media_asset.youtube_playlist_id.presence || @media_asset.media_target&.playlist_id
      if target_playlist.blank?
        redirect_to media_asset_path(@media_asset), alert: "No playlist configured for this target."
        return
      end

      @media_asset.sync_playlist_to_youtube!(target_playlist_id: target_playlist)
      redirect_to media_asset_path(@media_asset), notice: "Added video #{@media_asset.video_id} to playlist #{target_playlist}."
    rescue YoutubeClient::QuotaExceededError => e
      redirect_to media_asset_path(@media_asset), alert: "YouTube quota exceeded while updating playlist: #{e.message}"
    rescue StandardError => e
      redirect_to media_asset_path(@media_asset), alert: "Failed to add to playlist: #{e.message}"
    end
  end

  def refresh_stats
    if @media_asset.video_id.blank?
      redirect_to media_asset_path(@media_asset), alert: "Cannot refresh stats: video has not been uploaded to YouTube."
      return
    end

    begin
      stats = @media_asset.refresh_remote_stats!
      if stats
        redirect_to media_asset_path(@media_asset), notice: "Refreshed YouTube stats: #{stats[:views]} views, #{stats[:likes]} likes, #{stats[:comments]} comments, remote privacy: #{stats[:privacy]}."
      else
        redirect_to media_asset_path(@media_asset), alert: "Could not fetch video stats from YouTube."
      end
    rescue YoutubeClient::QuotaExceededError => e
      redirect_to media_asset_path(@media_asset), alert: "YouTube quota exceeded while fetching stats: #{e.message}"
    rescue StandardError => e
      redirect_to media_asset_path(@media_asset), alert: "Failed to refresh stats: #{e.message}"
    end
  end

  def reveal_source
    recorded_path = @media_asset.file_path.to_s
    return redirect_to(@media_asset, alert: "No last-known source location is recorded for this asset.") if recorded_path.blank?
    return redirect_to(@media_asset, alert: "Show in Finder is available on the Mac running media-pipeline.") unless File.executable?("/usr/bin/open")

    path = File.expand_path(recorded_path)
    allowed_root = source_location_roots.find { |root| path.start_with?("#{root}#{File::SEPARATOR}") }
    return redirect_to(@media_asset, alert: "The recorded location is outside configured media storage roots.") unless allowed_root

    file_present = File.exist?(path)
    target = file_present ? path : nearest_existing_source_directory(File.dirname(path), allowed_root)
    return redirect_to(@media_asset, alert: "The file and its last-known folder are unavailable. Last known location: #{recorded_path}") unless target
    return redirect_to(@media_asset, alert: "The resolved source location is outside configured media storage roots.") unless resolved_source_location_within_root?(target, allowed_root)

    command = file_present ? ["-R", path] : [target]
    pid = Process.spawn("/usr/bin/open", *command, out: File::NULL, err: File::NULL)
    Process.detach(pid)

    notice = if file_present
               "Revealed the last-known file in Finder. If it is cloud-only, open or preview it there to request a download."
    else
               "The file is missing at its last-known location. Opened the nearest existing media folder in Finder."
    end
    redirect_to @media_asset, notice: notice
  rescue SystemCallError => error
    redirect_to @media_asset, alert: "Could not open Finder for the recorded source location: #{error.class.name}."
  end

  def jump
    target_id = params[:id].to_i
    if target_id.positive? && MediaAsset.exists?(target_id)
      redirect_to media_asset_path(target_id)
    else
      redirect_back fallback_location: media_assets_path, alert: "Media asset ##{params[:id]} not found."
    end
  end

  def thumbnail
    asset_id = Integer(@media_asset.id)
    render_cached_frame("thumb_#{asset_id}.jpg", 1.0)
  end

  def screencap
    slot = params[:slot].to_i
    return head(:bad_request) unless (1..6).cover?(slot)

    asset_id = Integer(@media_asset.id)
    duration = @media_asset.duration_seconds.to_f
    timestamp = if duration > 1.0
      raw = ((slot - 0.5) / 6.0) * duration
      raw.clamp(0.5, [duration - 0.5, 0.5].max)
    else
      0.5
    end
    render_cached_frame("screencap_#{asset_id}_slot_#{slot}.jpg", timestamp)
  end

  def refresh_screencaps
    asset_id = Integer(@media_asset.id)
    cache_dir = Rails.root.join("tmp", "thumbnails")
    if File.directory?(cache_dir)
      prefixes = ["thumb_#{asset_id}.jpg", "screencap_#{asset_id}_slot_"]
      Dir.children(cache_dir).each do |entry|
        next unless prefixes.any? { |p| entry.start_with?(p) }

        File.delete(File.join(cache_dir, entry))
      end
    end
    redirect_to media_asset_path(@media_asset, v: Time.current.to_i), notice: "Screencap cache cleared; regenerating frames."
  end

  private

  def render_cached_frame(filename, timestamp_seconds)
    cache_dir = Rails.root.join("tmp", "thumbnails")
    FileUtils.mkdir_p(cache_dir)
    frame_path = cache_dir.join(filename)
    FileUtils.rm_f(frame_path) if params[:refresh].present? || (File.file?(frame_path) && File.size(frame_path).zero?)

    if !File.file?(frame_path) && @media_asset.file_path.present? && File.file?(@media_asset.file_path) && File.size(@media_asset.file_path).positive?
      ffmpeg = PipelineConfigService.ffmpeg_bin
      _out, err, status = Open3.capture3(
        ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
        "-ss", format("%.2f", timestamp_seconds), "-i", @media_asset.file_path,
        "-frames:v", "1", "-update", "1", "-vf", "scale=480:-2", "-q:v", "3", frame_path.to_s
      )
      unless status.success?
        Rails.logger.warn("MediaAssetsController#render_cached_frame failed (asset=#{@media_asset.id}, exit=#{status.exitstatus}): #{err.strip}")
        FileUtils.rm_f(frame_path)
      end
    end

    if File.file?(frame_path) && File.size(frame_path).positive?
      send_data File.binread(frame_path), type: "image/jpeg", disposition: "inline"
    else
      head :not_found
    end
  end

  def source_location_roots
    (PipelineConfigService.intake_roots + [PipelineConfigService.staging_dir]).map do |root|
      File.expand_path(root.to_s).sub(%r{/+\z}, "")
    end.uniq
  end

  def nearest_existing_source_directory(path, allowed_root)
    candidate = File.expand_path(path)
    root = File.expand_path(allowed_root)

    while candidate.start_with?("#{root}#{File::SEPARATOR}") || candidate == root
      return candidate if File.directory?(candidate)
      break if candidate == root

      candidate = File.dirname(candidate)
    end
    nil
  end

  def resolved_source_location_within_root?(path, allowed_root)
    root = File.realpath(allowed_root)
    resolved_path = File.realpath(path)
    resolved_path == root || resolved_path.start_with?("#{root}#{File::SEPARATOR}")
  end

  def set_media_asset
    @media_asset = MediaAsset.find(params[:id])
  end

  def media_asset_params
    p = params.require(:media_asset).permit(
      :title,
      :description,
      :privacy,
      :evergreen_candidate,
      :media_target_id,
      :social_copy,
      :publication_notes,
      :lessons_learned,
      :transcript_text,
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

  def editorial_review_params
    review_params = params.require(:editorial_review)
    permitted = review_params.permit(:decision, :recording_quality, :consent_status,
      :rights_status, :sensitive_content_status, :metadata_approved, :rationale)
    if review_params[:profanity_cues].respond_to?(:each_pair)
      permitted[:profanity_cues] = review_params[:profanity_cues].each_pair.to_h do |match_id, match_params|
        [match_id.to_s, match_params.permit(:decision, :start_s, :end_s).to_h]
      end
    end
    permitted
  end

  def guard_override_params
    params.fetch(:guard, ActionController::Parameters.new).permit(:rule, :rationale)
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
