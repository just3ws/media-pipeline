# frozen_string_literal: true

class PublishMediaAssetJob < ApplicationJob
  include MediaStaging
  include MediaEnrichmentSteps
  include MediaLaneFailure

  queue_as :media_publish
  limits_concurrency to: 1, key: ->(_asset_id) { PipelineConfigService.publish_concurrency_key }, duration: 1.hour

  retry_on StandardError, wait: :polynomially_longer, attempts: 3 do |job, error|
    asset = MediaAsset.find_by(id: job.arguments.first)
    if asset
      asset.transition_queue_dir!("failed") rescue nil
      asset.update(
        status: :failed,
        error_message: error.message,
        error_context: error.backtrace&.take(15)&.join("\n")
      )
      if (run_id = PanoramicTrailService.latest_run_id(asset))
        PanoramicTrailService.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "publication.execute",
          stage: "publication",
          component: "media-pipeline",
          outcome: "error",
          boundary_uri: "solid_queue://retry_exhausted/PublishMediaAssetJob",
          details: { "error_type" => error.class.name, "reason_code" => "retry_exhausted" }
        )
      end
    end
  end

  def perform(asset_id)
    asset = MediaAsset.find(asset_id)
    return if asset.canceled? || asset.duplicate?
    return if asset.honor_cancellation!
    target = asset.media_target
    working_file = nil
    conditioned_file = nil
    profanity_file = nil
    upload_caption_vtt = asset.transcript_vtt
    run_id = nil

    # Idempotency Guard: if asset has already completed processing
    if asset.processed?
      Rails.logger.info("PublishMediaAssetJob: Asset #{asset.id} (#{asset.filename}) already marked processed.")
      return
    end

    correction_pending = YoutubeMediaCorrectionService.pending?(asset)
    unless asset.enriched? || asset.publishing? || asset.uploaded? ||
        (asset.failed? && (asset.video_id.present? || asset.youtube_upload_session_url.present? || correction_pending))
      Rails.logger.warn("PublishMediaAssetJob: Asset #{asset.id} is not eligible for publication (status: #{asset.status}). Skipping.")
      return
    end

    if (asset.editorial_review_required? || asset.episode_release_evidence_required?) && !asset.editorial_publication_cleared?
      episode_release = asset.episode_release_evidence_required?
      release_codes = EpisodeAutomatedPipelineReleasePolicyService.new.verify(asset, verify_media: false).error_codes if episode_release
      asset.with_lock do
        asset.transition_queue_dir!("blocked")
        reason_code = episode_release ? (release_codes.presence || ["episode_release_clearance_record_failed"]).join(", ") : "publication_review_missing_or_incomplete"
        error_message = episode_release ? "Episode release guard: #{reason_code}." : "Editorial review required before publication."
        event_type = episode_release ? "episode_release_guard" : "editorial_review_required"
        asset.update!(status: :blocked, error_message: error_message, error_context: nil)
        asset.record_event!(event_type, from_status: "enriched", to_status: "blocked",
          details: { "reason_code" => reason_code })
      end
      return
    end

    unresolved_profanity = ProfanityReviewService.unresolved_candidates(asset)
    if unresolved_profanity.any?
      asset.with_lock do
        previous_status = asset.status
        asset.transition_queue_dir!("blocked")
        asset.update!(status: :blocked, error_message: "Profanity review required: confirm F-word candidates and bleep boundaries.", error_context: nil)
        asset.record_event!("profanity_review_required", from_status: previous_status, to_status: "blocked",
          details: { "candidate_count" => unresolved_profanity.length, "confidence_unavailable" => unresolved_profanity.count { |hit| hit.confidence.nil? } })
        if (run_id = PanoramicTrailService.latest_run_id(asset))
          PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id,
            point_id: "editorial.profanity_review_gate", stage: "enrichment",
            component: "publication-guard", outcome: "review_required",
            details: { "eligible_count" => unresolved_profanity.length,
              "reason_code" => "operator_decision_required" })
        end
      end
      return
    end

    auto_grade = asset.sidecar_data.to_h.dig("auto_grade", "overall").to_h
    if auto_grade["score"] == "fail" && !asset.mike_said_so_overridden?("technical_quality_failure")
      reason = auto_grade["summary"].presence || "AV auto-grade reported a technical failure."
      asset.with_lock do
        asset.transition_queue_dir!("blocked")
        asset.update!(status: :blocked, error_message: "Technical quality guard: #{reason}", error_context: nil)
        asset.record_event!("technical_quality_guard", from_status: "enriched", to_status: "blocked",
          details: { "reason_code" => "auto_grade_failed", "explanation" => reason })
      end
      return
    end

    run_id = PanoramicTrailService.ensure_run!(asset: asset, trigger: "publication_job_received")

    if target.test_only? && (!PanoramicTrailService.tracer_run?(asset) || target.slug != "panoramic-view-tracer" || target.default_privacy != "public")
      raise "Test-only target requires a public Panoramic View tracer run and public privacy"
    elsif PanoramicTrailService.tracer_run?(asset) && !target.test_only?
      raise "Panoramic View tracer runs may only publish through a test-only target"
    end

    PanoramicTrailService.with_run_span(run_id, "media.publish_asset", tracer_name: "media-pipeline", attributes: {
      "asset.id" => asset.id,
      "asset.filename" => asset.filename,
      "target.slug" => target.slug,
      "pv.run_id" => run_id,
      "pv.flow_id" => PanoramicTrailService::FLOW_ID
    }) do |span|
      # Quota Pre-flight Check: Proactive check via ledger & cooldown
      upload_required = asset.video_id.blank? && asset.youtube_upload_session_url.blank?
      if YoutubeQuotaService.in_cooldown? || !YoutubeQuotaService.can_afford?(:publish, upload_required: upload_required)
        PanoramicTrailService.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "publication.quota_gate",
          stage: "publication",
          component: "youtube_quota",
          outcome: "deferred",
          details: { "component_status" => "quota_gate" }
        )
        PanoramicTrailService.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "publication.execute",
          stage: "publication",
          component: "media-pipeline",
          outcome: "deferred",
          details: { "component_status" => "quota_gate" }
        )
        defer_due_to_quota!(asset, "Daily YouTube API quota exhausted or in cooldown until 2:00 AM CT")
        return
      end
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "publication.quota_gate",
        stage: "publication",
        component: "youtube_quota",
        outcome: "released",
        details: { "component_status" => "quota_available" }
      )

      # Stage working file locally for upload in publish lane staging dir
      working_file = stage_working_file(asset.file_path, lane: :publish, asset_id: asset.id)

      unless EditorialSidecarReviewService.reviewed_media_matches?(asset, working_file)
        asset.with_lock do
          asset.transition_queue_dir!("blocked")
          asset.update!(status: :blocked, error_message: "Editorial review required: reviewed media or metadata changed.", error_context: nil)
          asset.record_event!("editorial_review_required", details: { "reason_code" => "sidecar_editorial_evidence_mismatch" })
        end
        return
      end

      return if asset.video_id.blank? && !MediaContentIdentityService.register!(asset, working_file)

      return if asset.honor_cancellation!

      # Claim the persisted publishing state only after this job owns the staging slot.
      # A duplicate job that loses the lane lock must not overwrite the active job's state.
      asset.with_lock do
        return if asset.honor_cancellation!

        asset.update!(status: :publishing, error_message: nil, error_context: nil)
      end
      asset.record_event!("publishing_started", from_status: "enriched", to_status: "publishing")
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "publication.execute",
        stage: "publication",
        component: "media-pipeline",
        outcome: "entry"
      )

      # Transcription is required unless the operator recorded the narrow, audited override.
      # All other publication guards remain in force.
      guard_service = MediaPublicationGuardService.new
      transcript_bypassed = guard_service.bypass_active?(asset, MediaPublicationGuardService::TRANSCRIPTION_RULE) ||
        guard_service.bypass_active?(asset, MediaPublicationGuardService::AUDIO_TRANSCRIPTION_BYPASS_RULE)
      if asset.video_id.blank? && !transcript_bypassed
        MediaPublicationContract::Transcript.new(text: asset.transcript_text, vtt: asset.transcript_vtt)
      end

      # 1. Video Upload (or simulation if dry run or already uploaded)
      video_id = asset.video_id
      is_dry_run = PipelineConfigService.dry_run? || asset.sidecar_data&.dig("dry_run") == true

      if video_id.blank?
        if is_dry_run
          video_id = "sim_#{SecureRandom.hex(6)}"
          Rails.logger.info("PublishMediaAssetJob: Dry run active. Simulated upload with video_id=#{video_id}")
          asset.update!(video_id: video_id, status: :uploaded)
          asset.record_event!("uploaded_to_youtube", details: { "video_id" => video_id, "dry_run" => true })
          span.set_attribute("youtube.video_id", video_id)
          span.set_attribute("youtube.dry_run", true)
        else
          client = YoutubeClient.new
          sweep_metadata_pre_publish!(asset)
          metadata = MediaPublicationContract::Metadata.new(
            title: asset.title, description: asset.description.to_s, tags: Array(asset.tags)
          )
          status_payload = {
            privacyStatus: asset.privacy.presence || "unlisted",
            selfDeclaredMadeForKids: false,
            containsSyntheticMedia: contains_synthetic_media?(asset, target)
          }
          if (publish_at = scheduled_publish_at(asset))
            status_payload[:privacyStatus] = "private"
            status_payload[:publishAt] = publish_at.utc.iso8601
          end
          payload = {
            snippet: metadata.youtube_snippet(category_id: target.category_id || "28", default_audio_language: target.default_audio_language),
            status: status_payload
          }

          audio_bypassed = guard_service.bypass_active?(asset, MediaPublicationGuardService::AUDIO_STREAM_RULE) ||
            guard_service.bypass_active?(asset, MediaPublicationGuardService::AUDIO_TRANSCRIPTION_BYPASS_RULE)
          profanity_data = ProfanityReviewService.review_data_for(asset)
          profanity_review = ProfanityReviewService.new(asset.transcript_vtt, review_data: profanity_data)
          selected_bleep_count = profanity_review.matches.count do |hit|
            hit.category == "f_word" && (hit.decision == "bleep" || (hit.auto_bleep && hit.decision != "keep"))
          end
          if !audio_bypassed && selected_bleep_count.positive? && asset.youtube_upload_session_url.present?
            asset.update!(youtube_upload_session_url: nil)
            asset.record_event!("stale_profanity_upload_session_cleared",
              details: { "reason" => "upload_copy_must_include_configured_bleep" })
          end
          conditioning = observe_publication_step(
            asset: asset,
            run_id: run_id,
            point_id: "publication.audio_conditioning",
            component: "audio-conditioning",
            entry_boundary_uri: "subprocess://ffmpeg/audio_conditioning",
            egress_boundary_uri: "subprocess://ffmpeg/audio_conditioning_complete",
            outcome: ->(result) { result.applied ? "transformed" : "skipped" },
            result_details: ->(result) do
              {
                "component_status" => result.reason.to_s,
                "reason_code" => result.reason.to_s
              }
            end
          ) do
            FieldAudioConditioningService.prepare_upload_copy(
              asset: asset,
              target: target,
              working_file: working_file,
              audio_bypassed: audio_bypassed
            )
          end
          if conditioning.reason == "resuming_upload_session" && asset.media_asset_events.where(event_type: "audio_conditioned").exists?
            asset.update!(youtube_upload_session_url: nil)
            asset.record_event!("stale_conditioned_upload_session_cleared",
              details: { "reason" => "ephemeral_conditioned_copy_unavailable" })
            conditioning = FieldAudioConditioningService.prepare_upload_copy(
              asset: asset,
              target: target,
              working_file: working_file,
              audio_bypassed: audio_bypassed
            )
          end
          conditioned_file = conditioning.path if conditioning.applied
          if conditioning.applied
            asset.record_event!("audio_conditioned", details: {
              "preset" => conditioning.preset,
              "video_copy" => true
            })
          elsif conditioning.reason == "ffmpeg_failed"
            asset.record_event!("audio_conditioning_skipped", details: {
              "preset" => conditioning.preset,
              "reason" => conditioning.reason
            })
          end

          begin
            profanity_result = observe_publication_step(
              asset: asset,
              run_id: run_id,
              point_id: "publication.profanity_bleep_render",
              component: "profanity-review",
              entry_boundary_uri: "subprocess://ffmpeg/profanity_bleep",
              egress_boundary_uri: "subprocess://ffmpeg/profanity_bleep_complete",
              outcome: ->(result) { result.applied ? "transformed" : "skipped" },
              result_details: ->(result) do
                { "component_status" => result.reason.to_s, "reason_code" => result.reason.to_s }
              end
            ) do
              profanity_review.prepare_upload_copy(
                asset: asset,
                working_file: conditioning.path,
                audio_bypassed: audio_bypassed
              )
            end
          rescue ProfanityReviewService::BleepError
            PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id,
              point_id: "publication.profanity_bleep_error", stage: "publication",
              component: "profanity-review", outcome: "error",
              details: { "reason_code" => "automatic_bleep_render_failed" })
            raise
          end
          bleep_outcome = if profanity_result.applied
            "transformed"
          elsif %w[audio_bypassed disabled].include?(profanity_result.reason)
            "bypassed"
          else
            "clear"
          end
          PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id,
            point_id: "publication.profanity_bleep", stage: "publication",
            component: "profanity-review", outcome: bleep_outcome,
            details: { "eligible_count" => selected_bleep_count,
              "automatic_candidate_count" => selected_bleep_count,
              "confidence_source" => profanity_data["confidence_source"],
              "reason_code" => profanity_result.applied ? "bleep_rendered" : profanity_result.reason })
          if profanity_result.applied
            profanity_file = profanity_result.path
            upload_caption_vtt = profanity_result.caption_vtt
            asset.record_event!("profanity_bleep_applied", details: {
              "category" => "configured_f_word",
              "count" => profanity_result.matches.length,
              "frequency_hz" => PipelineConfigService.profanity_filter.fetch("beep_frequency_hz", 880).to_i,
              "windows" => profanity_result.matches.map do |hit|
                { "start_s" => hit.start_s, "end_s" => hit.end_s,
                  "confidence_band" => hit.confidence_band, "timing_source" => hit.timing_source }
              end,
              "source_preserved" => true
            })
          elsif profanity_review.matches.any?(&:auto_bleep)
            asset.record_event!("profanity_bleep_skipped", details: {
              "reason" => profanity_result.reason,
              "count" => profanity_review.matches.count(&:auto_bleep)
            })
          end

          upload_progress_bucket = 0
          upload_progress = lambda do |progress|
            values = progress.to_h.symbolize_keys
            confirmed = values.fetch(:bytes_confirmed).to_i
            total = values.fetch(:total_bytes).to_i
            percent = values.fetch(:progress_percent).to_i.clamp(0, 100)
            bucket = percent / 5 * 5
            complete = values[:complete] == true
            next unless complete || (bucket >= 5 && bucket > upload_progress_bucket)

            upload_progress_bucket = bucket if bucket > upload_progress_bucket
            PanoramicTrailService.checkpoint!(
              asset: asset,
              run_id: run_id,
              point_id: "publication.youtube_upload",
              stage: "publication",
              component: "youtube-upload",
              outcome: "progress",
              boundary_role: "checkpoint",
              boundary_uri: "youtube://videos.insert",
              details: {
                "bytes_confirmed" => confirmed,
                "total_bytes" => total,
                "progress_percent" => percent,
                "component_status" => complete ? "upload_acknowledged" : "chunk_confirmed"
              }
            )
          end
          upload_result = observe_publication_step(
            asset: asset,
            run_id: run_id,
            point_id: "publication.youtube_upload",
            component: "youtube-upload",
            entry_boundary_uri: "youtube://videos.insert",
            egress_boundary_uri: ->(response) do
              returned_id = response.to_h["id"] || response.to_h[:id]
              returned_id.present? ? "youtube://videos.insert/#{returned_id}" : "youtube://videos.insert"
            end,
            result_details: ->(_response) { { "component_status" => "upload_acknowledged" } }
          ) do
            client.upload_video(
              profanity_file || conditioning.path,
              payload,
              session_url: asset.youtube_upload_session_url,
              on_progress: upload_progress
            ) do |session_url|
              asset.update_column(:youtube_upload_session_url, session_url)
            end
          end
          video_id = MediaPublicationContract::Upload.from_response(upload_result).video_id

          asset.update!(video_id: video_id, youtube_upload_session_url: nil, status: :uploaded)
          asset.record_event!("uploaded_to_youtube", details: { "video_id" => video_id })
          span.set_attribute("youtube.video_id", video_id)
        end
      end

      return if asset.honor_cancellation!

      unless is_dry_run
        asset.reload
        title_sync = YoutubeTitleSyncService.new.sync!(asset, client: (client ||= YoutubeClient.new),
          remote_video: (defined?(upload_result) ? upload_result : nil), source: "publish_job")
        if title_sync == :review_required
          asset.transition_queue_dir!("blocked")
          asset.update!(status: :blocked, error_message: "Title review required before publication can continue.")
          asset.record_event!("title_review_required", from_status: "publishing", to_status: "blocked",
                              details: { "reason" => "Title changed to a review-required candidate during upload." })
          return
        end
        raise "Cannot reconcile YouTube title (#{title_sync}) for asset ##{asset.id}" if %i[missing_title remote_missing].include?(title_sync)

        if !upload_required && asset.sidecar_data&.dig("sync_metadata") == true && asset.privacy.present?
          client ||= YoutubeClient.new
          client.set_video_privacy(video_id, asset.privacy)
        end
      end

      # 2. Captions Upload
      captions_uploaded = captions_uploaded_for_video?(asset, video_id)
      observe_publication_step(
        asset: asset,
        run_id: run_id,
        point_id: "publication.captions_sync",
        component: "youtube-captions",
        entry_boundary_uri: "youtube://captions",
        egress_boundary_uri: "youtube://captions/confirmed",
        outcome: ->(result) { result == :uploaded ? "exit" : "skipped" },
        result_details: ->(result) do
          { "component_status" => result.to_s,
            "reason_code" => ("no_caption_upload_needed" if result == :skipped) }.compact
        end
      ) do
        if !is_dry_run && upload_caption_vtt.present? && !captions_uploaded
          client ||= YoutubeClient.new
          client.upload_caption(video_id, upload_caption_vtt)
          asset.record_event!("captions_uploaded", details: {
            "video_id" => video_id,
            "profanity_redaction_applied" => upload_caption_vtt != asset.transcript_vtt
          })
          :uploaded
        else
          :skipped
        end
      end

      # 3. Playlist Insertion (supports multi-playlist sidecar override, e.g. UGtastic Archive recovery)
      target_playlist_ids = Array(asset.sidecar_data&.dig("playlist_ids")).map(&:to_s).reject(&:blank?).uniq
      target_playlist_ids = [target.playlist_id] if target_playlist_ids.empty? && target.playlist_id.present?
      observe_publication_step(
        asset: asset,
        run_id: run_id,
        point_id: "publication.playlist_sync",
        component: "youtube-playlist",
        entry_boundary_uri: "youtube://playlistItems",
        egress_boundary_uri: "youtube://playlistItems/confirmed",
        outcome: ->(result) { result == :confirmed ? "exit" : "skipped" },
        result_details: ->(result) do
          { "component_status" => result.to_s,
            "reason_code" => ("no_playlist_sync_needed" if result == :skipped) }.compact
        end
      ) do
        if !is_dry_run && target_playlist_ids.any?
          client ||= YoutubeClient.new
          target_playlist_ids.each do |pl_id|
            next if target_playlist_ids.size == 1 && asset.youtube_playlist_id == pl_id

            unless client.playlist_contains_video?(pl_id, video_id)
              client.add_playlist_item(pl_id, video_id)
            end
          end
          primary_pl = target_playlist_ids.first
          asset.update!(youtube_playlist_id: primary_pl) if asset.youtube_playlist_id != primary_pl
          :confirmed
        else
          :skipped
        end
      end

      # 4. Digital Ephemerality Horizon Sweep
      if !is_dry_run && target.ephemerality_enabled?
        client ||= YoutubeClient.new
        begin
          EphemeralityService.reconcile!(target, client: client)
        rescue StandardError => e
          Rails.logger.warn("PublishMediaAssetJob: Ephemerality reconciliation error: #{e.message}")
        end
      end

      # 5. Cloud Archive Mirror & Local SSD Release
      observe_publication_step(
        asset: asset,
        run_id: run_id,
        point_id: "publication.archive_mirror",
        component: "cloud-archive",
        entry_boundary_uri: "storage://media_archive",
        egress_boundary_uri: "maildir://#{target.slug}/processed",
        result_details: ->(_result) { { "component_status" => "archive_verified" } }
      ) do
        mirror_and_release(asset, target, working_file)
        asset.record_event!("cloud_mirrored_and_released")
        :archived
      end

      # 6. Canonical Site Knowledge System Sync
      sync_result = SiteSyncService.sync_asset!(asset)
      raise SiteSyncService::SyncError, "Site sync did not confirm completion for asset ##{asset.id}" unless sync_result

      transcription_state = if guard_service.bypass_active?(asset, MediaPublicationGuardService::AUDIO_TRANSCRIPTION_BYPASS_RULE)
                              asset.record_event!("canonical_transcription_skipped", details: {
                                "reason" => "operator_bypassed_missing_audio_and_transcription",
                                "override_rule" => MediaPublicationGuardService::AUDIO_TRANSCRIPTION_BYPASS_RULE
                              })
                              :audio_transcription_bypassed
      else
        child_canonical_run_id = nil
        PanoramicTrailService.measure(
          asset: asset,
          run_id: run_id,
          point_id: "transcription.canonical_enqueue",
          stage: "canonical_transcription",
          component: "ztranscribe",
          details: { "source_id" => asset.video_id },
          ingress_boundary_uri: "subprocess://ztranscribe/path_b_canonical",
          egress_boundary_uri: ->(res) { %i[submitted already_registered dry_run].include?(res) ? "subprocess://ztranscribe/canonical_complete" : "subprocess://zdots-brain/ingest-media" },
          result_outcome: lambda { |result|
            if %i[submitted already_registered].include?(result)
              "exit"
            elsif result == :dry_run
              "skipped"
            else
              "degraded"
            end
          },
          result_details: lambda { |result|
            {
              "component_status" => result.to_s,
              "source_id" => asset.video_id,
              "child_run_id" => child_canonical_run_id,
              "disposition" => (%i[submitted already_registered dry_run].include?(result) ? nil : "subprocess_isolated")
            }.compact
          }
        ) do
          enq_result, child_canonical_run_id = PanoramicTrailService.run_subprocess!(
            parent_run_id: run_id,
            parent_checkpoint_id: "transcription.canonical_enqueue",
            asset: asset,
            flow_id: "ztranscribe.v1",
            intent_id: "canonical_knowledge_distillation",
            trigger: "post_publish_canonical_enqueue",
            entry_point_id: "transcription.canonical_ingress",
            entry_stage: "ingress",
            exit_point_id: "canonical_transcription.complete",
            exit_stage: "distillation",
            error_point_id: "transcription.input_error",
            ingress_boundary_uri: "subprocess://ztranscribe/path_b_canonical",
            egress_boundary_uri: "subprocess://ztranscribe/canonical_complete",
            error_boundary_uri: "subprocess://zdots-brain/ingest-media",
            success_predicate: ->(res) { %i[submitted already_registered dry_run].include?(res) }
          ) { CanonicalTranscriptionEnqueueService.enqueue(asset) }
          enq_result
        end
      end
      if %i[submitted already_registered].include?(transcription_state)
        asset.record_event!("canonical_transcription_submitted", details: {
          "source_id" => asset.video_id,
          "result" => transcription_state.to_s
        })
      elsif !%i[dry_run audio_transcription_bypassed].include?(transcription_state)
        asset.record_event!("canonical_transcription_enqueue_failed", details: {
          "source_id" => asset.video_id,
          "result" => transcription_state.to_s
        })
      end

      asset.update!(status: :processed)
      asset.export_sidecar_yaml!
      asset.record_event!("completed", from_status: "publishing", to_status: "processed")
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "publication.complete",
        stage: "publication",
        component: "media-pipeline",
        outcome: "exit",
        boundary_role: "egress",
        boundary_uri: "maildir://#{target.slug}/processed",
        details: { "component_status" => "processed" }
      )

      YoutubeMediaCorrectionService.finalize_pending!(asset: asset, client: client) if
        asset.media_asset_events.exists?(event_type: "youtube_media_correction_queued")

      # 8. Post-Publish Hooks (Patreon companion post generation, zdots bus alerts, catalog sync)
      PostPublishDispatcher.dispatch!(asset, run_id: run_id)

      # Trigger next publish if more enriched assets are available
      PublishDispatchJob.set(wait: 2.seconds).perform_later
    end
  rescue YoutubeClient::QuotaExceededError => e
    record_panoramic_outcome(asset, run_id, "deferred", "quota")
    YoutubeQuotaService.record_cooldown!("upstream_quota_blocked", e.message)
    defer_due_to_quota!(asset, "YouTube Data API quota exceeded: #{e.message}")
  rescue YoutubeClient::UploadSessionExpiredError => e
    record_panoramic_outcome(asset, run_id, "error", e.class.name) if asset
    mark_lane_failed!(asset, e, from_status: "publishing", lane: :publish) if asset
    asset&.record_event!("upload_outcome_ambiguous", from_status: "publishing", to_status: "failed", details: {
      "upload_session_retained" => asset.youtube_upload_session_url.present?,
      "resolution_command" => "mp reconcile upload"
    })
    Rails.logger.error("PublishMediaAssetJob: Asset #{asset&.id} requires remote upload reconciliation: #{e.message}")
  rescue StagingDeferred => e
    record_panoramic_outcome(asset, run_id, "deferred", "staging") if asset
    asset.reload
    if asset.publishing? || asset.uploaded? || asset.processed?
      Rails.logger.info("PublishMediaAssetJob: Asset #{asset.id} staging deferred while another publish owns the asset (#{e.message}). Preserving its state.")
    else
      previous_status = asset.status
      asset.update!(status: :enriched, error_message: nil, error_context: nil)
      asset.record_event!("staging_deferred", from_status: previous_status, to_status: "enriched", details: { "reason" => e.message })
      Rails.logger.info("PublishMediaAssetJob: Asset #{asset.id} staging deferred (#{e.message}). Rescheduling.")
      self.class.set(wait: STAGING_DEFER_WAIT).perform_later(asset.id)
    end
  rescue StandardError => e
    triage = PipelineClassifierService.classify_error_triage(e.message, backtrace: e.backtrace)
    if triage[:decision] == "upstream_quota_blocked" || e.message.include?("quotaExceeded") || e.message.include?("exceeded your")
      record_panoramic_outcome(asset, run_id, "deferred", "quota") if asset
      YoutubeQuotaService.record_cooldown!("upstream_quota_blocked", e.message)
      defer_due_to_quota!(asset, e.message)
      return
    end

    record_panoramic_outcome(asset, run_id, "error", e.class.name) if asset
    mark_lane_failed!(asset, e, from_status: "publishing", lane: :publish)
    raise
  ensure
    FileUtils.rm_f(conditioned_file) if conditioned_file && conditioned_file != working_file
    FileUtils.rm_f(profanity_file) if profanity_file && profanity_file != working_file && profanity_file != conditioned_file
    release_working_file(asset, working_file) if working_file
    scrub_scratch!(asset) if asset
  end

  private

  def observe_publication_step(asset:, run_id:, point_id:, component:, entry_boundary_uri:,
    egress_boundary_uri:, outcome: "exit", result_details: nil)
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: point_id,
      stage: "publication",
      component: component,
      outcome: "entry",
      boundary_role: "ingress",
      boundary_uri: entry_boundary_uri
    )

    result = yield
    duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round(2)
    completed_outcome = outcome.respond_to?(:call) ? outcome.call(result) : outcome
    completed_uri = egress_boundary_uri.respond_to?(:call) ? egress_boundary_uri.call(result) : egress_boundary_uri
    completed_details = result_details.respond_to?(:call) ? result_details.call(result) : result_details
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: point_id,
      stage: "publication",
      component: component,
      outcome: completed_outcome,
      duration_ms: duration_ms,
      boundary_role: "egress",
      boundary_uri: completed_uri,
      details: completed_details.to_h
    )
    result
  rescue StandardError => error
    duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round(2)
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: point_id,
      stage: "publication",
      component: component,
      outcome: "error",
      duration_ms: duration_ms,
      boundary_role: "error",
      boundary_uri: "maildir://#{asset.media_target&.slug || 'global'}/failed/.error.log",
      details: { "error_type" => error.class.name, "reason_code" => "publication_step_failed" }
    )
    raise
  end

  def captions_uploaded_for_video?(asset, video_id)
    asset.media_asset_events.where(event_type: "captions_uploaded")
      .where("details ->> 'video_id' = ?", video_id).exists?
  end

  def contains_synthetic_media?(asset, target)
    target.test_only? || target.youtube_contains_synthetic_media? ||
      asset.sidecar_data.to_h["contains_synthetic_media"] == true ||
      asset.sidecar_data.to_h.dig("episode_release", "policy_id") ==
        EpisodeAutomatedPipelineReleasePolicyService::POLICY_ID
  end

  def record_panoramic_outcome(asset, run_id, outcome, error_type = nil)
    return unless run_id

    details = error_type.present? ? { "error_type" => error_type } : {}
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "publication.execute",
      stage: "publication",
      component: "media-pipeline",
      outcome: outcome,
      details: details
    )
  end

  def defer_due_to_quota!(asset, reason)
    asset.update!(status: :enriched, error_message: reason)
    asset.record_event!("quota_deferred", from_status: "publishing", to_status: "enriched", details: {
      "reason" => reason,
      "resets_at" => YoutubeQuotaService.next_reset_time.iso8601
    })
    Rails.logger.warn("PublishMediaAssetJob: Asset #{asset.id} deferred to enriched queue due to quota. Resumes after 02:00 CT.")
  end

  def mirror_and_release(asset, target, working_file = nil)
    archive_base = PipelineConfigService.archive_base
    unless archive_base.present? && Dir.exist?(archive_base)
      raise IOError, "Archive root is unavailable: #{archive_base.presence || '(not configured)'}"
    end

    target_archive_dir = File.join(archive_base, target.slug, "processed", Time.now.strftime("%Y-%m"))
    FileUtils.mkdir_p(target_archive_dir)

    source_for_mirror = asset.file_path
    archive_dest = File.join(target_archive_dir, asset.filename)
    raise IOError, "Publish master is missing; cannot archive #{asset.filename}" unless source_for_mirror.present? && File.file?(source_for_mirror)

    unless source_for_mirror == archive_dest
      raise IOError, "Archive destination already exists for #{asset.filename}" if File.exist?(archive_dest)

      expected_size = File.size(source_for_mirror)
      # Rename preserves the File Provider item; copying staging back creates a new upload.
      # Fail across filesystems rather than silently falling back to copy-and-delete.
      File.rename(source_for_mirror, archive_dest)
      asset.update_column(:file_path, archive_dest)
      unless File.file?(archive_dest) && File.size(archive_dest) == expected_size
        raise IOError, "Archive verification failed for #{asset.filename}: destination size does not match source"
      end
    end

    archive_sidecar = File.join(target_archive_dir, "#{File.basename(asset.filename, '.*')}.yml")
    asset.export_sidecar_yaml!(archive_sidecar)

    asset.update_column(:file_path, archive_dest)
    ws = GoogleDriveWorkspaceService.new
    ws.write_asset_companion_card!(asset) rescue nil
    ws.send(:evict_file_provider_item, archive_dest) if cloud_backed_path?(archive_dest)
  end

  def sweep_metadata_pre_publish!(asset)
    cleaned_title = MediaPublicationContract::Metadata.sweep_title(asset.title)
    cleaned_desc = MediaPublicationContract::Metadata.sweep_description(asset.description)
    updates = {}
    updates[:title] = cleaned_title if cleaned_title.present? && cleaned_title != asset.title
    updates[:description] = cleaned_desc if cleaned_desc != asset.description.to_s
    return if updates.empty?

    asset.update!(updates)
    asset.record_event!("metadata_swept_pre_publish", details: { "fields" => updates.keys.map(&:to_s) })
  end

  def scheduled_publish_at(asset)
    raw = asset.sidecar_data&.dig("publish_at") || asset.sidecar_data&.dig(:publish_at)
    if raw.present?
      parsed = Time.iso8601(raw.to_s)
      return parsed if parsed > Time.current
    end

    delay_hours = asset.sidecar_data&.dig("publish_delay_hours") || asset.sidecar_data&.dig(:publish_delay_hours)
    return delay_hours.to_f.hours.from_now if delay_hours.present? && delay_hours.to_f.positive?

    nil
  rescue ArgumentError
    nil
  end
end
