# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicWindowComparisonService do
  let(:target) do
    MediaTarget.create!(slug: "studio-workbench", series_name: "Studio Workbench", playlist_id: "PLWinDiff1")
  end
  let(:asset) do
    MediaAsset.create!(media_target: target, filename: "window-diff.mp4", status: :processed)
  end

  it "compares baseline vs candidate time windows with checkpoint deltas and git code changes" do
    now = Time.current.utc
    b_run = PanoramicRun.create!(
      media_asset: asset,
      journey_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      workflow_id: "media-publication",
      flow_id: "media-publication.v3",
      contract_version: 3,
      run_class: "operational",
      intent_id: "process_media_for_publication",
      actor_kind: "worker",
      trigger: "publication_job_received",
      status: "failed",
      code_revision: "1111111",
      started_at: now - 36.hours
    )
    PanoramicObservation.create!(
      panoramic_run: b_run,
      journey_id: b_run.journey_id,
      correlation_id: b_run.correlation_id,
      observation_uuid: SecureRandom.uuid,
      checkpoint_id: "transcription.canonical_enqueue",
      stage: "canonical_transcription",
      component: "ztranscribe",
      outcome: "error",
      duration_ms: 800.0,
      workflow_context: { "source" => "spec" },
      observed_at: now - 36.hours
    )

    c_run = PanoramicRun.create!(
      media_asset: asset,
      journey_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      workflow_id: "media-publication",
      flow_id: "media-publication.v3",
      contract_version: 3,
      run_class: "operational",
      intent_id: "process_media_for_publication",
      actor_kind: "worker",
      trigger: "publication_job_received",
      status: "completed",
      path_duration_ms: 4200.0,
      code_revision: "2222222",
      started_at: now - 6.hours,
      completed_at: now - 5.hours
    )
    PanoramicObservation.create!(
      panoramic_run: c_run,
      journey_id: c_run.journey_id,
      correlation_id: c_run.correlation_id,
      observation_uuid: SecureRandom.uuid,
      checkpoint_id: "transcription.canonical_enqueue",
      stage: "canonical_transcription",
      component: "ztranscribe",
      outcome: "exit",
      duration_ms: 300.0,
      workflow_context: { "source" => "spec" },
      observed_at: now - 6.hours
    )

    result = described_class.preset(key: "24h", now: now)

    expect(result.dig(:baseline, :completion_rate_pct)).to eq(0.0)
    expect(result.dig(:candidate, :completion_rate_pct)).to eq(100.0)
    expect(result.dig(:deltas, :completion_rate_pct, :delta)).to eq(100.0)
    cp = result[:checkpoints].find { |item| item[:checkpoint_id] == "transcription.canonical_enqueue" }
    expect(cp[:p95_delta_ms]).to eq(-500.0)
    expect(cp[:failure_rate_delta_pct]).to eq(-100.0)
    expect(result.dig(:baseline, :revisions)).to eq("1111111" => 1)
    expect(result.dig(:candidate, :revisions)).to eq("2222222" => 1)
  end

  it "compares telemetry before and after an actual git commit and builds bucketed timelines" do
    commits = described_class.recent_commits(limit: 5)
    expect(commits).not_to be_empty

    head_sha = commits.first[:sha]
    allow(described_class).to receive(:resolve_commit).with(head_sha).and_return(
      commits.first.merge(committed_at: 2.hours.ago.utc.iso8601)
    )
    diff = described_class.before_and_after_commit(sha: head_sha, hours: 24)
    expect(diff.dig(:anchor_commit, :sha)).to eq(head_sha)
    expect(diff[:baseline][:to]).to eq(diff[:candidate][:from])

    timeline = described_class.timeline(since: 48.hours.ago, bucket_hours: 24)
    expect(timeline[:buckets].size).to be >= 2
  end

  it "rejects malformed commit refs safely" do
    expect { described_class.before_and_after_commit(sha: "HEAD; rm -rf /") }
      .to raise_error(PanoramicWindowComparisonService::InvalidCommit)
  end
end
