# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "File Provider coordinated copy" do
  before do
    skip "NSFileCoordinator integration requires macOS" unless RUBY_PLATFORM.include?("darwin")
  end

  it "copies a local source through NSFileCoordinator into the requested destination" do
    Dir.mktmpdir("file_provider_copy") do |directory|
      source = File.join(directory, "source.mp4")
      destination = File.join(directory, "staging", "source.mp4")
      FileUtils.mkdir_p(File.dirname(destination))
      File.binwrite(source, SecureRandom.random_bytes(128 * 1024))

      stdout, stderr, status = Open3.capture3(
        "/usr/bin/swift",
        Rails.root.join("bin/media_pipeline_coordinated_copy.swift").to_s,
        source,
        destination,
        File.size(source).to_s
      )

      expect(status).to be_success, stderr
      expect(File.binread(destination)).to eq(File.binread(source))
      expect(stdout).to include("complete\t#{File.size(source)}")
    end
  end

  it "preserves the previous staging file when the coordinated source size is unexpected" do
    Dir.mktmpdir("file_provider_copy_mismatch") do |directory|
      source = File.join(directory, "source.mp4")
      destination = File.join(directory, "staging", "source.mp4")
      FileUtils.mkdir_p(File.dirname(destination))
      File.binwrite(source, "source bytes")
      File.binwrite(destination, "previous staging copy")

      _stdout, _stderr, status = Open3.capture3(
        "/usr/bin/swift",
        Rails.root.join("bin/media_pipeline_coordinated_copy.swift").to_s,
        source,
        destination,
        (File.size(source) + 1).to_s
      )

      expect(status).not_to be_success
      expect(File.binread(destination)).to eq("previous staging copy")
      expect(Dir.glob(File.join(File.dirname(destination), ".*.partial"))).to be_empty
    end
  end
end
