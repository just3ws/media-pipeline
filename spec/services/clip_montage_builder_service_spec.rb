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
        title: "A Small Daily Habit",
        status: :processed,
        privacy: "private",
        duration_seconds: 80.0,
        transcript_vtt: "WEBVTT\n\n00:00:13.500 --> 00:00:20.400\nA small habit helps the day go more smoothly.\n"
      )
      MediaAsset.create!(
        media_target: target,
        filename: "canceled_hit.mp4",
        title: "Canceled Routine",
        status: :canceled,
        privacy: "private",
        transcript_vtt: "WEBVTT\n\n00:00:01.000 --> 00:00:03.000\nThe everyday routine was canceled.\n"
      )

      results = described_class.search_transcripts("small habit", target_slug: target.slug)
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
      photo = File.join(tmpdir, "photo.jpg")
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
      expect(system(ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "color=c=orange:s=640x960", "-frames:v", "1", photo)).to be(true)

      File.write(vtt, <<~VTT)
        WEBVTT

        00:00:00.200 --> 00:00:01.400
        's First segment hook

        00:00:02.600 --> 00:00:03.800
        Second segment payoff
      VTT

      manifest = {
        "title" => "Synthetic Montage Test With Long Title",
        "output_slug" => "synthetic-montage-test",
        "audio_preset" => "broadcast_level",
        "audio_waveforms" => true,
        "crf" => 26,
        "transition_seconds" => 0,
        "photo_overlays" => [
          { "path" => photo, "crop" => [100, 100, 400, 400], "motion" => "gilliam_cutout", "phase" => 1.2, "start" => 0.5, "end" => 1.2 },
          { "path" => photo, "motion" => "kaleidoscope", "start" => 1.2, "end" => 1.8 }
        ],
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
      vtt_out = File.read(result.vtt_path)
      expect(vtt_out).to include("First segment hook", "Second segment payoff")
      expect(vtt_out).not_to include("'s First")
      expect(File.read(result.ass_path)).to include("SYNTHETIC MONTAGE TEST\\NWITH LONG TITLE", "> check passed", "Clip 1", "Clip 2")
      expect(File.file?(result.manifest_path)).to be(true)
      manifest_out = JSON.parse(File.read(result.manifest_path))
      expect(manifest_out["framing"]).to eq("auto")
      expect(manifest_out["guest_review_required"]).to be(false)
    end

    it "adds default breathing transitions and narrative throughline/seam overlays for multi-clip supercuts" do
      skip "ffmpeg-full not installed" unless File.executable?(ffmpeg)

      src = File.join(tmpdir, "seam_src.mp4")
      vtt = File.join(tmpdir, "seam_src.vtt")
      out_dir = File.join(tmpdir, "seam_out")
      ok = system(
        ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
        "-f", "lavfi", "-i", "color=c=navy:s=640x360:d=4",
        "-f", "lavfi", "-i", "sine=frequency=440:duration=4",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", src
      )
      expect(ok).to be(true)

      File.write(vtt, "WEBVTT\n\n00:00:00.200 --> 00:00:01.200\nFirst beat\n\n00:00:02.600 --> 00:00:03.600\nSecond beat\n")

      manifest = {
        "title" => "Panoramic View Supercut",
        "throughline" => "Panoramic View + OpenTelemetry: Tracing One Idea",
        "output_slug" => "panoramic-seam-test",
        "crf" => 26,
        "clips" => [
          { "source_path" => src, "vtt_path" => vtt, "start" => "00:00.0", "end" => "00:01.5", "label" => "Setup", "seam" => "Why traces need context" },
          { "source_path" => src, "vtt_path" => vtt, "start" => "00:02.5", "end" => "00:04.0", "label" => "Payoff", "seam" => "Closing the OTel loop" }
        ]
      }

      result = described_class.build(manifest, output_dir: out_dir, ffmpeg_bin: ffmpeg)
      expect(result.duration_seconds).to eq(3.45)
      ass = File.read(result.ass_path)
      expect(ass).to include("PANORAMIC VIEW", "OPENTELEMETRY")
      expect(ass).to include("1/2 | Setup | Why traces need context")
      expect(ass).to include("2/2 | Payoff | Closing the OTel loop")
    end

    it "records guest_review_required and speaker attribution badges for interview clips" do
      skip "ffmpeg-full not installed" unless File.executable?(ffmpeg)

      src = File.join(tmpdir, "interview_16x9.mp4")
      out_dir = File.join(tmpdir, "interview_out")
      ok = system(
        ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
        "-f", "lavfi", "-i", "color=c=darkgreen:s=640x360:d=2",
        "-f", "lavfi", "-i", "sine=frequency=330:duration=2",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", src
      )
      expect(ok).to be(true)

      manifest = {
        "title" => "UGtastic Interview Clip",
        "output_slug" => "ugtastic-interview-clip",
        "framing" => "pillarbox",
        "audio_preset" => "none",
        "crf" => 26,
        "clips" => [
          {
            "source_path" => src,
            "start" => 0,
            "end" => 1.5,
            "label" => "UGtastic 2013",
            "speaker" => "Aaron Bedra",
            "archive_source" => "interview-with-aaron-bedra"
          }
        ]
      }

      result = described_class.build(manifest, output_dir: out_dir, ffmpeg_bin: ffmpeg)
      manifest_out = JSON.parse(File.read(result.manifest_path))
      expect(manifest_out["guest_review_required"]).to be(true)
      expect(File.read(result.ass_path)).to include("UGtastic 2013 | Aaron Bedra")
    end
  end

  describe ".search_archive" do
    it "searches archive YAML transcripts and resolves speaker names and roles" do
      Dir.mktmpdir("archive-transcripts-") do |dir|
        File.write(File.join(dir, "interview-with-aaron-bedra.yml"), <<~YAML)
          ---
          speaker_map:
            M1:
              name: Mike Hall
              role: Interviewer, UGtastic
            S1:
              name: Aaron Bedra
              role: Clojure and functional programming
          turns:
          - speaker: S1
            text: Jim Weirich put together the Ruby Koans for learning Ruby.
        YAML

        results = described_class.search_archive("Ruby Koans", transcripts_dir: dir)
        expect(results.length).to eq(1)
        expect(results.first[:archive_slug]).to eq("interview-with-aaron-bedra")
        expect(results.first[:hits].first[:speaker]).to eq("Aaron Bedra (Clojure and functional programming)")
        expect(results.first[:hits].first[:excerpt]).to include("Ruby Koans")
      end
    end
  end
end
