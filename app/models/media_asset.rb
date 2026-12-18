# frozen_string_literal: true

require "digest"

# == Schema Information
#
# Table name: media_assets
#
#  id                  :integer          not null, primary key
#  description         :text
#  error_context       :text
#  error_message       :text
#  file_path           :string
#  file_size_bytes     :integer
#  filename            :string
#  lessons_learned     :text
#  privacy             :string
#  publication_notes   :text
#  published_at        :datetime
#  sidecar_data        :json
#  social_copy         :text
#  status              :string
#  tags                :json
#  title               :string
#  transcript_text     :text
#  transcript_vtt      :text
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  media_target_id     :integer          not null
#  video_id            :string
#  youtube_playlist_id :string
#  youtube_upload_session_url :text
#  panoramic_journey_id :uuid             not null
#
# Indexes
#
#  index_media_assets_on_media_target_id  (media_target_id)
#
# Foreign Keys
#
#  media_target_id  (media_target_id => media_targets.id)
#
class MediaAsset < ApplicationRecord
  include AASM

  COMPANION_EXTENSIONS = %w[
    .yml .yaml .state.json .json .manifest.json .metadata.json
    .vtt .txt .prompt .md .card.md .jpg .jpeg .png .error.log .blocked.json
  ].freeze
  EDITORIAL_WAIVER_TARGETS = %w[phalanx-duel chicago-code-camp].freeze
  SUPERSEDED_REASONS = {
    "legacy" => "[Legacy]",
    "archived" => "[Archived]",
    "rough_cut" => "[Rough Cut]"
  }.freeze

  belongs_to :duplicate_of, class_name: "MediaAsset", optional: true
  belongs_to :superseded_by, class_name: "MediaAsset", optional: true
  has_many :superseded_assets, class_name: "MediaAsset", foreign_key: :superseded_by_id,
           dependent: :nullify, inverse_of: :superseded_by
  belongs_to :media_target, counter_cache: true
  has_one :editorial_review, dependent: :destroy
  has_many :media_asset_events, -> { order(created_at: :asc) }, dependent: :destroy
  has_many :media_asset_versions, -> { order(created_at: :desc) }, dependent: :destroy
  has_many :chunks, class_name: "MediaAssetChunk", dependent: :destroy
  has_neighbors :embedding

  validates :filename, presence: true
  validates :title, length: { maximum: 100 }, allow_blank: true
  validates :description, length: { maximum: 5000 }, allow_blank: true
  validates :superseded_reason, inclusion: { in: SUPERSEDED_REASONS.keys }, allow_blank: true

  before_validation :assign_panoramic_journey_id, on: :create

  after_update :record_version_snapshot, if: :saved_change_to_content?

  aasm column: :status do
    state :staged
    state :hydrating
    state :pending, initial: true
    state :enriching
    state :enriched
    state :publishing
    state :processing # legacy alias for enriching
    state :uploaded
    state :processed
    state :failed
    state :blocked
    state :duplicate
    state :canceled

    event :queue_for_ingest do
      transitions from: [:staged, :failed, :blocked], to: :pending
    end

    event :begin_hydration do
      transitions from: [:staged, :pending, :failed, :blocked], to: :hydrating
    end

    event :finish_hydration do
      transitions from: :hydrating, to: :pending
    end

    event :begin_enrich do
      transitions from: [:pending, :failed, :blocked], to: :enriching
    end

    event :finish_enrich do
      transitions from: [:enriching, :processing], to: :enriched
    end

    event :begin_publish do
      transitions from: [:enriched, :failed, :blocked], to: :publishing
    end

    event :defer_publish do
      transitions from: :publishing, to: :enriched
    end

    event :begin_processing do
      transitions from: [:pending, :blocked, :failed], to: :processing
    end

    event :mark_uploaded do
      transitions from: [:processing, :publishing], to: :uploaded
    end

    event :complete do
      transitions from: [:processing, :publishing, :uploaded], to: :processed
    end

    event :block_quota do
      transitions from: [:processing, :publishing], to: :blocked
    end

    event :fail_processing do
      transitions from: [:processing, :enriching, :publishing, :pending, :uploaded], to: :failed
    end
  end

  scope :queued, -> { where(status: [:pending, :blocked]).order(created_at: :asc) }
  scope :in_flight, -> { where(status: [:hydrating, :processing, :enriching, :publishing]) }
  scope :enrich_in_flight, -> { where(status: [:enriching, :processing]) }
  scope :publish_ready, -> { where(status: :enriched).order(recorded_at: :asc, created_at: :asc) }
  scope :publish_in_flight, -> { where(status: [:publishing, :uploaded]) }

  def self.next_publish_candidate
    RoundRobinPublishSelectorService.peek_candidate
  end
  scope :completed, -> { where(status: :processed) }
  scope :errored, -> { where(status: :failed) }
  scope :evergreen, -> { where(evergreen: true) }

  def reprocess_by_operator!(stage: "metadata", source: "dashboard")
    raise ArgumentError, "Choose metadata or transcription." unless %w[metadata transcription].include?(stage)

    with_lock do
      raise ArgumentError, "Restore canceled assets first; reprocess the canonical asset for duplicates." if canceled? || duplicate?
      raise ArgumentError, "Resolve the requested cancellation before reprocessing." if cancel_requested_at
      raise ArgumentError, "Wait for active work to finish." if %w[hydrating processing enriching publishing uploaded].include?(status)
      attributes = { status: :hydrating, error_message: nil, error_context: nil }
      attributes.merge!(transcript_text: nil, transcript_vtt: nil) if stage == "transcription"
      previous_status = status
      update!(attributes)
      record_event!("operator_reprocess", from_status: previous_status, to_status: "hydrating", details: { "stage" => stage, "source" => source, "video_id_preserved" => video_id.present? })
      PanoramicTrailService.start!(asset: self, actor_kind: "operator", intent_id: "reprocess_media", trigger: "operator_reprocess")
      HydrateMediaAssetJob.perform_later(id)
    end
  end

  def source_storage
    stat = File.stat(file_path.to_s)
    { content_identity: { sha256: content_sha256, duplicate_of_id: duplicate_of_id },
      local_residency: { state: stat.blocks.zero? && stat.size.positive? ? "online_only" : "local",
        device: stat.dev, inode: stat.ino, logical_bytes: stat.size, allocated_bytes: stat.blocks * 512 },
      path: file_path }
  rescue Errno::ENOENT, Errno::EACCES
    { content_identity: { sha256: content_sha256, duplicate_of_id: duplicate_of_id },
      local_residency: { state: "unavailable", device: nil, inode: nil, logical_bytes: nil, allocated_bytes: nil },
      path: file_path }
  end

  def cancel_by_operator!(source: "dashboard", reason: "operator_invalid_recording", checkpoint: false)
    with_lock do
      return if canceled?
      active = %w[hydrating enriching processing publishing uploaded].include?(status)
      if active && !checkpoint
        update!(cancel_requested_at: Time.current, cancel_requested_by: source, cancel_reason: reason)
        record_event!("asset_cancel_requested", from_status: status, to_status: status, details: { "source" => source, "reason_code" => reason })
        return
      end
      raise ArgumentError, "Remote publication requires reconciliation before cancellation." if processed? || video_id.present? || youtube_upload_session_url.present?

      previous_status = status
      data = sidecar_data.to_h.deep_dup
      restore_status = { "hydrating" => "pending", "processing" => "pending", "enriching" => "pending", "publishing" => "enriched" }.fetch(previous_status, previous_status)
      data["cancellation"] = { "previous_status" => restore_status, "source" => source, "reason_code" => reason }
      update!(status: :canceled, sidecar_data: data, error_message: nil, error_context: nil, cancel_requested_at: nil, cancel_requested_by: nil, cancel_reason: nil)
      transition_queue_dir!("canceled")
      PanoramicRun.where(media_asset: self, status: %w[running held]).find_each do |previous_run|
        PanoramicTrailService.checkpoint!(asset: self, run_id: previous_run.id,
          point_id: "lifecycle.operator_cancel", stage: "intake", component: "operator",
          outcome: "canceled", details: { "reason_code" => reason, "disposition" => "canceled" })
      end
      run_id = PanoramicTrailService.start!(asset: self, actor_kind: "operator", intent_id: "cancel_media_publication", trigger: "operator_cancel")
      if run_id
        PanoramicTrailService.checkpoint!(asset: self, run_id: run_id, point_id: "lifecycle.operator_cancel", stage: "intake", component: "operator", outcome: "canceled", details: { "reason_code" => reason, "disposition" => "canceled" })
        PanoramicRun.find(run_id).update!(status: "canceled", completed_at: Time.current)
      end
      record_event!("asset_canceled", from_status: previous_status, to_status: "canceled", details: data["cancellation"])
    end
  end

  def honor_cancellation!
    reload
    return true if canceled?
    return false unless cancel_requested_at

    if video_id.present? || youtube_upload_session_url.present?
      with_lock do
        update!(status: :blocked, error_message: "Cancellation requested: reconcile the remote upload before continuing.")
        record_event!("cancel_reconciliation_required", to_status: "blocked", details: { "reason_code" => "upload_outcome_requires_review" })
      end
    else
      cancel_by_operator!(source: cancel_requested_by, reason: cancel_reason, checkpoint: true)
    end
    true
  end

  def restore_by_operator!(source: "dashboard")
    with_lock do
      raise ArgumentError, "Only canceled assets can be restored." unless canceled?

      previous_status = sidecar_data.to_h.dig("cancellation", "previous_status")
      raise ArgumentError, "Cancellation history is missing." unless %w[staged pending enriched blocked failed].include?(previous_status)

      transition_queue_dir!(previous_status)
      update!(status: previous_status)
      record_event!("asset_restored", from_status: "canceled", to_status: previous_status, details: { "source" => source })
    end
  end

  def complete_cancel_after_remote_upload!(source: "dashboard")
    with_lock do
      unless blocked? && cancel_requested_at && video_id.present? && youtube_upload_session_url.blank?
        raise ArgumentError, "A blocked cancellation with a verified remote video and no active upload session is required."
      end

      data = sidecar_data.to_h.deep_dup
      data["cancellation"] = { "previous_status" => "enriched", "source" => source,
        "reason_code" => cancel_reason || "operator_canceled", "remote_video_retained" => true }
      update!(status: :canceled, sidecar_data: data, error_message: nil, error_context: nil,
        cancel_requested_at: nil, cancel_requested_by: nil, cancel_reason: nil)
      PanoramicRun.where(media_asset: self, status: %w[running held]).find_each do |previous_run|
        PanoramicTrailService.checkpoint!(asset: self, run_id: previous_run.id,
          point_id: "lifecycle.operator_cancel", stage: "publication", component: "operator",
          outcome: "canceled", details: { "reason_code" => data["cancellation"]["reason_code"], "disposition" => "remote_video_retained" })
      end
      run_id = PanoramicTrailService.start!(asset: self, actor_kind: "operator", intent_id: "cancel_media_publication",
        trigger: "operator_cancel_after_upload")
      if run_id
        PanoramicTrailService.checkpoint!(asset: self, run_id: run_id, point_id: "lifecycle.operator_cancel",
          stage: "publication", component: "operator", outcome: "canceled",
          details: { "reason_code" => data["cancellation"]["reason_code"], "disposition" => "remote_video_retained" })
        PanoramicRun.find(run_id).update!(status: "canceled", completed_at: Time.current)
      end
      record_event!("asset_canceled_after_upload", from_status: "blocked", to_status: "canceled",
        details: data["cancellation"].merge("video_id" => video_id))
    end
  end

  def sync_to_youtube!(client: YoutubeClient.new, privacy: nil)
    return false unless video_id.present?

    snippet = {
      "title" => title,
      "description" => description,
      "tags" => Array(tags),
      "categoryId" => media_target&.category_id || "28"
    }
    if media_target&.default_audio_language.present?
      snippet["defaultAudioLanguage"] = media_target.default_audio_language
    end

    status_payload = {
      "privacyStatus" => privacy.presence || self.privacy.presence || media_target&.default_privacy || "unlisted"
    }

    payload = { "snippet" => snippet, "status" => status_payload }
    if recorded_at.present?
      payload["recordingDetails"] = { "recordingDate" => recorded_at.utc.strftime("%Y-%m-%dT%H:%M:%SZ") }
    end

    client.update_video(video_id, payload)
  end

  def approve_title_review!(source: "human")
    return false if canceled? || duplicate? || cancel_requested_at

    review = sidecar_data.to_h.deep_dup
    title_review = review["title_review"] || review[:title_review]
    return false unless title_review.to_h["status"] == "review_required" || title_review.to_h[:status] == "review_required"
    return false if title.blank?

    was_blocked = blocked?
    review["title_review"] = title_review.to_h.stringify_keys.merge(
      "status" => "approved",
      "approved_by" => source,
      "approved_at" => Time.current.iso8601
    )
    release_block = publication_review_hold? && editorial_publication_cleared?
    transition_queue_dir!("enriched") if release_block
    update!(sidecar_data: review, status: (release_block ? :enriched : status), error_message: (release_block ? nil : error_message))
    record_event!("title_review_approved", from_status: (was_blocked ? "blocked" : status), to_status: status, details: { "source" => source })
    if release_block && (run_id = PanoramicTrailService.latest_run_id(self))
      PanoramicTrailService.checkpoint!(
        asset: self,
        run_id: run_id,
        point_id: "enrichment.title_review_gate",
        stage: "enrichment",
        component: "operator",
        outcome: "released",
        boundary_role: "handoff",
        boundary_uri: "maildir://#{media_target&.slug || 'global'}/enriched",
        details: { "decision" => "continue", "disposition" => "title_approved" }
      )
    end
    export_sidecar_yaml! if file_path.present?
    SiteSyncService.sync_asset!(self)
    PublishDispatchJob.perform_later if release_block
    true
  end

  def editorial_review_required?
    return false if mike_said_so_overridden?
    return true if editorial_review&.persisted? && !episode_release_evidence_required?
    return false if editorial_review_waived?
    return true if blocked? && error_message.to_s.start_with?("Editorial review required")
    return true if EDITORIAL_WAIVER_TARGETS.include?(media_target&.slug) &&
      media_asset_events.exists?(event_type: "editorial_review_waived")

    return false if media_target&.synthetic_editorial_bypass?
    return true if super
    return false unless media_target&.editorial_review_required?

    %i[curated_vault solo_desk policy_synthesis].include?(media_target.editorial_tier)
  end

  def mike_said_so_overridden?(category = nil)
    event = media_asset_events.where(event_type: "editorial_override_mike_said_so").reorder(id: :desc).first
    return false unless event

    details = event.details.to_h
    hash_ok = details["target_slug"] == media_target&.slug &&
      details["content_sha256"] == content_sha256 &&
      details["title_sha256"] == Digest::SHA256.hexdigest(title.to_s)
    return false unless hash_ok
    return true if category.nil?

    scope = details.fetch("scope", "all").to_s
    scope == "all" || scope == category.to_s
  end

  def latest_mike_said_so_override
    media_asset_events.where(event_type: "editorial_override_mike_said_so").reorder(id: :desc).first
  end

  def mike_said_so_override!(confirmation:, rationale:, operator: "mike@just3ws.com", channel: "ui", scope: "all", release: true)
    raise ArgumentError, "Confirmation must be exactly 'Mike said so'." unless confirmation.to_s.strip.casecmp("mike said so").zero?
    raise ArgumentError, "An operator rationale is required." if rationale.to_s.strip.empty?
    raise ArgumentError, "Wait for active work to finish before overriding." if %w[hydrating processing enriching publishing uploaded].include?(status)
    raise ArgumentError, "Canceled, duplicate, or un-reconciled upload assets cannot be overridden." if canceled? || duplicate? || cancel_requested_at || youtube_upload_session_url.present?

    allowed_scopes = %w[all editorial_review technical_quality_failure title_review episode_release_evidence].freeze
    normalized_scope = scope.to_s.presence || "all"
    raise ArgumentError, "Invalid override scope: #{normalized_scope}." unless allowed_scopes.include?(normalized_scope)

    now = Time.current
    with_lock do
      record_event!("editorial_override_mike_said_so", from_status: status, to_status: status, details: {
        "overridden_by" => operator.to_s,
        "overridden_at" => now.iso8601(6),
        "confirmation_phrase" => "Mike said so",
        "channel" => channel.to_s,
        "scope" => normalized_scope,
        "rationale" => rationale.to_s.strip,
        "target_slug" => media_target&.slug,
        "content_sha256" => content_sha256,
        "title_sha256" => Digest::SHA256.hexdigest(title.to_s)
      })

      if (run_id = PanoramicTrailService.latest_run_id(self))
        PanoramicTrailService.checkpoint!(
          asset: self,
          run_id: run_id,
          point_id: "enrichment.editorial_review_gate",
          stage: "enrichment",
          component: "operator",
          outcome: "released",
          details: { "decision" => "mike_said_so_override", "disposition" => "overridden" }
        )
      end

      if release && blocked?
        previous_status = status
        transition_queue_dir!("enriched")
        update!(status: :enriched, error_message: nil, error_context: nil)
        record_event!("editorial_override_released", from_status: previous_status, to_status: "enriched", details: {
          "overridden_by" => operator.to_s,
          "overridden_at" => now.iso8601(6),
          "channel" => channel.to_s,
          "rationale" => rationale.to_s.strip
        })
        ActiveRecord.after_all_transactions_commit { PublishDispatchJob.perform_later }
      end
    end
    true
  end

  def episode_release_evidence_required?
    media_target&.slug == "ramblin-aimblin"
  end

  def editorial_review_waived?
    return false unless eligible_for_editorial_waiver?

    event = media_asset_events.where(event_type: "editorial_review_waived").reorder(id: :desc).first
    details = event&.details.to_h
    details.fetch("target_slug", "phalanx-duel") == media_target.slug &&
      details["content_sha256"] == content_sha256 && details["title_sha256"] == Digest::SHA256.hexdigest(title)
  end

  def waive_editorial_review!(rationale:)
    raise ArgumentError, "An operator rationale is required." if rationale.blank?

    with_lock do
      unless publication_review_hold? && eligible_for_editorial_waiver?
        raise ArgumentError, "This asset is outside the configured editorial exception."
      end

      unless editorial_review_waived?
        record_event!("editorial_review_waived", details: {
          "reviewer" => "local_operator", "rationale" => rationale, "target_slug" => media_target.slug, "content_sha256" => content_sha256,
          "title_sha256" => Digest::SHA256.hexdigest(title)
        })
      end
    end
  end

  def editorial_publication_cleared?
    return true if mike_said_so_overridden?

    if episode_release_evidence_required?
      review = editorial_review
      return false unless review&.reviewer == EpisodeAutomatedPipelineReleasePolicyService::REVIEWER

      return EpisodeAutomatedPipelineReleasePolicyService.new.verify(self).clear?
    end

    return true unless editorial_review_required?

    review = editorial_review
    return false unless review&.publication_cleared?

    automated_reviewer = review.reviewer == EpisodeAutomatedPipelineReleasePolicyService::REVIEWER
    if media_target&.editorial_tier == :policy_synthesis || automated_reviewer
      return automated_reviewer && EpisodeAutomatedPipelineReleasePolicyService.new.verify(self).clear?
    end
    if review.reviewer == EditorialSidecarReviewService::REVIEWER
      return EditorialSidecarReviewService.catalog_evidence_current?(self)
    end

    true
  end

  def publication_review_hold?
    blocked? && error_message.to_s.start_with?("Editorial review required", "Title review required", "Profanity review required")
  end

  def complete_editorial_review!(attributes, reviewer:, release: true)
    raise ArgumentError, "Wait for active work to finish before reviewing publication." if %w[hydrating processing enriching publishing uploaded].include?(status)
    raise ArgumentError, "Canceled and duplicate assets cannot be cleared for publication." if canceled? || duplicate? || cancel_requested_at

    review_attributes = attributes.to_h.symbolize_keys
    profanity_cue_reviews = review_attributes.delete(:profanity_cues)
    released = false
    review = nil
    with_lock do
      review = editorial_review || build_editorial_review
      review.assign_attributes(review_attributes)
      review.reviewer = reviewer
      review.reviewed_at = Time.current
      review.save!

      if profanity_cue_reviews.present?
        profanity_data = ProfanityReviewService.apply_review_decisions!(self, profanity_cue_reviews)
        remaining = ProfanityReviewService.unresolved_candidates(self)
        if (run_id = PanoramicTrailService.latest_run_id(self))
          PanoramicTrailService.checkpoint!(asset: self, run_id: run_id,
            point_id: "editorial.profanity_review_gate", stage: "enrichment",
            component: "operator", outcome: remaining.any? ? "review_required" : "confirmed",
            details: { "eligible_count" => Array(profanity_data["matches"]).count { |hit| hit["category"] == "f_word" },
              "operator_bleep_count" => Array(profanity_data["matches"]).count { |hit| hit["category"] == "f_word" && hit["decision"] == "bleep" },
              "operator_keep_count" => Array(profanity_data["matches"]).count { |hit| hit["category"] == "f_word" && hit["decision"] == "keep" },
              "reason_code" => remaining.any? ? "operator_decision_missing" : "operator_decisions_recorded" })
        end
      end

      released = release && publication_review_hold? && editorial_publication_cleared? &&
        sidecar_data.to_h.dig("title_review", "status") != "review_required"
      previous_status = status
      if released
        transition_queue_dir!("enriched")
        update!(status: :enriched, error_message: nil, error_context: nil)
      end
      record_event!("editorial_review_completed", from_status: previous_status, to_status: status,
        details: review.attributes.slice("decision", "recording_quality", "consent_status", "rights_status",
          "sensitive_content_status", "metadata_approved", "reviewer", "reviewed_at"))
      if released && (run_id = PanoramicTrailService.latest_run_id(self))
        PanoramicTrailService.checkpoint!(
          asset: self,
          run_id: run_id,
          point_id: "enrichment.editorial_review_gate",
          stage: "enrichment",
          component: "operator",
          outcome: "released",
          boundary_role: "handoff",
          boundary_uri: "maildir://#{media_target&.slug || 'global'}/enriched",
          details: { "decision" => "continue", "disposition" => "editorial_cleared" }
        )
      end
    end
    PublishDispatchJob.perform_later if released
    review
  end

  def hydration_verified?
    media_asset_events.exists?(event_type: "hydration_completed")
  end

  def update_privacy!(new_privacy, sync_remote: true)
    if video_id.present? && sync_remote
      response = sync_to_youtube!(privacy: new_privacy)
      unless response.is_a?(Hash) && response.dig("status", "privacyStatus") == new_privacy
        raise "YouTube did not confirm #{new_privacy} visibility for video #{video_id}."
      end
    end
    update!(privacy: new_privacy)
    export_sidecar_yaml! if file_path.present?
    SiteSyncService.sync_asset!(self)
    new_privacy
  end

  def mark_duplicate_by_operator!(canonical_asset:, source: "dashboard", client: nil)
    raise ArgumentError, "Choose a canonical asset." unless canonical_asset
    raise ArgumentError, "An asset cannot be its own canonical record." if canonical_asset.id == id

    remote_private = false
    with_lock do
      canonical_asset.reload
      raise ArgumentError, "The canonical asset must belong to the same target." unless canonical_asset.media_target_id == media_target_id
      raise ArgumentError, "The canonical asset is already a duplicate or canceled." if canonical_asset.duplicate? || canonical_asset.canceled?
      raise ArgumentError, "Resolve the canonical asset cancellation before linking a duplicate." if canonical_asset.cancel_requested_at.present?
      raise ArgumentError, "Resolve the YouTube upload session before marking a duplicate." if youtube_upload_session_url.present?
      raise ArgumentError, "This asset is already marked as a duplicate." if duplicate?
      raise ArgumentError, "Canceled assets must be restored before duplicate review." if canceled?
      raise ArgumentError, "Wait for active work to finish before marking a duplicate." if %w[hydrating processing enriching publishing uploaded].include?(status)

      if video_id.present?
        client ||= YoutubeClient.new
        response = client.set_video_privacy(video_id, "private")
        unless response.is_a?(Hash) && response.dig("status", "privacyStatus") == "private"
          raise "YouTube did not confirm that video #{video_id} is private."
        end
        remote_private = true
      end

      previous_status = status
      update!(duplicate_of: canonical_asset, status: :duplicate, privacy: "private", evergreen: false,
        error_message: nil, error_context: nil)
      record_event!("duplicate_marked_by_operator", from_status: previous_status, to_status: "duplicate",
        details: {
          "canonical_asset_id" => canonical_asset.id,
          "source" => source,
          "privacy" => "private",
          "remote_privacy_confirmed" => remote_private,
          "video_id" => video_id
        }.compact)

      run_id = PanoramicTrailService.ensure_run!(asset: self, trigger: "operator_duplicate_marked")
      if run_id
        PanoramicTrailService.checkpoint!(asset: self, run_id: run_id, point_id: "intake.content_identity",
          stage: "hydration", component: "operator", outcome: "duplicate",
          details: { "reason_code" => "operator_confirmed_duplicate", "disposition" => "private" })
      end
    end

    SiteSyncService.sync_asset!(self) if video_id.present?
    remote_private
  end

  def toggle_evergreen!(new_evergreen = !evergreen, sync_remote: true, client: YoutubeClient.new)
    target_bool = ActiveModel::Type::Boolean.new.cast(new_evergreen)

    if video_id.blank?
      update!(evergreen_candidate: target_bool)
      record_event!(target_bool ? "evergreen_candidate_marked" : "evergreen_candidate_removed",
        details: { "evergreen_candidate" => target_bool })
      export_sidecar_yaml! if file_path.present?
      return target_bool
    end

    if target_bool
      raise "Evergreen pinning requires a configured series playlist." unless media_target&.playlist_id.present?
      raise "Evergreen pinning on an existing video requires YouTube confirmation." unless sync_remote

      update!(evergreen_requested: true)
      record_event!("evergreen_pin_requested", details: { "evergreen_requested" => true })
      response = sync_to_youtube!(client: client, privacy: "public")
      unless response.is_a?(Hash) && response.dig("status", "privacyStatus") == "public"
        raise "YouTube did not confirm public visibility for evergreen video #{video_id}."
      end
      sync_playlist_to_youtube!(target_playlist_id: media_target.playlist_id, client: client)
      update!(evergreen: true, evergreen_requested: true, evergreen_candidate: false, privacy: "public")
      record_event!("evergreen_pin_confirmed", details: { "evergreen" => true, "video_id" => video_id })
      export_sidecar_yaml! if file_path.present?
      SiteSyncService.sync_asset!(self)
      return true
    end

    update!(evergreen_requested: false)
    record_event!("evergreen_unpin_requested", details: { "evergreen_requested" => false, "evergreen_confirmed" => evergreen })
    export_sidecar_yaml! if file_path.present?
    false
  end

  def sync_captions_to_youtube!(client: YoutubeClient.new)
    return false unless video_id.present? && transcript_vtt.present?

    client.upload_caption(video_id, transcript_vtt)
  end

  def sync_playlist_to_youtube!(target_playlist_id: nil, client: YoutubeClient.new)
    return false unless video_id.present?

    target_id = target_playlist_id.presence || youtube_playlist_id.presence || media_target&.playlist_id
    return false unless target_id.present?

    client.add_playlist_item(target_id, video_id)
    update!(youtube_playlist_id: target_id)
    true
  end

  def refresh_remote_stats!(client: YoutubeClient.new)
    return false unless video_id.present?

    video = client.get_video(video_id)
    return false unless video

    status_obj = video["status"] || {}
    statistics = video["statistics"] || {}

    remote_privacy = status_obj["privacyStatus"]
    update_columns(
      privacy: remote_privacy.presence || privacy,
      updated_at: Time.current
    )
    {
      video_id: video_id,
      privacy: remote_privacy,
      views: statistics["viewCount"].to_i,
      likes: statistics["likeCount"].to_i,
      comments: statistics["commentCount"].to_i
    }
  end

  def local_sidecar_path
    slug = media_target&.slug.presence || "general"
    stem = File.basename(filename.presence || file_path.presence || "asset_#{id}", ".*")
    File.join(PipelineConfigService.sidecars_dir, slug, "#{stem}.yml")
  end

  def export_sidecar_yaml!(dest_path = nil)
    target_path = dest_path || local_sidecar_path
    return false unless target_path

    payload = {
      "id" => id,
      "video_id" => video_id,
      "title" => title,
      "target" => media_target&.slug,
      "series" => media_target&.series_name,
      "playlist_id" => youtube_playlist_id || media_target&.playlist_id,
      "description" => description,
      "tags" => tags,
      "privacy" => privacy,
      "evergreen" => evergreen,
      "evergreen_requested" => evergreen_requested,
      "evergreen_candidate" => evergreen_candidate,
      "social_copy" => social_copy,
      "publication_notes" => publication_notes,
      "lessons_learned" => lessons_learned,
      "sentiment_analysis" => sidecar_data&.dig("sentiment_analysis"),
      "published_at" => published_at&.iso8601,
      "updated_at" => Time.current.iso8601
    }

    FileUtils.mkdir_p(File.dirname(target_path))
    File.write(target_path, payload.to_yaml)

    if dest_path.present? && target_path != local_sidecar_path
      FileUtils.mkdir_p(File.dirname(local_sidecar_path))
      File.write(local_sidecar_path, payload.to_yaml)
    end

    true
  end

  def transition_queue_dir!(new_queue_name)
    return file_path unless file_path.present? && File.exist?(file_path)

    parent_dir = File.dirname(file_path)
    base_target_dir = File.dirname(parent_dir)
    dest_dir = File.join(base_target_dir, new_queue_name.to_s)
    FileUtils.mkdir_p(dest_dir)

    dest_path = File.join(dest_dir, filename)
    if file_path != dest_path
      FileUtils.mv(file_path, dest_path)
      stem = File.basename(filename, ".*")
      COMPANION_EXTENSIONS.each do |ext|
        [File.join(parent_dir, "#{stem}#{ext}"), File.join(parent_dir, "#{filename}#{ext}")].uniq.each do |sidecar|
          FileUtils.mv(sidecar, File.join(dest_dir, File.basename(sidecar))) if File.exist?(sidecar)
        end
      end
      update!(file_path: dest_path)
    end
    dest_path
  rescue StandardError => e
    Rails.logger.warn("transition_queue_dir!(#{new_queue_name}) error for asset #{id}: #{e.message}")
    file_path
  end

  def human_size
    return "0 B" unless file_size_bytes.to_i.positive?

    units = %w[B KB MB GB TB]
    exp = (Math.log(file_size_bytes) / Math.log(1024)).to_i
    exp = units.length - 1 if exp > units.length - 1
    format("%.2f %s", file_size_bytes.to_f / (1024**exp), units[exp])
  end

  def restore_to_pending!
    raise ArgumentError, "Restore canceled assets explicitly first." if canceled? || duplicate?

    transition_queue_dir!("pending")
    if file_path.present?
      base_target_dir = File.dirname(File.dirname(file_path))
      FileUtils.rm_f(File.join(base_target_dir, "failed", "#{filename}.error.log"))
      FileUtils.rm_f(File.join(base_target_dir, "failed", "#{filename}.state.json"))
      FileUtils.rm_f(File.join(base_target_dir, "blocked", "#{filename}.blocked.json"))
      FileUtils.rm_f(File.join(base_target_dir, "blocked", "#{filename}.state.json"))
    end
  rescue ArgumentError
    raise
  rescue StandardError => e
    Rails.logger.warn("restore_to_pending! error for asset #{id}: #{e.message}")
  end

  def knowledge_payload
    {
      "id" => id,
      "video_id" => video_id,
      "title" => title,
      "series" => media_target&.series_name,
      "target_slug" => media_target&.slug,
      "evergreen" => evergreen,
      "evergreen_requested" => evergreen_requested,
      "evergreen_candidate" => evergreen_candidate,
      "lessons_learned" => lessons_learned,
      "publication_notes" => publication_notes,
      "published_at" => published_at&.iso8601
    }
  end

  def record_event!(event_type, from_status: nil, to_status: nil, duration_ms: nil, details: {})
    media_asset_events.create!(
      event_type: event_type,
      from_status: from_status || status,
      to_status: to_status || status,
      duration_ms: duration_ms,
      details: details,
      created_at: Time.current
    )
  end

  def record_version_snapshot(source: "manual_edit")
    media_asset_versions.create!(
      title: title,
      description: description,
      tags: tags,
      social_copy: social_copy,
      lessons_learned: lessons_learned,
      privacy: privacy,
      source: source,
      created_at: Time.current
    )
  end

  def sentiment_analysis
    sidecar_data&.dig("sentiment_analysis") || {}
  end

  def emotional_tone
    sentiment_analysis["primary_tone"] || "neutral_pragmatic"
  end

  def mindfulness_flag?
    sentiment_analysis["mindfulness_flag"] == true
  end

  def pinnable_candidate?
    sentiment_analysis["pinnable_candidate"] == true
  end

  def frustration_score
    sentiment_analysis.dig("scores", "frustration").to_f
  end

  def insight_score
    sentiment_analysis.dig("scores", "insight").to_f
  end

  def suggested_pinned_comment
    sentiment_analysis["suggested_pinned_comment"]
  end

  def superseded?
    superseded_by_id.present?
  end

  def superseded_label
    SUPERSEDED_REASONS[superseded_reason.to_s]
  end

  def canonical_head
    seen = Set.new([id])
    current = self
    while current.superseded_by_id.present?
      break if seen.include?(current.superseded_by_id)

      seen << current.superseded_by_id
      current = current.superseded_by
      break unless current
    end
    current
  end

  private

  def eligible_for_editorial_waiver?
    EDITORIAL_WAIVER_TARGETS.include?(media_target&.slug) && !media_target.editorial_review_required? &&
      !editorial_review&.persisted? && !canceled? && !duplicate? && cancel_requested_at.nil? && duplicate_of_id.nil? &&
      content_sha256.present? && title.present? && sidecar_data.to_h.dig("title_review", "status") == "approved" &&
      sidecar_data.to_h.dig("auto_grade", "overall", "score") != "fail"
  end

  def assign_panoramic_journey_id
    self.panoramic_journey_id ||= SecureRandom.uuid
  end

  def saved_change_to_content?
    saved_change_to_title? ||
      saved_change_to_description? ||
      saved_change_to_tags? ||
      saved_change_to_social_copy? ||
      saved_change_to_lessons_learned? ||
      saved_change_to_privacy? ||
      saved_change_to_evergreen?
  end
end
