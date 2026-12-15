# frozen_string_literal: true

require "json"
require "yaml"

class NistComplianceService
  CONFIG_PATH = Rails.root.join("config/nist_controls.yml")
  SECRET_COLUMN_PATTERN = /(password|secret|private_key|api_key|access_token|refresh_token|ssn)/i

  def self.evaluate(config_path: CONFIG_PATH)
    new(config_path: config_path).evaluate
  end

  def initialize(config_path: CONFIG_PATH)
    @config_path = Pathname.new(config_path)
  end

  def evaluate
    catalog = YAML.safe_load_file(@config_path, aliases: false)
    results = Array(catalog["controls"]).map { |control| evaluate_control(control) }
    passed = results.count { |r| r["passed"] }
    total = results.size

    {
      "framework" => catalog["framework"],
      "version" => catalog["version"],
      "evaluated_at" => Time.now.utc.iso8601,
      "passed_count" => passed,
      "total_count" => total,
      "all_passed" => total.positive? && passed == total,
      "score_pct" => total.zero? ? 0.0 : ((passed.to_f / total) * 100).round(1),
      "controls" => results
    }
  end

  private

  def evaluate_control(control)
    check = control.fetch("check")
    passed, detail = run_check(check)
    {
      "id" => control["id"],
      "family" => control["family"],
      "csf" => control["csf"],
      "title" => control["title"],
      "description" => control["description"],
      "evidence_ref" => control["evidence_ref"],
      "passed" => passed,
      "status" => passed ? "PASS" : "FAIL",
      "detail" => detail
    }
  end

  def run_check(check)
    case check["type"]
    when "file_exists" then check_file_exists(check)
    when "file_contains" then check_file_contains(check)
    when "no_secret_db_columns" then check_no_secret_db_columns
    when "z3_certificate_proved" then check_z3_certificate
    when "pg_check_constraints" then check_pg_constraints(check)
    when "graphql_bounds" then check_graphql_bounds(check)
    else [false, "Unknown check type: #{check["type"]}"]
    end
  end

  def check_file_exists(check)
    path = Rails.root.join(check["path"])
    path.file? ? [true, "Present: #{check["path"]}"] : [false, "Missing: #{check["path"]}"]
  end

  def check_file_contains(check)
    path = Rails.root.join(check["path"])
    return [false, "Missing: #{check["path"]}"] unless path.file?

    matched = path.read.match?(Regexp.new(check["pattern"]))
    matched ? [true, "Matched /#{check["pattern"]}/ in #{check["path"]}"] : [false, "Pattern not found in #{check["path"]}"]
  end

  def check_no_secret_db_columns
    conn = ActiveRecord::Base.connection
    flagged = conn.tables.flat_map do |t|
      conn.columns(t).select { |c| c.name.match?(SECRET_COLUMN_PATTERN) }.map { |c| "#{t}.#{c.name}" }
    end
    flagged.empty? ? [true, "0 secret-shaped columns across #{conn.tables.size} tables"] : [false, "Flagged: #{flagged.join(", ")}"]
  end

  def check_z3_certificate
    path = Rails.root.join("docs/proofs/proof_certificate.json")
    return [false, "Missing docs/proofs/proof_certificate.json"] unless path.file?

    cert = JSON.parse(path.read)
    ok = cert["status"] == "PROVED" && cert["proved_count"].to_i == cert["total_count"].to_i
    [ok, "Status=#{cert["status"]} (#{cert["proved_count"]}/#{cert["total_count"]})"]
  end

  def check_pg_constraints(check)
    count = ActiveRecord::Base.connection.check_constraints(check["table"]).size
    min = check.fetch("min_count", 1).to_i
    [count >= min, "#{check["table"]} has #{count} CHECK constraints (min #{min})"]
  end

  def check_graphql_bounds(check)
    depth = MediaPipelineSchema.max_depth
    complexity = MediaPipelineSchema.max_complexity
    ok = depth && depth <= check["max_depth"].to_i && complexity && complexity <= check["max_complexity"].to_i
    [ok, "max_depth=#{depth}, max_complexity=#{complexity}"]
  end
end
