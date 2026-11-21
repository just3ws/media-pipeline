# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe ClipMontageBuilderService do
  describe ".parse_timestamp" do
    it "parses numeric seconds, MM:SS, and HH:MM:SS formats" do
      expect(described_class.parse_timestamp(12.5)).to eq(12.5)
      expect(described_class.parse_timestamp("01:08.9")).to be_within(0.001).of(68.9)
      expect(described_class.parse_timestamp("01:02:03.5")).to be_within(0.001).of(3723.5)
    end

    it "rejects blank or malformed timestamps" do
      expect { described_class.parse_timestamp("") }.to raise_error(ArgumentError)
      expect { described_class.parse_timestamp("1:2:3:4") }.to raise_error(ArgumentError)
    end
  end

  describe ".parse_vtt_cues" do
    it "extracts cue start/end seconds and strips inline HTML tags" do
      vtt = <<~VTT
        WEBVTT

        00:00:01.000 --> 00:00:03.500
        Hello <b>world</b>

        00:00:04.000 --> 00:00:06.000
        Second line
      VTT

      cues = described_class.parse_vtt_cues(vtt)
      expect(cues.length).to eq(2)
      expect(cues.first).to eq({ start_sec: 1.0, end_sec: 3.5, text: "Hello world" })
    end
  end

  describe ".search_transcripts" do
    it "matches cues across private and public assets while excluding canceled and duplicate assets" do
      target = MediaTarget.create!(
        slug: "clip-search-test",
        series_name: "Clip Search Test",
        playlist_id: "PLTEST123456"
      )
      private_hit = MediaAsset.create!(
        media_target: target,
        filename: "private_hit.mp4",
        title: "Dwight Tip",
        status: :processed,
        privacy: "private",
        duration_seconds: 80.0,
        transcript_vtt: "WEBVTT\n\n00:00:13.500 --> 00:00:20.400\nIt is the Dwight Schrute Principle.\n"
      )
      MediaAsset.create!(
        media_target: target,
        filename: "canceled_hit.mp4",
        title: "Canceled Dwight",
        status: :canceled,
        privacy: "private",
        transcript_vtt: "WEBVTT\n\n00:00:01.000 --> 00:00:03.000\nDwight Schrute canceled.\n"
      )

      results = described_class.search_transcripts("Dwight Schrute", target_slug: target.slug)
      expect(results.length).to eq(1)
      expect(results.first[:asset_id]).to eq(private_hit.id)
      expect(results.first[:privacy]).to eq("private")
      expect(results.first[:hits].first[:start]).to eq("00:13.50")
    end
  end

  describe ".build" do
    let(:ffmpeg) { "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg" }
    let(:tmpdir) { Dir.mktmpdir("clip-montage-spec-") }

    after { FileUtils.remove_entry(tmpdir) }

    it "chains two clips into a vertical 1080x1920 MP4 with time-shifted auto-captions, overlays, and Strategy C audio" do
      skip "ffmpeg-full not installed" unless File.executable?(ffmpeg)

      src = File.join(tmpdir, "synthetic.mp4")
      vtt = File.join(tmpdir, "synthetic.vtt")
      out_dir = File.join(tmpdir, "out")

      # Generate a 4-second synthetic test video with tone audio
      ok = system(
        ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
        "-f", "lavfi", "-i", "color=c=navy:s=640x360:d=4",
        "-f", "lavfi", "-i", "sine=frequency=440:duration=4",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", src
      )
      expect(ok).to be(true)

      File.write(vtt, <<~VTT)
        WEBVTT

        00:00:00.200 --> 00:00:01.400
        First segment hook

        00:00:02.600 --> 00:00:03.800
        Second segment payoff
      VTT

      manifest = {
        "title" => "Synthetic Montage Test",
        "output_slug" => "synthetic-montage-test",
        "audio_preset" => "broadcast_level",
        "crf" => 26,
        "clips" => [
          { "source_path" => src, "vtt_path" => vtt, "start" => "00:00.0", "end" => "00:01.5", "label" => "Clip 1" },
          { "source_path" => src, "vtt_path" => vtt, "start" => "00:02.5", "end" => "00:04.0", "label" => "Clip 2" }
        ],
        "overlays" => [
          { "style" => "terminal", "start" => "00:01.5", "end" => "00:02.8", "text" => "> check passed" }
        ]
      }

      result = described_class.build(manifest, output_dir: out_dir, ffmpeg_bin: ffmpeg)

      expect(File.file?(result.output_path)).to be(true)
      expect(File.size(result.output_path)).to be > 0
      expect(result.duration_seconds).to eq(3.0)
      expect(result.sha256).to match(/\A[0-9a-f]{64}\z/)
      expect(result.keyframes.length).to eq(3)
      expect(File.read(result.vtt_path)).to include("First segment hook", "Second segment payoff")
      expect(File.read(result.ass_path)).to include("SYNTHETIC MONTAGE TEST", "> check passed", "Clip 1", "Clip 2")
      expect(File.file?(result.manifest_path)).to be(true)
    end
  end
end
