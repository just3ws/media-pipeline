# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicRunVisualizer do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PL123"
    )
  end

  let(:asset) do
    MediaAsset.create!(
      filename: "VID_20261108_100000.mp4",
      title: "Panoramic Navigation & System Cartography",
      media_target: target,
      status: :processed,
      video_id: "yt_test_pv_123",
      duration_seconds: 420.5,
      content_sha256: "abc123sha256",
      sidecar_data: {
        "sentiment_analysis" => {
          "primary_tone" => "insightful_breakthrough",
          "mindfulness_flag" => false,
          "mindfulness_reason" => "Nominal reflective cadence with high clarity.",
          "delivery_tempo_wpm" => 142,
          "pinnable_candidate" => true,
          "scores" => { "insight" => 88, "frustration" => 12 },
          "suggested_pinned_comment" => "Key takeaway: systems cartography clarifies opaque dependencies."
        }
      }
    )
  end

  let(:sample_points) do
    t0 = Time.zone.parse("2026-11-08 10:00:00 CST")
    [
      {
        "point_id" => "intake.detected",
        "stage" => "intake",
        "component" => "scan_queues",
        "outcome" => "entry",
        "created_at" => t0,
        "duration_ms" => 12.5,
        "queue_wait_ms" => 0,
        "handoff_latency_ms" => 0
      },
      {
        "point_id" => "hydration.materialize_and_validate",
        "stage" => "hydration",
        "component" => "hydrate_job",
        "outcome" => "exit",
        "created_at" => t0 + 2.seconds,
        "duration_ms" => 1420.0,
        "queue_wait_ms" => 350.0,
        "handoff_latency_ms" => 120.0
      },
      {
        "point_id" => "transcription.local.ztranscribe",
        "stage" => "enrichment",
        "component" => "ztranscribe",
        "outcome" => "exit",
        "created_at" => t0 + 10.seconds,
        "duration_ms" => 45_200.0,
        "queue_wait_ms" => 120.0,
        "handoff_latency_ms" => 45.0,
        "details" => { "engine" => "whisper-metal", "words" => 840, "vtt_present" => true }
      },
      {
        "point_id" => "enrichment.title_review_gate",
        "stage" => "enrichment",
        "component" => "enrich_job",
        "outcome" => "released",
        "created_at" => t0 + 56.seconds,
        "duration_ms" => 150.0,
        "gate_id" => "title_review"
      },
      {
        "point_id" => "publication.quota_gate",
        "stage" => "dispatch",
        "component" => "publish_dispatch",
        "outcome" => "released",
        "created_at" => t0 + 60.seconds,
        "duration_ms" => 45.0,
        "gate_id" => "quota_gate"
      },
      {
        "point_id" => "publication.complete",
        "stage" => "publication",
        "component" => "publish_job",
        "outcome" => "completed",
        "created_at" => t0 + 75.seconds,
        "duration_ms" => 14_300.0,
        "queue_wait_ms" => 500.0
      }
    ]
  end

  subject(:visualizer) do
    described_class.new(
      points: sample_points,
      asset: asset,
      run_id: "00000000-0000-4000-8000-000000000001"
    )
  end

  describe "#waterfall_svg" do
    it "renders responsive SVG timeline waterfall with time ruler and latency bars" do
      svg = visualizer.waterfall_svg

      expect(svg).to include("<svg id=\"panoramic-waterfall-svg\"")
      expect(svg).to include("Execution Waterfall Timeline")
      expect(svg).to include("Queue Wait")
      expect(svg).to include("Handoff")
      expect(svg).to include("Execution (OK)")
      expect(svg).to include("transcription.local.ztranscribe")
      expect(svg).to include("hydration.materialize_and_validate")
      expect(svg).to include("publication.complete")
      expect(svg).to include("onclick=\"inspectWaterfallRow(")
    end

    it "handles empty points collection gracefully" do
      empty_viz = described_class.new(points: [], asset: asset)
      svg = empty_viz.waterfall_svg

      expect(svg).to include("No checkpoint evidence recorded")
    end
  end

  describe "#nest_diagram_svg" do
    it "renders hierarchical nested architecture SVG with call activities, gates, and insights" do
      svg = visualizer.nest_diagram_svg

      expect(svg).to include("<svg id=\"panoramic-nest-svg\"")
      expect(svg).to include("PANORAMIC RUN ENCLOSURE:")
      expect(svg).to include("LANE 1: INGRESS &amp; STORAGE AIRLOCK")
      expect(svg).to include("CALL ACTIVITY: ztranscribe.v1 SUBPROCESS")
      expect(svg).to include("L0: Apple Silicon Metal GPU")
      expect(svg).to include("L1: System CLI Binaries")
      expect(svg).to include("L2: Neural Model Weights")
      expect(svg).to include("L3: Context Engine &amp; pgvector Sync")
      expect(svg).to include("NESTED COGNITIVE ANALYZER: AFFECTIVE TONE &amp; PINNABLE INSIGHTS")
      expect(svg).to include("Prong 1: Affective Tone Classifier")
      expect(svg).to include("Prong 2: Pinnable Insight Extractor")
      expect(svg).to include("Gateway: title_review_gate")
      expect(svg).to include("Gateway: quota_gate")
    end
  end

  describe "#client_data" do
    it "exports structured client JSON for interactive inspection" do
      data = visualizer.client_data

      expect(data[:run_id]).to eq("00000000-0000-4000-8000-000000000001")
      expect(data[:asset_title]).to eq("Panoramic Navigation & System Cartography")
      expect(data[:waterfall_rows].size).to eq(6)
      expect(data[:waterfall_rows].third[:duration_ms]).to eq(45_200.0)
    end
  end

  describe "#waterfall_rows" do
    let(:realistic_paired_points) do
      t0 = Time.zone.parse("2026-11-08 10:00:00 CST")
      [
        { "point_id" => "intake.detected", "stage" => "intake", "component" => "scan_queues", "outcome" => "entry", "created_at" => t0, "duration_ms" => 10.0 },
        { "point_id" => "hydration.materialize_and_validate", "stage" => "hydration", "component" => "hydrate_job", "outcome" => "entry", "created_at" => t0 + 1.second },
        { "point_id" => "hydration.materialize_and_validate", "stage" => "hydration", "component" => "hydrate_job", "outcome" => "exit", "created_at" => t0 + 9.seconds, "duration_ms" => 8000.0 },
        { "point_id" => "enrichment.process", "stage" => "enrichment", "component" => "enrich_job", "outcome" => "entry", "created_at" => t0 + 309.seconds, "queue_wait_ms" => 300_000.0, "handoff_latency_ms" => 300_000.0 },
        { "point_id" => "transcription.audio.extract", "stage" => "enrichment", "component" => "ffmpeg", "outcome" => "entry", "created_at" => t0 + 311.seconds },
        { "point_id" => "transcription.audio.extract", "stage" => "enrichment", "component" => "ffmpeg", "outcome" => "exit", "created_at" => t0 + 311.5.seconds, "duration_ms" => 500.0 },
        { "point_id" => "transcription.local.ztranscribe", "stage" => "enrichment", "component" => "ztranscribe", "outcome" => "entry", "created_at" => t0 + 312.seconds },
        { "point_id" => "transcription.local.ztranscribe", "stage" => "enrichment", "component" => "ztranscribe", "outcome" => "exit", "created_at" => t0 + 352.seconds, "duration_ms" => 40_000.0 },
        { "point_id" => "enrichment.title_review_gate", "stage" => "enrichment", "component" => "enrich_job", "outcome" => "released", "created_at" => t0 + 355.seconds },
        { "point_id" => "enrichment.process", "stage" => "enrichment", "component" => "enrich_job", "outcome" => "exit", "created_at" => t0 + 356.seconds }
      ]
    end

    it "pairs entry and exit checkpoints into single cohesive rows and orders them forward in time" do
      viz = described_class.new(points: realistic_paired_points, asset: asset)
      rows = viz.waterfall_rows

      expect(rows.map { |r| r[:point_id] }).to include(
        "intake.detected",
        "hydration.materialize_and_validate",
        "queue.wait.enrichment",
        "enrichment.process",
        "transcription.audio.extract",
        "transcription.local.ztranscribe",
        "enrichment.title_review_gate"
      )

      hydration_row = rows.find { |r| r[:point_id] == "hydration.materialize_and_validate" }
      expect(hydration_row[:duration_ms]).to eq(8000.0)

      queue_row = rows.find { |r| r[:point_id] == "queue.wait.enrichment" }
      expect(queue_row).to be_present
      expect(queue_row[:row_type]).to eq(:queue_wait)
      expect(queue_row[:duration_ms]).to be >= 300_000.0

      t0 = rows.first[:start_time]
      rows.each do |r|
        expect(r[:start_time]).to be >= t0
        expect(r[:end_time]).to be >= r[:start_time]
      end
    end
  end
end
