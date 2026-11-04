# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Panoramic measurement services" do
  let(:asset) do
    target = MediaTarget.create!(slug: "calibration-target", series_name: "Calibration", playlist_id: "PLTest123")
    MediaAsset.create!(media_target: target, filename: "synthetic.mp4", file_path: "/tmp/synthetic.mp4", status: :pending)
  end

  let(:run_id) do
    PanoramicTrailService.start!(asset: asset, actor_kind: "spec", intent_id: "calibration", trigger: "spec")
  end

  it "reports operational run, journey, and checkpoint counts separately from controls" do
    run_id

    report = PanoramicCalibrationService.report(workflow_id: "media-publication", run_class: "operational")

    expect(report).to include(run_count: 1, journey_count: 1, run_outcomes: { "running" => 1 })
    expect(report[:checkpoints]).to include(hash_including(checkpoint_id: "intake.detected", observation_count: 1))
  end

  it "derives whole-path latency from completed operational runs" do
    id = run_id
    PanoramicRun.find(id).update!(status: "completed", completed_at: Time.current, path_duration_ms: 4_200)

    report = PanoramicCalibrationService.report(workflow_id: "media-publication", run_class: "operational")

    expect(report.dig(:path_duration, :sample_count)).to eq(1)
    expect(report.dig(:path_duration, :percentiles, :p95)).to eq(4_200)
  end

  it "records calibration state without inventing a target or enabling Alerts" do
    run_id

    evaluation = PanoramicSloEvaluator.send(
      :evaluate_policy,
      { "id" => "publication-latency", "version" => 1, "workflow_id" => "media-publication",
        "flow_id" => "media-publication.v3", "checkpoint_id" => "intake.detected",
        "metric" => "checkpoint_duration_ms", "window_minutes" => 60 },
      minimum_samples: 30,
      now: 2.minutes.from_now.change(sec: 0)
    )

    expect(evaluation).to have_attributes(state: "calibration", target_value: nil, sample_count: 1)
    expect(evaluation.details).to include(
      "minimum_samples" => 30,
      "alert" => include("state" => "disabled", "action" => "dashboard_badge")
    )
  end

  it "activates a dashboard Alert only after an adequately sampled sustained breach" do
    id = run_id
    PanoramicRun.find(id).update!(status: "completed", completed_at: Time.current)
    policy = {
      "id" => "path-completion",
      "version" => 1,
      "workflow_id" => "media-publication",
      "flow_id" => "media-publication.v3",
      "metric" => "path_completion_rate",
      "target" => 101,
      "window_minutes" => 5,
      "alert" => { "enabled" => true, "severity" => "warning", "sustain_windows" => 3, "action" => "dashboard_badge" }
    }

    evaluations = [2, 3, 4].map do |offset|
      PanoramicSloEvaluator.send(:evaluate_policy, policy, minimum_samples: 1,
        now: offset.minutes.from_now.change(sec: 0), active: true)
    end

    expect(evaluations.map(&:state)).to eq(%w[breached breached breached])
    expect(evaluations.first.alerted_at).to be_nil
    expect(evaluations.last.alerted_at).to be_present
    expect(evaluations.last.details.dig("alert", "state")).to eq("active")
  end

  it "excludes canceled, interrupted and duplicate runs from path completion denominators" do
    statuses = %w[completed failed canceled interrupted duplicate]
    statuses.each do |status|
      id = PanoramicTrailService.start!(asset: asset, actor_kind: "spec", intent_id: "terminal_denominator", trigger: status)
      PanoramicRun.find(id).update!(status: status, completed_at: Time.current)
    end
    policy = { "id" => "terminal-denominator", "workflow_id" => "media-publication",
      "flow_id" => "media-publication.v3", "metric" => "path_completion_rate", "window_minutes" => 60 }

    evaluation = PanoramicSloEvaluator.send(:evaluate_policy, policy, minimum_samples: 1,
      now: 2.minutes.from_now.change(sec: 0))

    expect(evaluation.sample_count).to eq(2)
    expect(evaluation.observed_value).to eq(50.0)
  end
end
