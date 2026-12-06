# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe GoogleDriveArchiveService do
  let(:tmpdir) { Dir.mktmpdir("drive-archive-spec-") }
  let(:source_mp4) { File.join(tmpdir, "sample.mp4") }
  let(:client) { instance_double(GoogleDriveClient) }

  before { File.write(source_mp4, "mp4-bytes") }
  after { FileUtils.remove_entry(tmpdir) }

  it "extracts m4a and uploads only audio for audio_only mode" do
    allow(client).to receive(:list_files).and_return([{ "id" => "CH_ROOT" }])
    allow(client).to receive(:find_or_create_folder).with(name: "transcriptions-archive", parent_id: "CH_ROOT").and_return({ "id" => "ARC_ROOT" })
    allow(client).to receive(:find_or_create_folder).with(name: "audio", parent_id: "ARC_ROOT").and_return({ "id" => "AUD_DIR" })

    allow(Open3).to receive(:capture3) do |*_cmd|
      File.write("#{source_mp4}.archive.m4a", "m4a-bytes")
      ["", "", instance_double(Process::Status, success?: true)]
    end

    expect(client).to receive(:upload_media_file).with(
      local_path: "#{source_mp4}.archive.m4a",
      name: "alan-watts.m4a",
      parent_id: "AUD_DIR",
      mime_type: "audio/mp4"
    ).and_return({ "id" => "DRV_AUD_1", "webViewLink" => "https://drive.google.com/file/d/DRV_AUD_1/view" })

    result = described_class.archive!(
      local_media_path: source_mp4,
      title: "Alan Watts",
      mode: "audio_only",
      client: client
    )

    expect(result[:drive_audio_file_id]).to eq("DRV_AUD_1")
    expect(result[:drive_video_file_id]).to be_nil
  end
end
