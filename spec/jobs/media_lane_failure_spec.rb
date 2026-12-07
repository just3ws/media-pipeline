# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaLaneFailure do
  let(:dummy_job) do
    Class.new do
      include MediaLaneFailure

      def invoke_mark_failed!(asset, error)
        mark_lane_failed!(asset, error, from_status: "publishing", lane: :publish)
      end
    end.new
  end

  it "reports the original error via Rails.error and does not mask it if .error.log hits Errno::EDEADLK" do
    target = MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLNtb969T2-l0")
    asset = MediaAsset.create!(
      media_target: target,
      filename: "lane-fail-test.mp4",
      file_path: "/tmp/lane-fail-test.mp4",
      status: :publishing
    )

    allow(asset).to receive(:transition_queue_dir!).with("failed").and_return("/tmp/lane-fail-test.mp4")
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with("/tmp/lane-fail-test.mp4").and_return(true)
    allow(File).to receive(:write).with("/tmp/lane-fail-test.mp4.error.log", kind_of(String)).and_raise(Errno::EDEADLK, "Resource deadlock avoided")
    allow(dummy_job).to receive(:sleep)

    orig_error = RuntimeError.new("YouTube PUT HTTP 503")
    expect(Rails.error).to receive(:report).with(
      orig_error,
      hash_including(handled: true, severity: :error, source: "media_lane_failure")
    )
    expect(Rails.error).to receive(:report).with(
      an_instance_of(Errno::EDEADLK),
      hash_including(handled: true, severity: :warning, source: "media_lane_failure")
    )

    dummy_job.invoke_mark_failed!(asset, orig_error)
    expect(asset.reload.error_message).to eq("YouTube PUT HTTP 503")
  end
end
