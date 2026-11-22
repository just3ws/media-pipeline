# frozen_string_literal: true

require_relative "pipeline_config_service"
require "json"
require "open3"
require "rbconfig"

class EpisodeArtifactScreenService
  MAX_INPUT_BYTES = 5_000_000
  FINDING_CODE = /\A[a-z0-9][a-z0-9-]{0,79}\z/
  CATEGORIES = %w[claim-boundary credential identity-context operational-exposure personal-data private-context publication-boundary workplace-context].freeze
  RISKS = %w[critical high medium low].freeze

  Result = Data.define(:status, :findings, :error_code) do
    def needs_review? = status != "no_patterns_detected"
    def privacy_clearance? = false
  end

  class << self
    def screen(input, scanner_path: PipelineConfigService.public_surface_scanner_path)
      return result("rejected", error_code: "invalid_input") unless input.is_a?(String)
      return result("rejected", error_code: "input_too_large") if input.bytesize > MAX_INPUT_BYTES
      return result("unavailable", error_code: "scanner_unavailable") unless valid_scanner?(scanner_path)

      stdout, _stderr, process = Open3.capture3(
        RbConfig.ruby, File.realpath(scanner_path), "--artifact-stdin", stdin_data: input,
        binmode: true
      )
      stdout = stdout.dup.force_encoding(Encoding::UTF_8)
      return result("unavailable", error_code: "scanner_failed") unless stdout.valid_encoding?

      normalize_response(stdout, process.exitstatus)
    rescue JSON::ParserError, SystemCallError
      result("unavailable", error_code: "scanner_failed")
    end

    private

    def valid_scanner?(path)
      path.is_a?(String) && File.basename(path) == "audit_public_surface.rb" && File.file?(path)
    end

    def normalize_response(stdout, exitstatus)
      response = JSON.parse(stdout)
      findings = Array(response["findings"]).filter_map do |finding|
        next unless finding.is_a?(Hash)

        detector = finding["detector"].to_s
        category = finding["category"].to_s
        risk = finding["risk"].to_s
        next unless detector.match?(FINDING_CODE) && CATEGORIES.include?(category) && RISKS.include?(risk)

        { "detector" => detector, "category" => category, "risk" => risk }
      end

      case response["status"]
      when "no_patterns_detected"
        return result("unavailable", error_code: "scanner_failed") unless exitstatus.zero? && findings.empty?

        result("no_patterns_detected", findings: findings)
      when "review_required"
        return result("unavailable", error_code: "scanner_failed") unless exitstatus == 2 && findings.any?

        result("review_required", findings: findings)
      else
        result("unavailable", error_code: "scanner_failed")
      end
    end

    def result(status, findings: [], error_code: nil)
      Result.new(status: status, findings: findings.freeze, error_code: error_code)
    end
  end
end
