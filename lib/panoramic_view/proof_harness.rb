# frozen_string_literal: true

require "digest"
require "json"
require "open3"

module PanoramicView
  class ProofHarness
    PROOFS_DIR = Rails.root.join("docs/proofs")
    CERTIFICATE_PATH = PROOFS_DIR.join("proof_certificate.json")

    EXPECTED_VERDICTS = {
      "01_fk_dag_acyclicity.smt2" => "sat",
      "02_fsm_termination_and_invariants.smt2" => "unsat",
      "03_cli_and_strong_params_mutex.smt2" => "unsat",
      "04_trace_conformance.smt2" => "unsat",
      "05_panoramic_surface_mapping.smt2" => "unsat",
      "panoramic_intent_realization.smt2" => ["sat", *Array.new(7, "unsat")]
    }.freeze

    def initialize(proofs_dir: PROOFS_DIR, certificate_path: CERTIFICATE_PATH)
      @proofs_dir = Pathname.new(proofs_dir)
      @certificate_path = Pathname.new(certificate_path)
    end

    def z3_available?
      _, _, status = Open3.capture3("z3", "-version")
      status.success?
    rescue Errno::ENOENT
      false
    end

    def run_all
      unless z3_available?
        return write_certificate(status: "SKIPPED", reason: "Z3_NOT_INSTALLED", theorems: [])
      end

      theorems = Dir.glob(@proofs_dir.join("*.smt2").to_s).sort.map { |path| verify_file(path) }
      all_passed = theorems.any? && theorems.all? { |t| t["passed"] }
      write_certificate(status: all_passed ? "PROVED" : "FAILED", reason: nil, theorems: theorems)
    end

    def verify_file(path)
      file = File.basename(path)
      expected = EXPECTED_VERDICTS.fetch(file, "unsat")
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      stdout, stderr, status = Open3.capture3("z3", "-smt2", path.to_s)
      elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round(2)

      verdicts = stdout.lines.map(&:strip).select { |l| %w[sat unsat unknown].include?(l) }
      passed = if expected.is_a?(Array)
        status.success? && verdicts == expected
      else
        status.success? && verdicts.any? && verdicts.all? { |verdict| verdict == expected }
      end

      {
        "file" => file,
        "path" => "docs/proofs/#{file}",
        "expected" => expected,
        "verdicts" => verdicts,
        "passed" => passed,
        "source_sha256" => Digest::SHA256.file(path).hexdigest,
        "model_input_sha256" => model_input_sha256(file),
        "elapsed_ms" => elapsed_ms,
        "output_preview" => stdout.lines.first(25).join.strip,
        "stderr" => stderr.strip
      }
    end

    def model_input_sha256(file)
      return nil unless file == "05_panoramic_surface_mapping.smt2"

      census = PanoramicFlowPillar.census
      Digest::SHA256.hexdigest(JSON.generate(
        flow_catalog: PanoramicFlowPillar::FLOW_CATALOG,
        coverage: census[:coverage]
      ))
    end

    private

    def write_certificate(status:, reason:, theorems:)
      payload = {
        "generated_at" => Time.now.utc.iso8601,
        "status" => status,
        "reason" => reason,
        "z3_version" => z3_version_string,
        "git_head_sha" => git_head_sha,
        "schema_sha256" => Digest::SHA256.file(Rails.root.join("db/schema.rb")).hexdigest,
        "generator_sha256" => Digest::SHA256.file(Rails.root.join("lib/panoramic_view/smt_generator.rb")).hexdigest,
        "proof_sources_sha256" => theorems.to_h { |theorem| [theorem["file"], theorem["source_sha256"]] },
        "proved_count" => theorems.count { |t| t["passed"] },
        "total_count" => theorems.size,
        "total_elapsed_ms" => theorems.sum { |t| t["elapsed_ms"] }.round(2),
        "theorems" => theorems
      }
      File.write(@certificate_path, "#{JSON.pretty_generate(payload)}\n")
      payload
    end

    def z3_version_string
      out, _, status = Open3.capture3("z3", "-version")
      status.success? ? out.strip : "missing"
    rescue Errno::ENOENT
      "missing"
    end

    def git_head_sha
      out, _, status = Open3.capture3("git", "-C", Rails.root.to_s, "rev-parse", "--short", "HEAD")
      status.success? ? out.strip : "unknown"
    end
  end
end
