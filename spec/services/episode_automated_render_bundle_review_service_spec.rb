# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeAutomatedRenderBundleReviewService do
  let(:service) { described_class.new }

  it "accepts only original graphics and distinct synthetic narration in the automated scope" do
    beat = {
      "visual_treatment" => "original_graphic", "voice_treatment" => "synthetic_narration",
      "ai_depiction_of_real_person" => false, "voice_clone" => false,
      "rights" => "cleared", "consent" => "not_applicable"
    }
    expect(service.send(:supported_media_scope?, "storyboard" => [beat])).to be(true)
    expect(service.send(:supported_media_scope?, "storyboard" => [beat.merge("voice_clone" => true)])).to be(true)
    expect(service.send(:supported_media_scope?, "storyboard" => [beat.merge("ai_depiction_of_real_person" => true)])).to be(false)
    expect(service.send(:supported_media_scope?, "storyboard" => [beat.merge("visual_treatment" => "source_footage")])).to be(false)
  end

  it "requires every caption cue to match the approved script exactly" do
    package = { "artifacts" => [{ "kind" => "episode_script", "content" => "A source grounded line." }] }
    vtt = "WEBVTT\n\n1\n00:00:00.000 --> 00:00:02.000\nA source grounded line.\n"
    expect(service.send(:valid_captions?, vtt, package)).to be(true)
    expect(service.send(:valid_captions?, vtt.sub("grounded", "invented"), package)).to be(false)
  end

  it "requires private metadata and the approved AI disclosure" do
    package = { "release" => { "ai_disclosure" => "AI-created perspective." } }
    metadata = { "privacy" => "private", "ai_disclosure" => "AI-created perspective.", "title" => "Episode", "description" => "Sources" }
    expect(service.send(:valid_metadata?, metadata, package)).to be(true)
    expect(service.send(:valid_metadata?, metadata.merge("privacy" => "public"), package)).to be(false)
  end

  it "requires H.264/AAC 1080p media with clean metadata" do
    media = {
      "streams" => [
        { "codec_type" => "video", "codec_name" => "h264", "width" => 1920, "height" => 1080, "tags" => {} },
        { "codec_type" => "audio", "codec_name" => "aac", "tags" => {} }
      ], "format" => { "duration" => "65.5", "tags" => {} }
    }
    expect(service.send(:valid_media_metadata?, media)).to be(true)
    expect(service.send(:valid_media_metadata?, media.merge("format" => { "duration" => "65.5", "tags" => { "location" => "hidden" } }))).to be(false)
    expect(service.send(:valid_media_metadata?, media.merge("format" => { "duration" => "65.5", "tags" => { "encoder" => "ffmpeg" } }))).to be(true)
  end

  it "accepts vertical Shorts up to three minutes and rejects horizontal or overlength Shorts" do
    short = {
      "streams" => [
        { "codec_type" => "video", "codec_name" => "h264", "width" => 1080, "height" => 1920, "tags" => {} },
        { "codec_type" => "audio", "codec_name" => "aac", "tags" => {} }
      ], "format" => { "duration" => "179.9", "tags" => {} }
    }
    expect(service.send(:valid_media_metadata?, short, format: "short")).to be(true)
    expect(service.send(:valid_media_metadata?, short.merge("format" => { "duration" => "180.1", "tags" => {} }), format: "short")).to be(false)
    expect(service.send(:valid_media_metadata?, short.merge("streams" => [
      { "codec_type" => "video", "codec_name" => "h264", "width" => 1920, "height" => 1080, "tags" => {} },
      short.fetch("streams").last
    ]), format: "short")).to be(false)
  end

  it "validates EBU R128 integrated loudness and rejects silent or overdriven audio" do
    expect(service.send(:valid_audio_loudness?, -14.2)).to be(true)
    expect(service.send(:valid_audio_loudness?, -60.0)).to be(false)
    expect(service.send(:valid_audio_loudness?, -2.0)).to be(false)
    expect(service.send(:valid_audio_loudness?, nil)).to be(false)
  end

  it "validates visual black-frame ratio and rejects blank or all-black renders" do
    expect(service.send(:valid_visual_ratio?, 0.0)).to be(true)
    expect(service.send(:valid_visual_ratio?, 0.15)).to be(true)
    expect(service.send(:valid_visual_ratio?, 0.95)).to be(false)
    expect(service.send(:valid_visual_ratio?, nil)).to be(false)
  end

  it "parses ffmpeg blackdetect durations into a clamped ratio" do
    runner = ->(*_cmd) { ["", "[blackdetect @ 0x1] black_start:0 black_end:2.5 black_duration:2.5\n", instance_double(Process::Status, success?: true)] }
    probed_service = described_class.new(command_runner: runner)

    expect(probed_service.send(:probe_black_frame_ratio, "/tmp/demo.mp4", duration: 50.0)).to eq(0.05)
  end
end
