# frozen_string_literal: true

require "rails_helper"

RSpec.describe ScanIntakeQueuesJob, type: :job do
  let(:target) { MediaTarget.create!(slug: "test-series", series_name: "Test Series", playlist_id: "PLTest123") }

  describe "#perform" do
    it "throttles and enqueues zero jobs when an asset is already in flight" do
      MediaAsset.create!(
        media_target: target,
        filename: "in_flight.mp4",
        status: :processing
      )

      expect(ProcessMediaAssetJob).not_to receive(:perform_later)
      result = described_class.new.perform
      expect(result).to eq(0)
    end

    it "throttles when an asset is already pending" do
      MediaAsset.create!(
        media_target: target,
        filename: "waiting.mp4",
        status: :pending
      )

      expect(ProcessMediaAssetJob).not_to receive(:perform_later)
      result = described_class.new.perform
      expect(result).to eq(0)
    end
  end
end
