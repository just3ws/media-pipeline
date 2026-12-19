# frozen_string_literal: true

require "rails_helper"
require "open3"
require "tmpdir"

RSpec.describe ProfanityReviewService do
  let(:tmpdir) { Dir.mktmpdir("profanity-review-") }
  let(:source) { File.join(tmpdir, "source.mp4") }
  let(:ffmpeg_bin) { PipelineConfigService.ffmpeg_bin }
  let(:vtt) { "WEBVTT\n\n1\n00:00:00.000 --> 00:00:02.000\nfuck\n" }
  let(:review_data) do
    {
      "matches" => [{
        "id" => "p1", "word" => "fuck", "category" => "f_word",
        "start_s" => 0.5, "end_s" => 1.0, "confidence" => 0.99,
        "confidence_band" => "high", "timing_source" => "whisper_token_timestamps",
        "auto_bleep" => true, "decision" => "bleep", "cue_index" => 0
      }]
    }
  end

  before do
    skip "ffmpeg is unavailable" unless ffmpeg_bin.present? && File.executable?(ffmpeg_bin)

    system(ffmpeg_bin, "-hide_banner", "-loglevel", "error", "-y",
      "-f", "lavfi", "-i", "color=c=blue:s=320x240:d=2",
      "-f", "lavfi", "-i", "sine=frequency=440:duration=2",
      "-shortest", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", source,
      out: File::NULL, err: File::NULL)
  end

  after do
    FileUtils.remove_entry(tmpdir) if File.directory?(tmpdir)
  end

  it "renders a bleeped delivery copy with the configured lavfi tone" do
    allow(PipelineConfigService).to receive(:profanity_filter).and_return(
      "scan_enabled" => true, "auto_bleep" => true, "beep_frequency_hz" => 880, "beep_gain" => 0.65
    )
    asset = instance_double(MediaAsset, id: 656)
    service = described_class.new(vtt, review_data: review_data)

    result = service.prepare_upload_copy(asset: asset, working_file: source, ffmpeg_bin: ffmpeg_bin)

    expect(result.applied).to be(true)
    expect(File.file?(result.path)).to be(true)
    expect(result.caption_vtt).to include("[bleep]")
    expect(result.matches.map(&:id)).to eq(["p1"])
    expect(filtered_peak_db(result.path, start_s: 0.7)).to be > -30
    expect(filtered_peak_db(result.path, start_s: 1.3)).to be < -30
  end

  def filtered_peak_db(path, start_s:)
    _stdout, stderr, status = Open3.capture3(ffmpeg_bin, "-hide_banner", "-ss", start_s.to_s,
      "-t", "0.2", "-i", path, "-af", "bandpass=f=880:width_type=h:width=80,volumedetect", "-f", "null", "-")
    raise "FFmpeg volume analysis failed: #{stderr.lines.first}" unless status.success?

    stderr[/max_volume:\s*(-?[\d.]+) dB/, 1].to_f
  end
end
