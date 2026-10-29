# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaRecoveryService do
  describe "#ensure_source_ready!" do
    it "rejects online-only files before media probing" do
      file = Tempfile.new(["online-only", ".mp4"])
      asset = double(
        id: 290,
        status: "failed",
        filename: File.basename(file.path),
        file_path: file.path,
        file_size_bytes: File.size(file.path)
      )
      service = described_class.new
      allow(service).to receive(:find_asset).with(290).and_return(asset)
      allow(service).to receive(:command_output) do |command, *_args|
        command == "fileproviderctl" ? "isDownloaded = 0;" : ""
      end
      allow(Open3).to receive(:capture3)

      expect { service.ensure_source_ready!(290) }
        .to raise_error(ArgumentError, /online-only/)
      expect(Open3).not_to have_received(:capture3)
    ensure
      file&.close!
    end
  end
end
