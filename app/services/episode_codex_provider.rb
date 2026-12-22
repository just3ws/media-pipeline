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
  MAX_NETWORK_RETRIES = 1
  Response = Data.define(:content, :provider, :model)

  class << self
    def enabled?
      PipelineConfigService.episode_llm_backend == "codex"
    end

    def model_label
      PipelineConfigService.episode_codex_model.presence || "codex-default"
    end

    def ask(instructions:, prompt:, schema:, images: [], codex_bin: PipelineConfigService.episode_codex_bin,
      timeout: PipelineConfigService.episode_codex_timeout, command_runner: nil)
      raise ArgumentError, "codex_binary_unavailable" unless executable_available?(codex_bin)

      image_paths = normalize_images(images)

      Dir.mktmpdir("episode-codex-") do |working_dir|
        schema_path = File.join(working_dir, "schema.json")
        output_path = File.join(working_dir, "response.json")
        File.write(schema_path, JSON.generate(strict_schema(schema)), mode: "w", perm: 0o600)
        command = [codex_bin, "--ask-for-approval", "never", "--disable", "shell_tool", "--disable", "unified_exec",
          "--disable", "apps", "--disable", "browser_use", "--disable", "computer_use",
          "exec", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only",
          "--output-schema", schema_path, "--output-last-message", output_path, "--color", "never"]
        image_paths.each { |path| command.concat(["--image", path]) }
        model = PipelineConfigService.episode_codex_model.to_s.strip
        command.concat(["--model", model]) unless model.empty?
        command.concat(["-"])
        request = ["SYSTEM INSTRUCTIONS:", instructions.to_s.strip, "", "INPUT PAYLOAD (JSON):", prompt.to_s,
          "", "Return only JSON matching the supplied output schema."].join("\n")

        attempts = 0
        loop do
          _stdout, stderr, status = Timeout.timeout(timeout.to_i) do
            if command_runner
              command_runner.call(command, request, working_dir)
            else
              Open3.capture3(*command, stdin_data: request, chdir: working_dir, binmode: true)
            end
          end
          break if status&.success?

          failure_code = classify_failure(stderr, status)
          raise failure_code unless failure_code.start_with?("codex_network_") && attempts < MAX_NETWORK_RETRIES

          attempts += 1
          sleep 1
        end

        body = File.read(output_path)
        parsed = JSON.parse(body)
        restore_optional_properties!(parsed, schema)
        Response.new(content: JSON.generate(parsed), provider: "codex_cli", model: model_label)
      end
    rescue JSON::ParserError
      raise "codex_response_invalid_json"
    end

    private

    def strict_schema(schema)
      normalized = schema.deep_dup
      normalize_schema_node!(normalized)
      normalized
    end

    def normalize_schema_node!(node)
      return node unless node.is_a?(Hash)

      %w[$schema $id minLength maxLength minItems maxItems uniqueItems].each { |key| node.delete(key) }
      node["enum"] = [node.delete("const")] if node.key?("const")

      if node["properties"].is_a?(Hash)
        original_required = Array(node["required"])
        node["properties"].each do |name, property|
          normalize_schema_node!(property)
          node["properties"][name] = { "anyOf" => [property, { "type" => "null" }] } unless original_required.include?(name)
        end
        node["required"] = node["properties"].keys
        node["additionalProperties"] = false
      end

      normalize_schema_node!(node["items"]) if node["items"].is_a?(Hash)
      Array(node["anyOf"]).each { |variant| normalize_schema_node!(variant) }
      node
    end

    def restore_optional_properties!(value, schema)
      return unless schema.is_a?(Hash)

      if value.is_a?(Hash) && schema["properties"].is_a?(Hash)
        original_required = Array(schema["required"])
        value.keys.each do |name|
          property = schema.dig("properties", name)
          if !original_required.include?(name) && value[name].nil?
            value.delete(name)
          else
            restore_optional_properties!(value[name], property)
          end
        end
      elsif value.is_a?(Array) && schema["items"].is_a?(Hash)
        value.each { |item| restore_optional_properties!(item, schema.fetch("items")) }
      end
    end

    def classify_failure(stderr, status)
      message = stderr.to_s.downcase
      return "codex_authentication_failed" if message.match?(/unauthori[sz]ed|authentication|login required|not logged in/)
      return "codex_quota_limited" if message.match?(/rate limit|quota|too many requests|billing/)
      return "codex_timed_out" if message.match?(/timed out|timeout/)
      return "codex_network_dns_failed" if message.match?(/dns|resolve/)
      return "codex_network_tls_failed" if message.match?(/tls|ssl|certificate/)
      return "codex_network_timed_out" if message.match?(/timed out|timeout/)
      return "codex_network_reset" if message.match?(/reset|broken pipe|unexpected eof/)
      return "codex_network_unreachable" if message.match?(/unreachable|connection refused/)
      return "codex_network_failed" if message.match?(/connection|network|socket/)
      return "codex_schema_rejected" if message.match?(/schema|structured output/)
      return "codex_model_unavailable" if message.match?(/unknown model|model.{0,40}not found/)

      status&.exitstatus ? "codex_exit_status_#{status.exitstatus}" : "codex_process_terminated"
    end

    def executable_available?(path)
      path.to_s.include?(File::SEPARATOR) ? File.file?(path.to_s) && File.executable?(path.to_s) : !!system("which", path.to_s, out: File::NULL, err: File::NULL)
    end

    def normalize_images(images)
      values = Array(images)
      raise ArgumentError, "too_many_images" if values.length > 8

      values.map do |image|
        path = File.realpath(image.to_s)
        raise ArgumentError, "invalid_image" unless File.file?(path) && File.size(path).positive?

        path
      rescue Errno::ENOENT
        raise ArgumentError, "invalid_image"
      end
    end
  end
end
