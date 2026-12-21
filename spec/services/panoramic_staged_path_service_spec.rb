# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe PanoramicStagedPathService do
  it "maps observed staged files to configured logical boundaries without exposing physical paths" do
    Dir.mktmpdir("panoramic-staged") do |root|
      path = File.join(root, "ramblin-amblin", "staged", "VID_20261221_064738.mp4")
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "fixture")
      allow(PipelineConfigService).to receive(:unique_intake_roots).and_return([root])
      allow(PipelineStatusService).to receive(:staged_card_payloads).and_return([
        { filename: "VID_20261221_064738.mp4", target_slug: "ramblin-amblin", file_path: path,
          size_bytes: 7, recorded_at: "2026-12-21T06:47:38Z" }
      ])

      result = described_class.report.fetch(0)

      expect(result).to include(
        "logical_boundary_uri" => "maildir://ramblin-amblin/staged/VID_20261221_064738.mp4",
        "physical_path_verified" => true,
        "configured_root_match" => true,
        "file_exists" => true,
        "duplicate_name_candidate" => false,
        "duplicate_content_state" => "not_hash_verified",
        "catalog_identity" => nil,
        "journey_id" => nil,
        "next_flow_id" => "media-publication.v3",
        "next_expected_boundary" => "intake.handoff_to_hydration",
        "promotion_observed" => false
      )
      expect(result.to_json).not_to include(root)
    end
  end

  it "reports a path outside configured roots as unverified" do
    allow(PipelineConfigService).to receive(:unique_intake_roots).and_return(["/known/root"])
    allow(PipelineStatusService).to receive(:staged_card_payloads).and_return([
      { filename: "camera.mp4", target_slug: "ramblin-amblin", file_path: "/unknown/root/ramblin-amblin/staged/camera.mp4",
        size_bytes: 10, recorded_at: nil }
    ])

    result = described_class.report.fetch(0)

    expect(result).to include("physical_path_verified" => false, "configured_root_match" => false)
  end

  it "flags a duplicate-style filename without claiming equal content" do
    allow(PipelineConfigService).to receive(:unique_intake_roots).and_return(["/known/root"])
    allow(PipelineStatusService).to receive(:staged_card_payloads).and_return([
      { filename: "camera (1).mp4", target_slug: "ramblin-amblin", file_path: "/known/root/ramblin-amblin/staged/camera (1).mp4",
        size_bytes: 10, recorded_at: nil }
    ])

    result = described_class.report.fetch(0)

    expect(result).to include("duplicate_name_candidate" => true, "duplicate_content_state" => "not_hash_verified")
  end
end
