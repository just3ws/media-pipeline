# frozen_string_literal: true

require "rails_helper"
require "tempfile"

RSpec.describe VideoAutoGradeService do
  # Create a real (but empty) tempfile so File.exist? passes the guard in
  # run_ffprobe / run_loudnorm. The actual ffprobe/ffmpeg calls are always
  # stubbed via Open3, so the file contents are irrelevant.
  let(:video_tempfile) { Tempfile.new(["sample_video", ".mp4"]).tap(&:close) }
  let(:video_path)     { video_tempfile.path }

  after { video_tempfile.unlink }

  def build_service(opts = {})
    described_class.new(video_path: video_path, **opts)
  end

  describe ".grade" do
    context "when ffprobe raises (binary unavailable)" do
      before do
        # File exists so the guard passes; then Open3 raises as if the binary
        # is missing, which propagates to the rescue block in #grade.
        allow(Open3).to receive(:capture3).and_raise(Errno::ENOENT, "ffprobe not found")
      end

      it "returns a grade hash with error key and warn overall" do
        result = described_class.grade(
          video_path: video_path,
          ffprobe_bin: "/usr/bin/ffprobe",
          ffmpeg_bin:  "/usr/bin/ffmpeg"
        )
        expect(result).to have_key("graded_at")
        expect(result).to have_key("error")
        expect(result.dig("overall", "score")).to eq("warn")
      end
    end

    context "when ffprobe returns no streams" do
      let(:probe_json) { JSON.dump("format" => { "duration" => "60.0" }, "streams" => []) }

      before do
        allow(Open3).to receive(:capture3)
          .and_return([probe_json, "", instance_double(Process::Status, success?: true)])
      end

      it "fails video and audio dimensions" do
        result = described_class.grade(
          video_path: video_path,
          ffprobe_bin: "/usr/bin/ffprobe",
          ffmpeg_bin:  nil
        )
        expect(result.dig("video", "score")).to eq("fail")
        expect(result.dig("audio", "score")).to eq("fail")
      end
    end

    context "with a healthy probe result and no loudnorm pass" do
      let(:probe_json) do
        JSON.dump(
          "format"  => { "duration" => "3600.0" },
          "streams" => [
            { "codec_type" => "video", "codec_name" => "h264",
              "width" => 1920, "height" => 1080, "avg_frame_rate" => "30000/1001" },
            { "codec_type" => "audio", "codec_name" => "aac", "sample_rate" => "48000" }
          ]
        )
      end

      before do
        # Only ffprobe is called (ffmpeg_bin: nil suppresses loudnorm pass).
        allow(Open3).to receive(:capture3)
          .and_return([probe_json, "", instance_double(Process::Status, success?: true)])
      end

      it "gives good video score with correct resolution and fps" do
        result = described_class.grade(
          video_path:      video_path,
          transcript_text: "Hello " * 200,
          transcript_vtt:  "WEBVTT\n\n00:00:01.000 --> 00:00:03.000\nHello\n",
          duration_seconds: 3600.0,
          ffprobe_bin:     "/usr/bin/ffprobe",
          ffmpeg_bin:      nil
        )
        expect(result.dig("video", "score")).to eq("good")
        expect(result.dig("video", "resolution")).to eq("1920x1080")
        expect(result.dig("video", "fps")).to be_within(0.1).of(29.97)
      end

      it "scores transcript warn when wpm is too low" do
        result = described_class.grade(
          video_path:       video_path,
          transcript_text:  "Hello " * 200,   # 200 words / 60 min = 3.3 wpm
          transcript_vtt:   "WEBVTT\n\n00:00:01.000 --> 00:00:03.000\nHello\n",
          duration_seconds: 3600.0,
          ffprobe_bin:      "/usr/bin/ffprobe",
          ffmpeg_bin:       nil
        )
        expect(result.dig("transcript", "word_count")).to eq(200)
        expect(result.dig("transcript", "score")).to eq("warn")
        expect(result.dig("transcript", "notes").first).to match(/low words-per-minute/i)
      end

      it "gives overall good when all dimensions pass" do
        vtt_cues = (1..50).map { |i| "00:00:01.000 --> 00:00:03.000\nDistinct spoken line #{i}\n\n" }.join
        result = described_class.grade(
          video_path:       video_path,
          transcript_text:  "Hello " * 7000,  # ~116 wpm over 60 min -- in range
          transcript_vtt:   "WEBVTT\n\n#{vtt_cues}",
          duration_seconds: 3600.0,
          ffprobe_bin:      "/usr/bin/ffprobe",
          ffmpeg_bin:       nil
        )
        expect(result.dig("overall", "score")).to eq("good")
        expect(result.dig("overall", "recommend_decision")).to eq("publish")
        expect(result.dig("transcript", "unique_cue_ratio")).to eq(1.0)
      end

      it "fails transcript when Whisper enters a severe repetition loop" do
        looped_cues = (1..50).map { "00:00:01.000 --> 00:00:03.000\nRepeated stuck sentence\n\n" }.join
        result = described_class.grade(
          video_path:       video_path,
          transcript_text:  "Repeated stuck sentence " * 50,
          transcript_vtt:   "WEBVTT\n\n#{looped_cues}",
          duration_seconds: 600.0,
          ffprobe_bin:      "/usr/bin/ffprobe",
          ffmpeg_bin:       nil
        )
        expect(result.dig("transcript", "score")).to eq("fail")
        expect(result.dig("transcript", "unique_cue_ratio")).to be < 0.4
        expect(result.dig("overall", "score")).to eq("fail")
        expect(result.dig("transcript", "notes").join(" ")).to match(/repetition loop/i)
      end

      it "fails overall when video dimension fails" do
        bad_probe = JSON.dump(
          "format"  => { "duration" => "3600.0" },
          "streams" => [
            { "codec_type" => "video", "codec_name" => "h264",
              "width" => 320, "height" => 240, "avg_frame_rate" => "10/1" },
            { "codec_type" => "audio", "codec_name" => "aac", "sample_rate" => "48000" }
          ]
        )
        allow(Open3).to receive(:capture3)
          .and_return([bad_probe, "", instance_double(Process::Status, success?: true)])
        result = described_class.grade(
          video_path:       video_path,
          transcript_text:  "Hello " * 7000,
          duration_seconds: 3600.0,
          ffprobe_bin:      "/usr/bin/ffprobe",
          ffmpeg_bin:       nil
        )
        expect(result.dig("video", "score")).to eq("fail")
        expect(result.dig("overall", "score")).to eq("fail")
        expect(result.dig("overall", "recommend_decision")).to eq("hold_for_edit")
        expect(result.dig("overall", "editorial_hold_reasons")).to include(/Video Quality Flag/)
      end

      it "reports operational holds while keeping transcript warnings in their quality grade" do
        target = instance_double("MediaTarget", series_name: "Ramblin' & AImblin'", slug: "ramblin-amblin")
        asset = instance_double(
          "MediaAsset",
          editorial_review_required?: true,
          editorial_publication_cleared?: false,
          media_target: target,
          sidecar_data: { "title_review" => { "status" => "review_required", "reason" => "Profanity check" } }
        )
        result = described_class.grade(
          video_path:       video_path,
          transcript_text:  "Hello " * 200,
          duration_seconds: 3600.0,
          ffprobe_bin:      "/usr/bin/ffprobe",
          ffmpeg_bin:       nil,
          asset:            asset
        )
        hold_reasons = result.dig("overall", "editorial_hold_reasons")
        expect(hold_reasons).to include(/Target Policy: Raw recordings for 'Ramblin' & AImblin'/)
        expect(hold_reasons).to include(/Title Review Gate: Profanity check/)
        expect(hold_reasons).not_to include(/Transcript Quality Flag/)
        expect(result.dig("transcript", "score")).to eq("warn")
      end
    end

    context "fps calculation" do
      subject { described_class.new(video_path: video_path) }

      it "handles 30000/1001 ntsc correctly" do
        expect(subject.send(:evaluate_fps, "30000/1001")).to be_within(0.01).of(29.97)
      end

      it "returns 0.0 for 0/0" do
        expect(subject.send(:evaluate_fps, "0/0")).to eq(0.0)
      end

      it "returns 0.0 for blank" do
        expect(subject.send(:evaluate_fps, "")).to eq(0.0)
      end
    end
  end
end
