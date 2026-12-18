# frozen_string_literal: true

require_relative "../services/episode_automated_pipeline_release_policy_service"

class EnrichMediaAssetJob < ApplicationJob
  include MediaStaging
  include MediaEnrichmentSteps
  include MediaLaneFailure

  queue_as :media_processing
  limits_concurrency to: PipelineConfigService.concurrency_limit, key: ->(_asset_id) { PipelineConfigService.concurrency_key }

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
          point_id: "enrichment.process",
          stage: "enrichment",
          component: "media-pipeline",
          outcome: "error",
          boundary_uri: "solid_queue://retry_exhausted/EnrichMediaAssetJob",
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

    if asset.pending? && !asset.hydration_verified?
      asset.with_lock do
        if asset.pending? && !asset.hydration_verified?
          run_id = PanoramicTrailService.ensure_run!(asset: asset, trigger: "enrichment_waiting_for_hydration")
          asset.transition_queue_dir!("hydrating")
          asset.begin_hydration!
          asset.record_event!("hydration_required", from_status: "pending", to_status: "hydrating")
          HydrateMediaAssetJob.perform_later(asset.id)
          PanoramicTrailService.checkpoint!(
            asset: asset,
            run_id: run_id,
            point_id: "enrichment.wait_for_hydration",
            stage: "enrichment",
            component: "media-pipeline",
            outcome: "deferred",
            details: { "component_status" => "hydration_queued" }
          )
        end
      end
      return
    end

    # Guard: if already enriched, dispatched or processed
    if asset.enriched? || asset.publishing? || asset.uploaded? || asset.processed?
      Rails.logger.info("EnrichMediaAssetJob: Asset #{asset.id} (#{asset.filename}) already enriched/processed (status: #{asset.status}). Skipping.")
      PublishDispatchJob.perform_later
      return
    end

    run_id = PanoramicTrailService.ensure_run!(asset: asset, trigger: "enrichment_job_received")
    PanoramicTrailService.with_run_span(run_id, "media.enrich_asset", tracer_name: "media-pipeline", attributes: {
      "asset.id" => asset.id,
      "asset.filename" => asset.filename,
      "target.slug" => target.slug,
      "pv.run_id" => run_id,
      "pv.flow_id" => PanoramicTrailService::FLOW_ID
    }) do |_span|
      asset.with_lock do
        return if asset.honor_cancellation!

        asset.update!(status: :processing, error_message: nil, error_context: nil)
      end
      asset.transition_queue_dir!("processing")
      asset.record_event!("enrichment_started", from_status: "pending", to_status: "processing")
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "enrichment.process",
        stage: "enrichment",
        component: "media-pipeline",
        outcome: "entry"
      )

      # Stage cloud storage files locally in enrich lane staging dir
      working_file = stage_working_file(asset.file_path, lane: :enrich, asset_id: asset.id)

      return unless MediaContentIdentityService.register!(asset, working_file)

      return if asset.honor_cancellation!

      # 1. Inspect companion sidecars
      sidecar_data = load_sidecar(working_file)
      sidecar_data = load_sidecar(asset.file_path) if sidecar_data.blank?
      if sidecar_data.present?
        asset.update!(sidecar_data: sidecar_data)
        existing_vid = sidecar_data["video_id"].presence || sidecar_data["existing_video_id"].presence
        if asset.video_id.blank? && existing_vid.present?
          asset.update!(video_id: existing_vid)
          asset.record_event!("existing_video_bound", details: { "video_id" => existing_vid, "source" => "sidecar" })
        end
      end

      # 2. Extract EXIF, Geolocation, and duration
      exif = VideoMetadataExtractor.extract(working_file)
      lat = exif[:latitude].presence || sidecar_data&.dig("latitude")
      lng = exif[:longitude].presence || sidecar_data&.dig("longitude")
      alt = exif[:altitude].presence || sidecar_data&.dig("altitude")
      archival_date = sidecar_data[:recorded_at] if sidecar_data.dig(:recovery_provenance, :manifest) == "config/ugtastic_recovery_manifest.yml"
      rec = archival_date.presence || exif[:recorded_at].presence || sidecar_data&.dig("recorded_at") || asset.created_at

      asset.update!(
        latitude: lat,
        longitude: lng,
        altitude: alt,
        recorded_at: rec,
        duration_seconds: exif[:duration_seconds],
        exif_metadata: exif[:exif_metadata]
      )
      if lat.present?
        asset.record_event!("geolocation_extracted", details: {
          "latitude" => lat,
          "longitude" => lng,
          "recorded_at" => rec
        })
      end

      # 3. Audio Extraction & 4. Transcription Resumption Guard
      sidecar_review = EditorialSidecarReviewService.new
      transcript =
        if asset.transcript_text.present? && asset.transcript_vtt.present? &&
           asset.transcript_text.split.size >= VideoTitleCurationService::MINIMUM_TRANSCRIPT_WORDS
          Rails.logger.info("EnrichMediaAssetJob: Asset #{asset.id} already has completed transcription. Reusing.")
          asset.record_event!("transcription_reused", details: { "chars" => asset.transcript_text.length })
          PanoramicTrailService.checkpoint!(
            asset: asset,
            run_id: run_id,
            point_id: "transcription.local.ztranscribe",
            stage: "local_transcription",
            component: "ztranscribe",
            outcome: "reused",
            details: {
              "characters" => asset.transcript_text.length,
              "words" => asset.transcript_text.split.size,
              "vtt_present" => true
            }
          )
          { text: asset.transcript_text, vtt: asset.transcript_vtt }
        elsif (attested = sidecar_review.transcript_for(asset))
          asset.update!(transcript_text: attested.fetch(:text), transcript_vtt: attested.fetch(:vtt))
          sidecar_data = { title: attested.fetch(:title) }.with_indifferent_access.merge(sidecar_data.to_h)
          asset.record_event!("editorial_captions_reused")
          PanoramicTrailService.checkpoint!(
            asset: asset, run_id: run_id, point_id: "transcription.local.ztranscribe",
            stage: "local_transcription", component: "editorial-sidecar-contract", outcome: "reused",
            details: {
              "characters" => attested.fetch(:text).length,
              "words" => attested.fetch(:text).split.size,
              "vtt_present" => true
            }
          )
          attested
        elsif (episode_transcript = EpisodeAutomatedPipelineReleasePolicyService.new.transcript_for(asset))
          asset.update!(transcript_text: episode_transcript.fetch(:text), transcript_vtt: episode_transcript.fetch(:vtt))
          asset.record_event!("episode_captions_reused", details: {
            "policy_id" => EpisodeAutomatedPipelineReleasePolicyService::POLICY_ID,
            "characters" => episode_transcript.fetch(:text).length,
            "words" => episode_transcript.fetch(:text).split.size
          })
          PanoramicTrailService.checkpoint!(
            asset: asset, run_id: run_id, point_id: "transcription.local.ztranscribe",
            stage: "local_transcription", component: "episode-caption-contract", outcome: "reused",
            details: { "policy_id" => EpisodeAutomatedPipelineReleasePolicyService::POLICY_ID, "vtt_present" => true }
          )
          episode_transcript
        else
          wav_path = PanoramicTrailService.measure(
            asset: asset,
            run_id: run_id,
            point_id: "transcription.audio.extract",
            stage: "local_transcription",
            component: "ffmpeg",
            details: { "component_status" => "extracting_audio" },
            result_details: ->(_path) { { "component_status" => "audio_extracted" } }
          ) do
            extract_audio(working_file)
          end
          asset.record_event!("audio_extracted", details: { "wav_path" => wav_path })

          t_data = PanoramicTrailService.measure(
            asset: asset,
            run_id: run_id,
            point_id: "transcription.local.ztranscribe",
            stage: "local_transcription",
            component: "ztranscribe",
            details: { "engine" => "ztranscribe", "profile" => PipelineConfigService.transcription_profile },
            ingress_boundary_uri: "subprocess://ztranscribe/path_a_wav",
            egress_boundary_uri: "subprocess://ztranscribe/fast_complete",
            error_boundary_uri: "subprocess://ztranscribe/stt_error",
            result_details: lambda { |result|
              {
                "characters" => result[:text].to_s.length,
                "words" => result[:text].to_s.split.size,
                "vtt_present" => result[:vtt].present?,
                "child_run_id" => result[:child_run_id]
              }.compact
            }
          ) do
            stt_result, child_run_id = PanoramicTrailService.run_subprocess!(
              parent_run_id: run_id,
              parent_checkpoint_id: "transcription.local.ztranscribe",
              asset: asset,
              flow_id: "ztranscribe.v1",
              intent_id: "fast_wav_transcription",
              trigger: "enrichment_local_stt",
              entry_point_id: "transcription.fast_ingress",
              entry_stage: "ingress",
              exit_point_id: "transcription.fast_complete",
              exit_stage: "inference",
              error_point_id: "transcription.stt_error",
              ingress_boundary_uri: "subprocess://ztranscribe/path_a_wav",
              egress_boundary_uri: "subprocess://ztranscribe/fast_complete",
              error_boundary_uri: "subprocess://ztranscribe/stt_error"
            ) { transcribe_audio(wav_path, target) }
            stt_result.merge(child_run_id: child_run_id)
          end
          asset.update!(
            transcript_text: t_data[:text],
            transcript_vtt: t_data[:vtt]
          )
          asset.record_event!("transcription_completed", details: {
            "engine" => "ztranscribe",
            "profile" => t_data[:profile] || PipelineConfigService.transcription_profile,
            "chars" => t_data[:text]&.length,
            "words" => t_data[:text].to_s.split.size
          })
          t_data
        end

      profanity_review = if transcript[:confidence_json].present?
        ProfanityReviewService.build_review_data(transcript[:vtt], confidence_json: transcript[:confidence_json])
      else
        ProfanityReviewService.review_data_for(asset)
      end
      asset.update!(sidecar_data: asset.sidecar_data.to_h.merge("profanity_review" => profanity_review))
      transcript = transcript.merge(profanity_review_data: profanity_review)
      profanity_matches = ProfanityReviewService.matches_from_data(profanity_review)
      unresolved_f_words = ProfanityReviewService.unresolved_candidates(asset)
      confidence_counts = profanity_matches.group_by(&:confidence_band).transform_values(&:length)
      automatic_f_words = profanity_matches.count(&:auto_bleep)
      token_timed_matches = profanity_matches.count { |hit| hit.timing_source == "whisper_token_timestamps" }
      PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id,
        point_id: "transcription.profanity_detection", stage: "local_transcription",
        component: "profanity-review", outcome: profanity_matches.any? ? "flagged" : "clear",
        details: { "eligible_count" => profanity_matches.length,
          "confidence_source" => profanity_review["confidence_source"],
          "high_confidence_count" => confidence_counts.fetch("high", 0),
          "medium_confidence_count" => confidence_counts.fetch("medium", 0),
          "low_confidence_count" => confidence_counts.fetch("low", 0),
          "token_timing_count" => token_timed_matches,
          "estimated_timing_count" => profanity_matches.length - token_timed_matches,
          "reason_code" => profanity_matches.any? ? "configured_terms_found" : "no_configured_terms" })
      PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id,
        point_id: "transcription.profanity_confidence_gate", stage: "local_transcription",
        component: "profanity-review", outcome: unresolved_f_words.any? ? "review_required" : "exit",
        details: { "eligible_count" => unresolved_f_words.length,
          "confidence_source" => profanity_review["confidence_source"],
          "confidence_threshold" => profanity_review["automatic_confidence_minimum"],
          "automatic_candidate_count" => automatic_f_words,
          "unresolved_candidate_count" => unresolved_f_words.length,
          "reason_code" => unresolved_f_words.any? ? "confidence_below_threshold_or_unavailable" : "confidence_gate_passed" })
      PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id,
        point_id: "editorial.profanity_review_gate", stage: "enrichment",
        component: "profanity-review", outcome: unresolved_f_words.any? ? "review_required" : "auto_cleared",
        details: { "eligible_count" => unresolved_f_words.length,
          "automatic_candidate_count" => automatic_f_words,
          "unresolved_candidate_count" => unresolved_f_words.length,
          "reason_code" => unresolved_f_words.any? ? "operator_decision_required" : "automatic_policy_passed" })

      # 4. Resolve Metadata bounds & classification
      visual_analysis = nil
      if VideoScreencapAnalysisService.needed?(transcript_text: transcript[:text])
        visual_analysis = VideoScreencapAnalysisService.analyze(
          video_path: working_file,
          duration_seconds: asset.duration_seconds,
          transcript_text: transcript[:text],
          source_sha256: asset.content_sha256,
          existing_analysis: asset.sidecar_data.to_h["visual_screencap_analysis"]
        )
        asset.update!(sidecar_data: asset.sidecar_data.to_h.merge("visual_screencap_analysis" => visual_analysis))
        asset.record_event!("visual_screencaps_analyzed", details: {
          "status" => visual_analysis["status"],
          "frame_count" => visual_analysis["analyzed_frame_count"],
          "reason_code" => visual_analysis["reason_code"]
        }.compact)
        PanoramicTrailService.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "enrichment.visual_screencap_analysis",
          stage: "enrichment",
          component: "codex-vision",
          outcome: visual_analysis["status"] == "complete" ? "review_required" : "error",
          details: {
            "analysis_status" => visual_analysis["status"],
            "frame_count" => visual_analysis["analyzed_frame_count"],
            "reason_code" => visual_analysis["reason_code"]
          }.compact
        )
      end
      metadata = resolve_metadata(asset, target, sidecar_data, transcript, visual_analysis: visual_analysis)
      archetype_classification = PipelineClassifierService.classify_archetype(transcript[:text], filename: asset.filename)
      asset.update!(
        title: metadata[:title],
        description: metadata[:description],
        tags: metadata[:tags],
        privacy: metadata[:privacy],
        evergreen: metadata[:evergreen],
        evergreen_candidate: metadata[:evergreen_candidate]
      )
      asset.record_event!("metadata_resolved", details: {
        "archetype_decision" => archetype_classification[:decision],
        "archetype_confidence" => archetype_classification[:confidence],
        "evergreen" => metadata[:evergreen],
        "evergreen_candidate" => metadata[:evergreen_candidate],
        "title_review_status" => metadata.dig(:title_review, :status),
        "title_review_reason" => metadata.dig(:title_review, :reason)
      })
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "enrichment.title_review_gate",
        stage: "enrichment",
        component: "media-pipeline",
        outcome: metadata.dig(:title_review, :status) == "review_required" ? "review_required" : "released",
        details: { "component_status" => metadata.dig(:title_review, :status) }
      )

      # 5. Cognitive Analysis: Affective Tone & Pinnable Insights (Classy Classifier)
      sentiment_analysis = SentimentInsightClassifierService.analyze(
        transcript[:text],
        vtt: transcript[:vtt],
        asset: asset,
        duration_seconds: asset.duration_seconds
      )
      updated_sidecar = (asset.sidecar_data || {}).merge(
        "sentiment_analysis" => sentiment_analysis.as_json,
        "title_review" => metadata[:title_review].stringify_keys
      )
      updates = { sidecar_data: updated_sidecar }
      if asset.lessons_learned.blank? && sentiment_analysis[:insights].present?
        updates[:lessons_learned] = sentiment_analysis[:insights].map { |i| "- [#{i[:timestamp]}] #{i[:text]}" }.join("\n")
      end
      if asset.social_copy.blank? && sentiment_analysis[:social_hooks].present?
        updates[:social_copy] = sentiment_analysis[:social_hooks].first
      end
      asset.update!(updates)
      asset.record_event!("sentiment_classified", details: {
        "primary_tone" => sentiment_analysis[:primary_tone],
        "confidence" => sentiment_analysis[:confidence],
        "mindfulness_flag" => sentiment_analysis[:mindfulness_flag],
        "mindfulness_reasons" => sentiment_analysis[:mindfulness_reasons],
        "frustration_score" => sentiment_analysis.dig(:scores, :frustration),
        "insight_score" => sentiment_analysis.dig(:scores, :insight),
        "pinnable_candidate" => sentiment_analysis[:pinnable_candidate]
      })
      asset.record_version_snapshot(source: "stt_initial")
      asset.export_sidecar_yaml!

      # 5.5 AV Auto-Grade (non-blocking; stored in sidecar_data["auto_grade"])
      begin
        auto_grade = VideoAutoGradeService.grade(
          video_path: working_file,
          transcript_text: asset.transcript_text,
          transcript_vtt: asset.transcript_vtt,
          duration_seconds: asset.duration_seconds,
          asset: asset
        )
        asset.update!(sidecar_data: (asset.sidecar_data || {}).merge("auto_grade" => auto_grade))
        asset.record_event!("auto_graded", details: {
          "overall_score"      => auto_grade.dig("overall", "score"),
          "video_score"        => auto_grade.dig("video", "score"),
          "audio_score"        => auto_grade.dig("audio", "score"),
          "transcript_score"   => auto_grade.dig("transcript", "score"),
          "recommend_decision" => auto_grade.dig("overall", "recommend_decision")
        })
      rescue StandardError => e
        auto_grade = nil
        Rails.logger.warn("EnrichMediaAssetJob: VideoAutoGradeService error: #{e.message}")
      end

      # 6. Semantic Vector Chunk Indexing (Local pgvector - quota-free)
      begin
        AssetVectorIndexService.index_asset!(asset)
      rescue StandardError => e
        Rails.logger.warn("EnrichMediaAssetJob: AssetVectorIndexService error: #{e.message}")
      end

      return if asset.honor_cancellation!

      # 7. Move master from pending/processing to enriched/ (or blocked/ if held for review)
      title_review_required = metadata.fetch(:title_review).with_indifferent_access[:status] == "review_required"
      episode_release_result = nil
      if (asset.editorial_review_required? || asset.episode_release_evidence_required?) && !asset.editorial_publication_cleared?
        if asset.episode_release_evidence_required?
          release_policy = EpisodeAutomatedPipelineReleasePolicyService.new
          episode_release_result = release_policy.verify(asset)
          release_policy.clear_editorial_review!(asset) if episode_release_result.clear?
        elsif !title_review_required
          sidecar_review.clear!(asset, auto_grade: auto_grade)
        end
      end
      episode_release_required = asset.episode_release_evidence_required? && !asset.editorial_publication_cleared?
      technical_grade = asset.sidecar_data.to_h.dig("auto_grade", "overall").to_h
      technical_quality_failed = technical_grade["score"] == "fail"
      editorial_review_required = asset.editorial_review_required? && !asset.editorial_publication_cleared?
      profanity_review_required = ProfanityReviewService.unresolved_candidates(asset).any?
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "enrichment.av_grade_gate",
        stage: "enrichment",
        component: "media-pipeline",
        outcome: technical_quality_failed ? "review_required" : "exit",
        boundary_uri: technical_quality_failed ? "maildir://#{target.slug}/blocked" : "maildir://#{target.slug}/processing",
        details: {
          "component_status" => technical_grade&.dig("score").to_s,
          "reason_code" => (technical_quality_failed ? "av_quality_failed" : nil)
        }.compact
      )
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "enrichment.editorial_review_gate",
        stage: "enrichment",
        component: "media-pipeline",
        outcome: editorial_review_required ? "review_required" : "released",
        details: { "component_status" => editorial_review_required ? "blocked" : "cleared" }
      )

      if title_review_required || episode_release_required || technical_quality_failed || editorial_review_required || profanity_review_required
        asset.transition_queue_dir!("blocked")
        reason = if title_review_required
          metadata.dig(:title_review, :reason)
        elsif episode_release_required
          codes = Array(episode_release_result&.error_codes)
          codes = ["episode_release_clearance_record_failed"] if codes.empty?
          "Episode release guard: #{codes.join(', ')}."
        elsif technical_quality_failed
          "Technical quality guard: #{technical_grade['summary'].presence || 'AV auto-grade reported a technical failure.'}"
        elsif profanity_review_required
          "Profanity review required: confirm configured F-word candidates and bleep boundaries."
        else
          "Editorial review required: confirm recording quality, consent, rights, sensitive content, and metadata."
        end
        hold_label = if title_review_required
          "Title review required"
        elsif episode_release_required
          "Episode release evidence required"
        elsif technical_quality_failed
          "Technical quality guard"
        elsif profanity_review_required
          "Profanity review required"
        else
          "Editorial review required"
        end
        asset.update!(status: :blocked, error_message: "#{hold_label}: #{reason}", error_context: nil)
        event_type = if title_review_required
          "title_review_required"
        elsif episode_release_required
          "episode_release_guard"
        elsif technical_quality_failed
          "technical_quality_guard"
        elsif profanity_review_required
          "profanity_review_required"
        else
          "editorial_review_required"
        end
        asset.record_event!(event_type, from_status: "processing", to_status: "blocked",
          details: { "title_review_required" => title_review_required, "editorial_review_required" => editorial_review_required,
            "reason" => reason })
        PanoramicTrailService.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "enrichment.process",
          stage: "enrichment",
          component: "media-pipeline",
          outcome: "review_required",
          boundary_uri: "maildir://#{target.slug}/blocked",
          details: { "component_status" => event_type }
        )
        Rails.logger.warn("EnrichMediaAssetJob: Asset #{asset.id} blocked for review (#{reason}).")
      else
        asset.transition_queue_dir!("enriched")
        asset.update!(status: :enriched, error_message: nil, error_context: nil)
        asset.record_event!("enrichment_completed", from_status: "processing", to_status: "enriched")
        PanoramicTrailService.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "enrichment.process",
          stage: "enrichment",
          component: "media-pipeline",
          outcome: "exit",
          boundary_role: "handoff",
          boundary_uri: "maildir://#{target.slug}/enriched",
          details: { "component_status" => "enriched" }
        )
        Rails.logger.info("EnrichMediaAssetJob: Asset #{asset.id} (#{asset.filename}) successfully enriched and moved to enriched/ buffer.")
      end

      GoogleDriveWorkspaceService.new.write_asset_companion_card!(asset) rescue nil

      # Release staged copy
      release_working_file(asset, working_file)
      scrub_scratch!(asset)

      # Trigger dispatch to publish and next intake scan
      PublishDispatchJob.perform_later unless title_review_required || episode_release_required || technical_quality_failed || editorial_review_required
      ScanIntakeQueuesJob.set(wait: 2.seconds).perform_later
    end
  rescue StagingDeferred => e
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "enrichment.process",
      stage: "enrichment",
      component: "media-pipeline",
      outcome: "deferred"
    ) if asset && run_id
    asset.update(status: :pending, error_message: nil, error_context: nil)
    asset.restore_to_pending!
    asset.record_event!("staging_deferred", from_status: "processing", to_status: "pending", details: { "reason" => e.message })
    Rails.logger.info("EnrichMediaAssetJob: Asset #{asset.id} deferred (#{e.message}). Rescheduling.")
    self.class.set(wait: STAGING_DEFER_WAIT).perform_later(asset.id)
  rescue StandardError => e
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "enrichment.process",
      stage: "enrichment",
      component: "media-pipeline",
      outcome: "error",
      details: { "error_type" => e.class.name }
    ) if asset && run_id
    mark_lane_failed!(asset, e, from_status: "processing", lane: :enrich)
    raise
  ensure
    release_working_file(asset, working_file) if working_file
    scrub_scratch!(asset) if asset
  end
end
