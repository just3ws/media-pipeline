# frozen_string_literal: true

require "json"
require "open3"
require "tempfile"
require "tmpdir"
require "timeout"
require_relative "pipeline_config_service"

# Invokes Codex CLI in an isolated, read-only, non-interactive process.
class EpisodeCodexProvider
  DEFAULT_BIN = "/opt/homebrew/bin/codex"
  DEFAULT_TIMEOUT = "300"
  Response = Data.define(:content, :provider, :model)

  class << self
    def enabled?
      PipelineConfigService.episode_llm_backend == "codex"
    end

    def model_label
      PipelineConfigService.episode_codex_model.presence || "codex-default"
    end

    def ask(instructions:, prompt:, schema:, codex_bin: PipelineConfigService.episode_codex_bin,
      timeout: PipelineConfigService.episode_codex_timeout, command_runner: nil)
      raise ArgumentError, "codex_binary_unavailable" unless executable_available?(codex_bin)

      Dir.mktmpdir("episode-codex-") do |working_dir|
        schema_path = File.join(working_dir, "schema.json")
        output_path = File.join(working_dir, "response.json")
        File.write(schema_path, JSON.generate(schema), mode: "w", perm: 0o600)
        command = [codex_bin, "exec", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only",
          "--output-schema", schema_path, "--output-last-message", output_path, "--color", "never"]
        model = PipelineConfigService.episode_codex_model.to_s.strip
        command.concat(["--model", model]) unless model.empty?
        command.concat(["-"])
        request = ["SYSTEM INSTRUCTIONS:", instructions.to_s.strip, "", "INPUT PAYLOAD (JSON):", prompt.to_s,
          "", "Return only JSON matching the supplied output schema."].join("\n")

        _stdout, _stderr, status = Timeout.timeout(timeout.to_i) do
          if command_runner
            command_runner.call(command, request, working_dir)
          else
            Open3.capture3(*command, stdin_data: request, chdir: working_dir, binmode: true)
          end
        end
        raise "codex_invocation_failed" unless status&.success?

        body = File.read(output_path)
        JSON.parse(body)
        Response.new(content: body, provider: "codex_cli", model: model_label)
      end
    rescue JSON::ParserError
      raise "codex_response_invalid_json"
    end

    private

    def executable_available?(path)
      path.to_s.include?(File::SEPARATOR) ? File.file?(path.to_s) && File.executable?(path.to_s) : !!system("which", path.to_s, out: File::NULL, err: File::NULL)
    end
  end
end
