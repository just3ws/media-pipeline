# frozen_string_literal: true

require "json"
require "open3"
require "tempfile"

# Invokes the local Antigravity CLI (`agy`) in non-interactive print mode with
# JSON Schema enforcement. Callers must gate every public source passage through
# EpisodeModelInputGate and EpisodeArtifactScreenService before calling this
# provider, and must screen the returned text before storing or using it.
class EpisodeAgyProvider
  DEFAULT_BIN = "/opt/homebrew/bin/agy"
  DEFAULT_TIMEOUT = "300s"
  DEFAULT_EFFORT = "low"

  Response = Data.define(:content, :provider, :model)

  class << self
    def enabled?
      ENV["EPISODE_LLM_BACKEND"].to_s.strip.downcase == "agy"
    end

    def model_label
      configured = ENV["EPISODE_AGY_MODEL"].to_s.strip
      configured.empty? ? "agy-default" : configured
    end

    def ask(instructions:, prompt:, schema:, agy_bin: ENV.fetch("AGY_BIN", DEFAULT_BIN),
      timeout: ENV.fetch("EPISODE_AGY_TIMEOUT", DEFAULT_TIMEOUT),
      command_runner: ->(*cmd) { Open3.capture3(*cmd) })
      raise ArgumentError, "agy_binary_unavailable" unless executable_available?(agy_bin)

      Tempfile.create(["episode-agy-schema-", ".json"]) do |schema_file|
        schema_file.chmod(0o600)
        schema_file.write(JSON.generate(schema))
        schema_file.flush

        combined_prompt = [
          "SYSTEM INSTRUCTIONS:",
          instructions.to_s.strip,
          "",
          "INPUT PAYLOAD (JSON):",
          prompt.to_s,
          "",
          "Return ONLY valid JSON matching the provided JSON schema. No markdown fences or commentary."
        ].join("\n")

        command = [
          agy_bin,
          "-p", combined_prompt,
          "--output-format", "json",
          "--json-schema", schema_file.path,
          "--disable-slash-commands",
          "--sandbox",
          "--print-timeout", timeout.to_s
        ]
        model = ENV["EPISODE_AGY_MODEL"].to_s.strip
        command.concat(["--model", model]) unless model.empty?
        effort = ENV.fetch("EPISODE_AGY_EFFORT", DEFAULT_EFFORT).to_s.strip
        command.concat(["--effort", effort]) unless effort.empty?

        stdout, _stderr, status = command_runner.call(*command)
        raise "agy_invocation_failed" unless status&.success?

        body = extract_response_json(stdout)
        Response.new(content: body, provider: "agy_cli", model: model_label)
      end
    end

    private

    def executable_available?(path)
      return true if path == "agy"

      File.file?(path.to_s) && File.executable?(path.to_s)
    end

    def extract_response_json(stdout)
      envelope = JSON.parse(stdout.to_s)
      raise "agy_response_unsuccessful" unless envelope.is_a?(Hash) && envelope["status"] == "SUCCESS"
      return JSON.generate(envelope["structured_output"]) if envelope["structured_output"].is_a?(Hash)

      raw = envelope["response"].to_s.strip
      raise "agy_response_empty" if raw.empty?

      candidates = [raw]
      if (fenced = raw.match(/```(?:json)?\s*(\{.*\})\s*```/m))
        candidates.unshift(fenced[1].strip)
      end
      if (first = raw.index("{")) && (last = raw.rindex("}")) && last > first
        candidates << raw[first..last].strip
      end

      candidates.each do |candidate|
        JSON.parse(candidate)
        return candidate
      rescue JSON::ParserError
        next
      end

      raw
    end
  end
end
