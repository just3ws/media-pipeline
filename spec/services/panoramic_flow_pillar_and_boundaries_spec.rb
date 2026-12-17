# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Panoramic View 5 Missing Concepts & Flow Pillar" do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLTest123",
      editorial_review_required: false
    )
  end

  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "sensitive-local-recording.mp4",
      file_path: "/Users/operator/private/sensitive-local-recording.mp4",
      status: :pending,
      editorial_review_required: false
    )
  end

  describe "1. Discrete Flow Envelope (ingress_id <-> egress_id / error_id + telemetry columns)" do
    it "mints paired ingress_id and egress_id UUIDs with first-class trace_id and distinct span_ids" do
      run_id = PanoramicTrailService.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "staged_promoted",
        boundary_uri: "maildir://ramblin-amblin/staged"
      )

      run = PanoramicRun.find(run_id)
      start_obs = run.panoramic_observations.order(:id).first
      expect(run.ingress_id).to eq(start_obs.observation_uuid)
      expect(run.ingress_boundary_uri).to eq("maildir://ramblin-amblin/staged")
      expect(start_obs.boundary_role).to eq("ingress")
      expect(start_obs.trace_id).to match(/\A[0-9a-f]{32}\z/)
      expect(start_obs.span_id).to match(/\A[0-9a-f]{16}\z/)

      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "publication.execute",
        stage: "publication",
        component: "media-pipeline",
        outcome: "entry",
        boundary_uri: "maildir://ramblin-amblin/enriched"
      )
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "publication.complete",
        stage: "publication",
        component: "media-pipeline",
        outcome: "exit",
        boundary_role: "egress",
        boundary_uri: "youtube://videos.insert/dQw4w9WgXcQ"
      )

      exec_entry = run.panoramic_observations.find_by!(checkpoint_id: "publication.execute", outcome: "entry")
      pub_exit = run.panoramic_observations.find_by!(checkpoint_id: "publication.complete", outcome: "exit")

      expect(pub_exit.boundary_role).to eq("egress")
      expect(pub_exit.paired_ingress_id).to eq(exec_entry.observation_uuid)
      expect(pub_exit.trace_id).to eq(start_obs.trace_id)
      expect(pub_exit.span_id).not_to eq(exec_entry.span_id)

      run.reload
      expect(run.status).to eq("completed")
      expect(run.terminal_observation_id).to eq(pub_exit.observation_uuid)
      expect(run.terminal_boundary_uri).to eq("youtube://videos.insert/dQw4w9WgXcQ")
    end
  end

  describe "2. Dual Boundary Coordinates (distinct effector code_location + privacy-safe boundary_uri)" do
    def simulated_downstream_effector
      PanoramicTrailService.record_effector!(boundary_uri: "subprocess://ffmpeg/audio_16k_pcm")
      "done"
    end

    it "separates ingress caller location from downstream egress effector location and scrubs unsafe paths" do
      expect(PanoramicTrailService.sanitize_boundary_uri("/Users/mike/secret/video.mp4")).to be_nil
      expect(PanoramicTrailService.sanitize_boundary_uri("maildir://ramblin-amblin/pending/video.mp4")).to be_nil
      expect(PanoramicTrailService.sanitize_boundary_uri("maildir://ramblin-amblin/failed/.error.log"))
        .to eq("maildir://ramblin-amblin/failed/.error.log")

      run_id = PanoramicTrailService.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "test"
      )

      PanoramicTrailService.measure(
        asset: asset,
        run_id: run_id,
        point_id: "transcription.audio.extract",
        stage: "local_transcription",
        component: "ffmpeg",
        ingress_boundary_uri: "maildir://ramblin-amblin/processing"
      ) do
        simulated_downstream_effector
      end

      obs = PanoramicObservation.where(panoramic_run_id: run_id, checkpoint_id: "transcription.audio.extract").order(:id).to_a
      expect(obs.size).to eq(2)
      entry_obs, exit_obs = obs
      expect(entry_obs.boundary_role).to eq("ingress")
      expect(entry_obs.boundary_uri).to eq("maildir://ramblin-amblin/processing")
      expect(exit_obs.boundary_role).to eq("egress")
      expect(exit_obs.paired_ingress_id).to eq(entry_obs.observation_uuid)
      expect(exit_obs.boundary_uri).to eq("subprocess://ffmpeg/audio_16k_pcm")
    end
  end

  describe "3. Explicit Async Causation Tokens & Cross-Cutting Start/Stop Pillar" do
    it "propagates causation_id and run_id across ApplicationJob serialization and verifies 100% flow census coverage" do
      census = PanoramicFlowPillar.census
      expect(census[:discrete_flow_count]).to eq(18)
      expect(census[:intersection_hub_count]).to eq(5)
      expect(census.dig(:coverage, :complete)).to be(true), "Unmapped surfaces: #{census.dig(:coverage, :unmapped).inspect}"
      expect(census.dig(:evidence_matrix, :state)).to eq("available")
      intake = census.dig(:evidence_matrix, :flows).find { |flow| flow[:flow_id] == "intake-scan.v1" }
      expect(intake.dig(:declared_surfaces, :jobs)).to include("ScanIntakeQueuesJob")
      expect(intake.dig(:boundaries, "ingress", :state)).to eq("mapped_but_unobserved")

      serialized_job = nil
      handoff_uuid = nil

      PanoramicFlowPillar.with_pillar(
        surface: "http",
        boundary_uri: "http://POST/operations/enqueue_staged",
        flow_id: "staging-promotion.v1"
      ) do |pillar|
        run_id = PanoramicTrailService.start!(
          asset: asset,
          actor_kind: "operator",
          intent_id: "process_media_for_publication",
          trigger: "staged_promoted",
          boundary_uri: "maildir://ramblin-amblin/staged"
        )
        run = PanoramicRun.find(run_id)
        expect(run.causation_id).to eq(pillar["pillar_ingress_id"])

        PanoramicTrailService.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "intake.handoff_to_hydration",
          stage: "intake",
          component: "staging_promotion",
          outcome: "exit",
          boundary_role: "handoff",
          boundary_uri: "solid_queue://media_hydrate/HydrateMediaAssetJob"
        )
        handoff_uuid = PanoramicObservation.where(panoramic_run_id: run_id, checkpoint_id: "intake.handoff_to_hydration").last.observation_uuid
        serialized_job = HydrateMediaAssetJob.new(asset.id).serialize
      end

      expect(serialized_job["panoramic_envelope"]).to include(
        "causation_id" => handoff_uuid,
        "journey_id" => asset.panoramic_journey_id
      )

      worker_job = ActiveJob::Base.deserialize(serialized_job)
      expect(worker_job.panoramic_envelope["causation_id"]).to eq(handoff_uuid)
    end
  end

  describe "4. First-Class Error Sink Cartography & Per-Occurrence Error Ledger" do
    it "records immutable PipelineErrorOccurrence rows without losing prior run UUIDs and maps pre-asset corrupt quarantine" do
      run_a = PanoramicTrailService.start!(asset: asset, actor_kind: "worker", intent_id: "enrich", trigger: "run_a")
      err_a = RuntimeError.new("Decoder fault")
      err_a.set_backtrace(["#{Rails.root}/app/jobs/enrich_media_asset_job.rb:185:in 'perform'"])

      PanoramicTrailService.checkpoint!(
        asset: asset, run_id: run_a, point_id: "enrichment.process", stage: "enrichment",
        component: "media-pipeline", outcome: "error",
        boundary_uri: "maildir://ramblin-amblin/failed/.error.log"
      )
      error_obs_a = PanoramicObservation.where(panoramic_run_id: run_a, boundary_role: "error").last
      ErrorTelemetrySubscriber.new.report(err_a, handled: true, severity: :error, context: {}, source: "media_lane_failure")

      run_b = PanoramicTrailService.start!(asset: asset, actor_kind: "worker", intent_id: "enrich", trigger: "run_b")
      PanoramicTrailService.checkpoint!(
        asset: asset, run_id: run_b, point_id: "enrichment.process", stage: "enrichment",
        component: "media-pipeline", outcome: "error",
        boundary_uri: "maildir://ramblin-amblin/failed/.error.log"
      )
      error_obs_b = PanoramicObservation.where(panoramic_run_id: run_b, boundary_role: "error").last
      ErrorTelemetrySubscriber.new.report(err_a, handled: true, severity: :error, context: {}, source: "media_lane_failure")

      rollup = PipelineError.order(:id).last
      occurrences = rollup.pipeline_error_occurrences.order(:created_at).to_a
      expect(occurrences.map(&:panoramic_run_id)).to include(run_a, run_b)
      expect(occurrences.map(&:error_uuid)).to include(error_obs_a.observation_uuid, error_obs_b.observation_uuid)
      expect(occurrences.last.boundary_uri).to eq("maildir://ramblin-amblin/failed/.error.log")

      Dir.mktmpdir do |dir|
        pending_dir = File.join(dir, "ramblin-amblin", "pending")
        FileUtils.mkdir_p(pending_dir)
        corrupt_src = File.join(pending_dir, "zero.mp4")
        File.write(corrupt_src, "")
        allow(IntakeQuarantineService).to receive(:system).and_return(true)
        stub_const("IntakeQuarantineService::LEDGER_PATH", File.join(dir, "corrupt.ltsv"))

        IntakeQuarantineService.quarantine!(corrupt_src, "zero_bytes")

        q_run = PanoramicRun.where(intent_id: "quarantine_corrupt_intake").order(started_at: :desc).first
        expect(q_run).to be_present
        expect(q_run.status).to eq("failed")
        expect(q_run.ingress_boundary_uri).to eq("maildir://ramblin-amblin/pending")
        expect(q_run.terminal_boundary_uri).to eq("maildir://ramblin-amblin/corrupt")
      end
    end
  end

  describe "5. Subprocess Run Isolation (ztranscribe.v1 child run vs. parent publication settlement)" do
    it "isolates Path B canonical transcription failures onto a child ztranscribe.v1 run while settling YouTube publication as completed" do
      parent_run_id = PanoramicTrailService.start!(
        asset: asset,
        actor_kind: "filesystem_intake",
        intent_id: "process_media_for_publication",
        trigger: "pending_directory_detected"
      )

      child_id = nil
      PanoramicTrailService.measure(
        asset: asset,
        run_id: parent_run_id,
        point_id: "transcription.canonical_enqueue",
        stage: "canonical_transcription",
        component: "ztranscribe",
        result_outcome: ->(res) { res == :submitted ? "exit" : "degraded" },
        result_details: ->(res) { { "component_status" => res.to_s, "child_run_id" => child_id, "disposition" => "subprocess_isolated" } }
      ) do
        res, child_id = PanoramicTrailService.run_subprocess!(
          parent_run_id: parent_run_id,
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
          success_predicate: ->(r) { r == :submitted }
        ) { :failed_exit_1 }
        res
      end

      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: parent_run_id,
        point_id: "publication.complete",
        stage: "publication",
        component: "media-pipeline",
        outcome: "exit",
        boundary_role: "egress",
        boundary_uri: "youtube://videos.insert/abc123XYZ89"
      )

      parent_run = PanoramicRun.find(parent_run_id)
      child_run = PanoramicRun.find(child_id)

      expect(parent_run.status).to eq("completed")
      expect(child_run.parent_run_id).to eq(parent_run.id)
      expect(child_run.flow_id).to eq("ztranscribe.v1")
      expect(child_run.journey_id).to eq(parent_run.journey_id)
      expect(child_run.status).to eq("failed")
      expect(child_run.terminal_boundary_uri).to eq("subprocess://zdots-brain/ingest-media")

      child_error = child_run.panoramic_observations.find_by!(boundary_role: "error")
      expect(child_error.paired_ingress_id).to eq(child_run.ingress_id)
    end

    it "emits round_robin_gate handoff on PublishDispatchJob and records fatal hydration errors as error rather than deferred" do
      enriched_asset = MediaAsset.create!(
        media_target: target,
        filename: "ready.mp4",
        file_path: "/Users/operator/private/ready.mp4",
        status: :enriched,
        title: "Ready Title",
        editorial_review_required: false
      )
      allow(YoutubeQuotaService).to receive(:unblock_expired_assets!).and_return(0)
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:can_afford?).and_return(true)

      expect { PublishDispatchJob.new.perform }.to have_enqueued_job(PublishMediaAssetJob).with(enriched_asset.id)
      rr_obs = PanoramicObservation.joins(:panoramic_run)
        .where(panoramic_runs: { media_asset_id: enriched_asset.id }, checkpoint_id: "publication.round_robin_gate")
        .last
      expect(rr_obs).to be_present
      expect(rr_obs.boundary_role).to eq("handoff")
      expect(rr_obs.boundary_uri).to eq("solid_queue://media_publish/PublishMediaAssetJob")

      Dir.mktmpdir do |dir|
        hydrating_dir = File.join(dir, target.slug, "hydrating")
        FileUtils.mkdir_p(hydrating_dir)
        broken_path = File.join(hydrating_dir, "broken.mp4")
        File.write(broken_path, "corrupt-bytes")
        hydrating_asset = MediaAsset.create!(
          media_target: target,
          filename: "broken.mp4",
          file_path: broken_path,
          file_size_bytes: 13,
          status: :hydrating
        )
        hydrate_job = HydrateMediaAssetJob.new
        allow(hydrate_job).to receive(:stage_working_file).and_return(broken_path)
        allow(hydrate_job).to receive(:verify_hydrated_file!).and_raise(RuntimeError, "moov atom missing")

        expect { hydrate_job.perform(hydrating_asset.id) }.to raise_error(RuntimeError, /moov atom missing/)
        err_obs = PanoramicObservation.joins(:panoramic_run)
          .where(panoramic_runs: { media_asset_id: hydrating_asset.id }, checkpoint_id: "hydration.materialize_and_validate")
          .order(:id).last
        expect(err_obs.outcome).to eq("error")
        expect(err_obs.boundary_role).to eq("error")
        expect(err_obs.boundary_uri).to eq("maildir://ramblin-amblin/failed/.error.log")
      end
    end
  end
end
