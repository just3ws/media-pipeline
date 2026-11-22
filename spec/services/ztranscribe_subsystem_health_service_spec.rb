# frozen_string_literal: true

require "rails_helper"

RSpec.describe ZtranscribeSubsystemHealthService do
  describe ".check" do
    it "audits all prerequisite layers of the ztranscribe subsystem" do
      result = described_class.check

      expect(result).to have_key(:status)
      expect(result).to have_key(:summary)
      expect(result).to have_key(:reasons)
      expect(result).to have_key(:layers)

      layers = result[:layers]
      expect(layers).to have_key(:silicon)
      expect(layers).to have_key(:binaries)
      expect(layers).to have_key(:weights)
      expect(layers).to have_key(:context_engine)
      expect(layers).to have_key(:diarization)
      expect(layers).to have_key(:telemetry)

      expect([:healthy, :degraded, :unhealthy]).to include(result[:status])
    end

    it "flags degraded status when intermittent error signals are detected in telemetry" do
      # Isolate telemetry classification from host-specific binaries and model weights.
      allow(described_class).to receive(:check_binaries).and_return({ status: :ok })
      allow(described_class).to receive(:check_model_weights).and_return({ status: :ok })
      allow(described_class).to receive(:check_recent_telemetry).and_return({
        status: :intermittent_failure,
        recent_failures_24h: 3,
        details: "3 transcription error signals detected in past 24h"
      })

      result = described_class.check

      expect(result[:status]).to eq(:degraded)
      expect(result[:reasons].first).to include("intermittent failure signals in last 24h")
      expect(result[:summary]).to include("operational with degraded signals")
    end

    it "flags unhealthy status when required binaries or model weights are missing" do
      allow(described_class).to receive(:check_binaries).and_return({
        status: :error,
        whisper_cli: "missing",
        ztranscribe: "missing",
        ffmpeg: "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg",
        ffprobe: "/opt/homebrew/opt/ffmpeg-full/bin/ffprobe"
      })

      result = described_class.check

      expect(result[:status]).to eq(:unhealthy)
      expect(result[:reasons].first).to include("Required transcription binaries missing")
    end

    it "prefers keg-only ffmpeg-full binaries over core homebrew binaries when present" do
      allow(File).to receive(:exist?).and_call_original
      allow(File).to receive(:executable?).and_call_original
      allow(File).to receive(:exist?).with("/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg").and_return(true)
      allow(File).to receive(:executable?).with("/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg").and_return(true)
      allow(File).to receive(:exist?).with("/opt/homebrew/opt/ffmpeg-full/bin/ffprobe").and_return(true)
      allow(File).to receive(:executable?).with("/opt/homebrew/opt/ffmpeg-full/bin/ffprobe").and_return(true)

      binaries = described_class.send(:check_binaries)
      expect(binaries[:ffmpeg]).to eq("/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg")
      expect(binaries[:ffprobe]).to eq("/opt/homebrew/opt/ffmpeg-full/bin/ffprobe")
    end

    it "consumes the ztranscribe.doctor.v1 JSON contract for binaries and profile weights" do
      doctor_payload = {
        "schema_version" => "ztranscribe.doctor.v1",
        "status" => "ok",
        "version" => "0879026.M3",
        "models_dir" => "/tmp/models",
        "default_profile" => "standard",
        "ztranscribe_bin" => "/usr/local/bin/ztranscribe",
        "binaries" => {
          "whisper_cli" => { "present" => true, "path" => "/opt/homebrew/bin/whisper-cli" },
          "ffmpeg" => { "present" => true, "path" => "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg" },
          "ffprobe" => { "present" => true, "path" => "/opt/homebrew/opt/ffmpeg-full/bin/ffprobe" }
        },
        "profiles" => {
          "standard" => {
            "model_file" => "ggml-large-v3-turbo.bin",
            "path" => "/tmp/models/ggml-large-v3-turbo.bin",
            "present" => true,
            "size_gb" => 1.5
          }
        }
      }
      allow(described_class).to receive(:fetch_doctor_report).and_return(doctor_payload)

      result = described_class.check

      expect(result[:contract_version]).to eq("ztranscribe.doctor.v1")
      expect(result[:ztranscribe_version]).to eq("0879026.M3")
      expect(result.dig(:layers, :binaries, :source)).to eq("ztranscribe.doctor.v1")
      expect(result.dig(:layers, :weights, :active_model)).to eq("ggml-large-v3-turbo.bin")
      expect(result.dig(:layers, :weights, :status)).to eq(:ok)
    end
  end

  describe ".badge" do
    it "returns formatted badge attributes for visual rendering" do
      badge = described_class.badge

      expect(badge).to have_key(:label)
      expect(badge).to have_key(:color)
      expect(badge).to have_key(:bg)
      expect(badge).to have_key(:border)
    end
  end
end
