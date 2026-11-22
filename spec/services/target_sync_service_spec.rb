# frozen_string_literal: true

require "rails_helper"

RSpec.describe TargetSyncService do
  let(:mock_yaml) do
    <<~YAML
      channels:
        just3ws-mike:
          channel_handle: "@just3ws-mike"
          targets:
            test-series:
              series_name: "Test Series"
              playlist_id: "PLTest123"
              archetype: "solo_reading"
              category_id: "28"
              default_privacy: "unlisted"
              test_only: true
              tags: ["test", "engineering"]
              publication_context: "The host is Mike; attribute claims only when clear."
              transcribe_prompt: "Mike Hall, Test Series"
    YAML
  end

  let(:tmp_file) { Rails.root.join("tmp/test_targets.yml") }

  before do
    File.write(tmp_file, mock_yaml)
  end

  after do
    FileUtils.rm_f(tmp_file)
  end

  describe ".sync" do
    it "creates media targets from YAML configuration" do
      expect {
        described_class.sync(tmp_file.to_s)
      }.to change(MediaTarget, :count).by(1)

      target = MediaTarget.find_by(slug: "test-series")
      expect(target).to be_present
      expect(target.series_name).to eq("Test Series")
      expect(target.playlist_id).to eq("PLTest123")
      expect(target.tags).to eq(["test", "engineering"])
      expect(target.publication_context).to eq("The host is Mike; attribute claims only when clear.")
      expect(target.transcription_prompt).to eq("Mike Hall, Test Series")
      expect(target).to be_test_only
    end

    it "updates attributes of existing target on subsequent syncs" do
      described_class.sync(tmp_file.to_s)

      updated_yaml = mock_yaml.sub("Test Series", "Updated Series Name")
      File.write(tmp_file, updated_yaml)

      expect {
        described_class.sync(tmp_file.to_s)
      }.not_to change(MediaTarget, :count)

      target = MediaTarget.find_by(slug: "test-series")
      expect(target.series_name).to eq("Updated Series Name")
    end

    it "raises ArgumentError when file does not exist" do
      expect {
        described_class.sync("/nonexistent/path.yml")
      }.to raise_error(ArgumentError, /Cannot resolve target configuration source/)
    end
  end
end
