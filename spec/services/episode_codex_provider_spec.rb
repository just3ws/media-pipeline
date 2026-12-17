# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeCodexProvider do
  it "passes temporary image attachments to codex exec without shell interpolation" do
    Dir.mktmpdir("codex-image-spec-") do |directory|
      image = File.join(directory, "frame.jpg")
      File.write(image, "image bytes")
      captured_command = nil
      runner = lambda do |command, _request, _working_dir|
        captured_command = command
        output_path = command[command.index("--output-last-message") + 1]
        File.write(output_path, JSON.generate(topic: "A Normal Day"))
        ["", "", instance_double(Process::Status, success?: true)]
      end

      response = described_class.ask(
        instructions: "Observe the frame.",
        prompt: "Describe it.",
        schema: { type: "object" },
        images: [image],
        codex_bin: RbConfig.ruby,
        command_runner: runner
      )

      expect(captured_command).to include("--image", File.realpath(image))
      expect(captured_command).to include("--ask-for-approval", "never", "exec", "--sandbox", "read-only")
      expect(captured_command).to include("--disable", "shell_tool", "--disable", "unified_exec", "--disable", "apps")
      expect(response.provider).to eq("codex_cli")
      expect(JSON.parse(response.content)).to eq("topic" => "A Normal Day")
    end
  end
end
