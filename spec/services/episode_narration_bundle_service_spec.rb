# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeNarrationBundleService do
  let(:package_id) { "episode-#{"a" * 24}" }
  let(:package_sha256) { "b" * 64 }
  let(:script) { "The machine says hello. Then it wanders home." }
  let(:package) do
    {
      "series" => { "slug" => "ramblin-aimblin" },
      "release" => { "ai_disclosure" => "This includes a distinct synthetic narrator." },
      "storyboard" => [
        { "beat_id" => "beat-001", "asset_source_id" => "source-001", "voice_treatment" => "synthetic_narration" }
      ],
      "artifacts" => [{ "kind" => "episode_script", "content" => script }]
    }
  end
  let(:record) { { "status" => "approved_for_render", "package_sha256" => package_sha256, "package" => package } }
  let(:package_store) { double(read: record) }
  let(:input_root) { Dir.mktmpdir("episode-narration-spec") }
  let(:screen) do
    EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil)
  end
  let(:runner) do
    status = Struct.new(:success?).new(true)
    lambda do |*command, **_options|
      if command.first == "espeak"
        File.write(command.fetch(command.index("-w") + 1), "wav fixture")
        ["", "", status]
      elsif command.first == "ffmpeg"
        File.write(command.last, "joined wav fixture")
        ["", "", status]
      elsif command.first == "ffprobe"
        duration = File.basename(command.last).start_with?("beat-") ? "2.0" : "1.0"
        ["#{duration}\n", "", status]
      else
        raise "unexpected_command"
      end
    end
  end
  let(:service) do
    described_class.new(
      package_store: package_store, input_root: input_root, espeak_ng: "espeak",
      ffmpeg: "ffmpeg", ffprobe: "ffprobe", command_runner: runner,
      artifact_screen: ->(_text, **_options) { screen }
    )
  end
  let(:plan) do
    {
      "schema_version" => "1.0", "package_id" => package_id, "package_sha256" => package_sha256,
      "voice" => "en-us", "speed_wpm" => 165, "pitch" => 42,
      "beats" => [{
        "beat_id" => "beat-001", "source_id" => "source-001",
        "lines" => ["The machine says hello.", "Then it wanders home."]
      }]
    }
  end

  after { FileUtils.remove_entry(input_root) }

  it "creates private hash-bound audio and matching VTT from approved script lines" do
    result = service.narrate(plan, scanner_path: "/local/scanner")

    expect(result.error_codes).to eq([])
    expect(result).to be_ready
    beat = result.beats.fetch(0)
    expect(beat).to include("beat_id" => "beat-001", "audio_sha256" => Digest::SHA256.hexdigest("joined wav fixture"))
    expect(File.binread(beat.fetch("captions_path"))).to include("The machine says hello.", "Then it wanders home.")
    expect(File.stat(beat.fetch("audio_path")).mode & 0o077).to eq(0)
    expect(File.stat(beat.fetch("captions_path")).mode & 0o077).to eq(0)
  end

  it "reuses exact manifest-bound narration after a retry without regenerating audio" do
    first = service.narrate(plan, scanner_path: "/local/scanner")
    expect(first).to be_ready
    allow(runner).to receive(:call).and_wrap_original do |original, *command, **options|
      raise "audio_regenerated" if %w[espeak ffmpeg].include?(command.first)

      original.call(*command, **options)
    end

    retry_result = service.narrate(plan, scanner_path: "/local/scanner")

    expect(retry_result).to be_ready
    expect(retry_result.beats.map { |beat| beat.slice("audio_sha256", "captions_sha256") }).to eq(
      first.beats.map { |beat| beat.slice("audio_sha256", "captions_sha256") }
    )
  end

  it "holds narration that adds words absent from the approved script" do
    plan["beats"][0]["lines"][0] = "An invented claim."

    result = service.narrate(plan)

    expect(result.error_codes).to eq(["narration_text_not_in_script"])
    expect(Dir.glob(File.join(input_root, "**", "*.wav"))).to be_empty
  end

  it "holds stale package hashes before running the voice tool" do
    plan["package_sha256"] = "c" * 64
    expect(runner).not_to receive(:call)

    result = service.narrate(plan)

    expect(result.error_codes).to eq(["stale_package_hash"])
  end

  it "holds when a deterministic screen flags a narration line" do
    flagged = EpisodeArtifactScreenService::Result.new(
      status: "review_required", findings: [{ "detector" => "private-context" }], error_code: nil
    )
    allow(service.instance_variable_get(:@artifact_screen)).to receive(:call).and_return(flagged)

    result = service.narrate(plan)

    expect(result.error_codes).to eq(["narration_screen_required"])
    expect(Dir.glob(File.join(input_root, "**", "*.wav"))).to be_empty
  end

  it "supports local macOS neural voice synthesis with EBU R128 loudness normalization" do
    say_commands = []
    ffmpeg_commands = []
    status = Struct.new(:success?).new(true)
    neural_runner = lambda do |*command, **_options|
      if command.first == "say"
        say_commands << command
        File.write(command.fetch(command.index("-o") + 1), "aiff fixture")
        ["", "", status]
      elsif command.first == "ffmpeg"
        ffmpeg_commands << command
        File.write(command.last, "wav fixture")
        ["", "", status]
      elsif command.first == "ffprobe"
        duration = File.basename(command.last).start_with?("beat-") ? "2.0" : "1.0"
        ["#{duration}\n", "", status]
      else
        raise "unexpected_command: #{command.first}"
      end
    end
    neural_service = described_class.new(
      package_store: package_store, input_root: input_root, espeak_ng: "espeak", macos_say: "say",
      ffmpeg: "ffmpeg", ffprobe: "ffprobe", command_runner: neural_runner,
      artifact_screen: ->(_text, **_options) { screen }
    )
    neural_plan = plan.merge("voice" => "macos:Zoe (Premium)", "speed_wpm" => 175)

    result = neural_service.narrate(neural_plan, scanner_path: "/local/scanner")

    expect(result).to be_ready
    expect(say_commands.length).to eq(2)
    expect(say_commands.first).to include("-v", "Zoe (Premium)", "-r", "175")
    expect(ffmpeg_commands.last).to include("-af", "loudnorm=I=-14:TP=-1.5:LRA=11")
  end

  it "applies TTS pronunciation lexicon to speech without altering displayed captions" do
    spoken = service.send(:spoken_text, "At Ogilvie station, just3ws and SCMC discussed UGtastic.")

    expect(spoken).to include("Oh-gull-vee", "just three double yous", "S C M C", "Yoogtastic")
  end

  it "synthesizes Mike's authorized voice via mlx-audio Chatterbox Turbo and normalizes to -14 LUFS" do
    ref_wav = File.join(input_root, "mike-ref.wav")
    File.binwrite(ref_wav, "RIFF")
    uvx_commands = []
    ffmpeg_commands = []
    chatterbox_runner = lambda do |*command|
      case command.first
      when "uvx"
        uvx_commands << command
        out_dir = command[command.index("--output_path") + 1]
        prefix = command[command.index("--file_prefix") + 1]
        File.binwrite(File.join(out_dir, "#{prefix}_000.wav"), "RIFF")
        ["", "", instance_double(Process::Status, success?: true)]
      when "ffmpeg"
        ffmpeg_commands << command
        File.binwrite(command.last, "RIFF")
        ["", "", instance_double(Process::Status, success?: true)]
      when "ffprobe"
        duration = command.last.include?("beat-") ? "5.0\n" : "2.5\n"
        [duration, "", instance_double(Process::Status, success?: true)]
      end
    end
    mike_service = described_class.new(
      package_store: package_store, input_root: input_root, espeak_ng: "espeak", macos_say: "say",
      ffmpeg: "ffmpeg", ffprobe: "ffprobe", uvx_bin: "uvx", mike_ref_wav: ref_wav,
      command_runner: chatterbox_runner, artifact_screen: ->(_text, **_options) { screen }
    )
    mike_plan = plan.merge("voice" => EpisodeConfig::MIKE_VOICE_ID)

    result = mike_service.narrate(mike_plan, scanner_path: "/local/scanner")

    expect(result).to be_ready
    expect(uvx_commands.length).to eq(2)
    expect(uvx_commands.first).to include("mlx_audio.tts.generate", "--ref_audio", ref_wav)
    expect(ffmpeg_commands.last).to include("-af", "loudnorm=I=-14:TP=-1.5:LRA=11")
  end

  it "logs TTS stderr when synthesis fails" do
    failing_runner = lambda do |*command, **_options|
      if command.first == "espeak"
        ["", "espeak error: bad voice", instance_double(Process::Status, success?: false, exitstatus: 1)]
      else
        ["", "", instance_double(Process::Status, success?: true, exitstatus: 0)]
      end
    end
    failing_service = described_class.new(
      package_store: package_store, input_root: input_root, espeak_ng: "espeak", macos_say: "say",
      ffmpeg: "ffmpeg", ffprobe: "ffprobe",
      command_runner: failing_runner, artifact_screen: ->(_text, **_options) { screen }
    )
    allow(Rails.logger).to receive(:error)

    result = failing_service.narrate(plan.merge("voice" => "en-us"), scanner_path: "/local/scanner")

    expect(result).not_to be_ready
    expect(result.error_codes).to eq(["narration_voice_generation_failed"])
    expect(Rails.logger).to have_received(:error).with(/espeak-ng failed: espeak error: bad voice/)
  end

  it "stages cloud-backed reference audio via coordinated copy before running mlx-audio" do
    ref_wav = File.join(input_root, "mike-ref.wav")
    File.binwrite(ref_wav, "RIFF1234")
    swift_commands = []
    uvx_commands = []

    runner = lambda do |*command|
      case command.first
      when "/usr/bin/swift"
        swift_commands << command
        File.binwrite(command[3], "RIFF1234")
        ["complete\t8\t8\n", "", instance_double(Process::Status, success?: true, exitstatus: 0)]
      when "uvx"
        uvx_commands << command
        out_dir = command[command.index("--output_path") + 1]
        prefix = command[command.index("--file_prefix") + 1]
        File.binwrite(File.join(out_dir, "#{prefix}_000.wav"), "RIFF")
        ["", "", instance_double(Process::Status, success?: true, exitstatus: 0)]
      when "ffmpeg"
        File.binwrite(command.last, "RIFF")
        ["", "", instance_double(Process::Status, success?: true, exitstatus: 0)]
      when "ffprobe"
        duration = command.last.include?("beat-") ? "5.0\n" : "2.5\n"
        [duration, "", instance_double(Process::Status, success?: true, exitstatus: 0)]
      end
    end

    mike_service = described_class.new(
      package_store: package_store, input_root: input_root, espeak_ng: "espeak", macos_say: "say",
      ffmpeg: "ffmpeg", ffprobe: "ffprobe", uvx_bin: "uvx", mike_ref_wav: ref_wav,
      command_runner: runner, artifact_screen: ->(_text, **_options) { screen }
    )
    allow(mike_service).to receive(:cloud_backed_path?).with(ref_wav).and_return(true)

    result = mike_service.narrate(plan.merge("voice" => EpisodeConfig::MIKE_VOICE_ID), scanner_path: "/local/scanner")

    expect(result).to be_ready
    expect(swift_commands.length).to eq(1)
    expect(swift_commands.first[1]).to eq(described_class::COORDINATED_COPY_HELPER)
    expect(uvx_commands.length).to eq(2)
    expect(uvx_commands.first[uvx_commands.first.index("--ref_audio") + 1]).to end_with("/mike-ref.wav")
  end
end
