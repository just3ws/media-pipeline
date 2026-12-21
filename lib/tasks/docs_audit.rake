# frozen_string_literal: true

require "digest"
require "json"
require "open3"

module DocsAuditHelper
  module_function

  ROOT = Rails.root
  AUDIT_DIR = ROOT.join("docs/audit")
  SRC_DIR = ROOT.join("docs/diagrams/src")
  SVG_DIR = ROOT.join("docs/diagrams/rendered")
  OPENAPI_SOURCE = ROOT.join("docs/openapi.yaml")
  OPENAPI_PUBLIC = ROOT.join("public/openapi.yaml")
  MAN_DIR = ROOT.join("docs/man")
  PROOFS_DIR = ROOT.join("docs/proofs")
  LEDGER_PATH = PROOFS_DIR.join("conformance_ledger.json")

  def schema_sha256
    Digest::SHA256.file(ROOT.join("db/schema.rb")).hexdigest
  end

  def bin_manifest_sha256
    entries = Dir.glob(ROOT.join("bin/mp*").to_s).sort.map { |p| File.basename(p) }
    Digest::SHA256.hexdigest(entries.join("\n"))
  end

  def git_head_sha
    out, _, status = Open3.capture3("git", "-C", ROOT.to_s, "rev-parse", "--short", "HEAD")
    status.success? ? out.strip : "unknown"
  end

  def expected_svg_name(src_path)
    rel = Pathname.new(src_path).relative_path_from(SRC_DIR).to_s
    base = File.basename(src_path, File.extname(src_path))
    if rel.start_with?("cascades/")
      "cascade-#{base.sub(/-callbacks\z/, "")}.svg"
    elsif rel.start_with?("journeys/")
      "journey-#{base.tr("_", "-")}.svg"
    elsif rel.start_with?("panoramic-intent-realization/")
      "panoramic-intent-realization/#{base}.svg"
    else
      "#{base}.svg"
    end
  end

  def write_conformance_ledger!(certificate)
    documented_states = %w[staged hydrating pending enriching enriched publishing processing uploaded processed failed blocked duplicate canceled]
    live_states = MediaAsset.aasm.states.map { |s| s.name.to_s }
    state_delta = (documented_states - live_states) | (live_states - documented_states)
    surface_census = PanoramicFlowPillar.census
    unmapped_surface_count = surface_census.dig(:coverage, :unmapped).values.sum(&:size)
    flow_evidence = surface_census.dig(:evidence_matrix, :flows).to_a
    unclosed_interaction_count = flow_evidence.sum { |flow| flow[:unclosed_interactions].to_i }
    live_unclosed_interaction_count = flow_evidence.sum { |flow| flow[:live_unclosed_interactions].to_i }
    terminal_unclosed_interaction_count = flow_evidence.sum { |flow| flow[:terminal_unclosed_interactions].to_i }
    unmapped_boundary_event_count = surface_census.dig(:evidence_matrix, :unmapped_boundary_events).to_i
    evidence_unavailable_delta = surface_census.dig(:evidence_matrix, :state) == "available" ? 0 : 1
    conformance_delta = state_delta.size + unmapped_surface_count + unmapped_boundary_event_count + live_unclosed_interaction_count + evidence_unavailable_delta

    ledger = {
      "generated_at" => Time.now.utc.iso8601,
      "git_head_sha" => git_head_sha,
      "schema_sha256" => schema_sha256,
      "bin_manifest_sha256" => bin_manifest_sha256,
      "delta_count" => conformance_delta,
      "state_machine_conformance" => {
        "model" => "MediaAsset",
        "documented_states" => documented_states,
        "live_states" => live_states,
        "symmetric_difference" => state_delta
      },
      "proof_status" => certificate["status"],
      "surface_coverage" => {
        "complete" => surface_census.dig(:coverage, :complete),
        "flow_count" => surface_census[:discrete_flow_count],
        "discovered_jobs" => surface_census.dig(:coverage, :discovered_jobs),
        "discovered_mutating_routes" => surface_census.dig(:coverage, :discovered_mutating_routes),
        "discovered_graphql_mutations" => surface_census.dig(:coverage, :discovered_graphql_mutations),
        "discovered_mcp_write_tools" => surface_census.dig(:coverage, :discovered_mcp_write_tools),
        "unmapped" => surface_census.dig(:coverage, :unmapped),
        "unmapped_boundary_events" => surface_census.dig(:evidence_matrix, :unmapped_boundary_events),
        "unclosed_interactions" => unclosed_interaction_count,
        "live_unclosed_interactions" => live_unclosed_interaction_count,
        "terminal_unclosed_interactions" => terminal_unclosed_interaction_count,
        "evidence_state" => surface_census.dig(:evidence_matrix, :state)
      },
      "z3_proved_count" => certificate["proved_count"],
      "z3_total_count" => certificate["total_count"],
      "z3_all_passed" => certificate["status"] == "PROVED",
      "artifacts" => {
        "audit_chapters" => Dir.glob(AUDIT_DIR.join("*.md").to_s).size,
        "rendered_svgs" => Dir.glob(SVG_DIR.join("*.svg").to_s).size,
        "man_pages" => Dir.glob(MAN_DIR.join("*.1").to_s).size
      }
    }
    File.write(LEDGER_PATH, "#{JSON.pretty_generate(ledger)}\n")
    ledger
  end
end

namespace :docs do
  desc "Evaluate declarative NIST SP 800-53 / CSF 2.0 controls from config/nist_controls.yml"
  task nist: :environment do
    report = NistComplianceService.evaluate
    puts "==> #{report["framework"]} (#{report["passed_count"]}/#{report["total_count"]}, #{report["score_pct"]}%)"
    report["controls"].each do |c|
      puts "  [#{c["status"]}] #{c["id"]} (#{c["csf"]}) #{c["title"]} - #{c["detail"]}"
    end
    exit 1 unless report["all_passed"]
  end

  desc "Regenerate SMT-LIB2 proofs, execute Z3 harness + RSpec formal proofs, and write proof_certificate.json"
  task prove: :environment do
    puts "==> Generating SMT-LIB2 proofs from live schema and state machines..."
    PanoramicView::SmtGenerator.new.generate_all

    puts "==> Running Z3 proof harness across docs/proofs/*.smt2..."
    cert = PanoramicView::ProofHarness.new.run_all
    DocsAuditHelper.write_conformance_ledger!(cert)
    unless cert["status"] == "PROVED"
      warn "[FAIL] Z3 proof harness status: #{cert["status"]} (#{cert["reason"]})"
      exit 1
    end

    puts "==> Running RSpec formal proof suite..."
    system("bundle", "exec", "rspec", "spec/panoramic_view/formal_proofs_spec.rb", exception: true)
    puts "[OK] docs:prove passed (#{cert["proved_count"]}/#{cert["total_count"]} PROVED in #{cert["total_elapsed_ms"]}ms)."
  end

  desc "Rebuild diagrams, YARD docs, Z3 proof certificate, and Pandoc HTML audit bundle"
  task build: :environment do
    puts "==> Compiling D2, Graphviz DOT, and Mermaid diagrams..."
    Dir.glob(DocsAuditHelper::SRC_DIR.join("**/*.{d2,dot,mmd}").to_s).sort.each do |src|
      out = DocsAuditHelper::SVG_DIR.join(DocsAuditHelper.expected_svg_name(src)).to_s
      FileUtils.mkdir_p(File.dirname(out))
      ext = File.extname(src)
      if ext == ".d2"
        system("d2", src, out, exception: true)
      elsif ext == ".dot"
        system("dot", "-Tsvg", src, "-o", out, exception: true)
      elsif ext == ".mmd"
        cfg = "/tmp/puppeteer-config.json"
        if File.file?(cfg)
          system("mmdc", "-p", cfg, "-i", src, "-o", out, exception: true)
        else
          system("mmdc", "-i", src, "-o", out, exception: true)
        end
      end
    end

    FileUtils.cp(DocsAuditHelper::OPENAPI_SOURCE, DocsAuditHelper::OPENAPI_PUBLIC)

    puts "==> Linting docs/man/*.1 with mandoc -Tlint..."
    Dir.glob(DocsAuditHelper::MAN_DIR.join("*.1").to_s).sort.each do |man_file|
      out, err, status = Open3.capture3("/usr/bin/mandoc", "-Tlint", man_file)
      problems = (out + err).lines.reject { |l| l.include?("outdated mandoc.db") }
      raise "mandoc lint failed for #{man_file}: #{problems.join}" unless status.success? && problems.empty?
    end

    puts "==> Running Z3 proof harness and writing conformance ledger..."
    PanoramicView::SmtGenerator.new.generate_all
    cert = PanoramicView::ProofHarness.new.run_all
    ledger = DocsAuditHelper.write_conformance_ledger!(cert)
    raise "Z3 proof gate failed!" unless cert["status"] == "PROVED" && ledger["delta_count"].zero?

    puts "==> Generating YARD docs into public/docs/yard..."
    system("yard", "doc", "--output-dir", "public/docs/yard", "--protected", "--private", "--embed-mixins",
      "app/", "lib/", "engines/ztranscribe/app/", exception: true)

    puts "==> Exporting canonical GraphQL SDL to docs/schema.graphql..."
    Rails.root.join("docs/schema.graphql").write(MediaPipelineSchema.to_definition)

    puts "==> Compiling standalone Pandoc HTML bundle..."
    chapters = Dir.glob(DocsAuditHelper::AUDIT_DIR.join("*.md").to_s).sort
    pandoc_args = [
      "pandoc", "--standalone", "--embed-resources", "--toc", "--toc-depth=2",
      "--metadata", "title=Media Pipeline System Architecture, Toolchain, and Contract Audit",
      "--resource-path=docs/audit:docs/diagrams/rendered:.",
      "-o", "public/docs/system-audit.html"
    ]
    pandoc_args.push("--css=/tmp/system-audit.css") if File.file?("/tmp/system-audit.css")
    system(*pandoc_args, *chapters, exception: true)
    puts "[OK] docs:build completed cleanly."
  end

  desc "Verify diagrams, mandoc, Z3 proof gates, conformance ledger, and schema/CLI drift"
  task verify: :environment do
    failures = []

    failures << "public/openapi.yaml drifted from docs/openapi.yaml" unless
      DocsAuditHelper::OPENAPI_PUBLIC.file? && DocsAuditHelper::OPENAPI_PUBLIC.read == DocsAuditHelper::OPENAPI_SOURCE.read

    Dir.glob(DocsAuditHelper::SRC_DIR.join("**/*.{d2,dot,mmd}").to_s).sort.each do |src|
      svg = DocsAuditHelper::SVG_DIR.join(DocsAuditHelper.expected_svg_name(src))
      failures << "Missing or empty SVG for #{src}: #{svg}" unless svg.file? && svg.size.positive?
    end

    Dir.glob(DocsAuditHelper::MAN_DIR.join("*.1").to_s).sort.each do |man_file|
      out, err, status = Open3.capture3("/usr/bin/mandoc", "-Tlint", man_file)
      problems = (out + err).lines.reject { |l| l.include?("outdated mandoc.db") }
      failures << "mandoc -Tlint issues in #{man_file}: #{problems.join.strip}" unless status.success? && problems.empty?
    end

    cert = PanoramicView::ProofHarness.new.run_all
    failures << "Z3 proof harness failed (#{cert["status"]}: #{cert["reason"]})" unless cert["status"] == "PROVED"

    PanoramicView::SmtGenerator.new.render_all.each do |filename, expected_content|
      proof_path = DocsAuditHelper::PROOFS_DIR.join(filename)
      failures << "#{proof_path} is stale from the live contract" unless proof_path.file? && proof_path.read == expected_content
    end

    if DocsAuditHelper::LEDGER_PATH.file?
      ledger = JSON.parse(DocsAuditHelper::LEDGER_PATH.read)
      failures << "Conformance ledger delta_count != 0 (#{ledger["delta_count"]})" unless ledger["delta_count"].to_i.zero?
      failures << "db/schema.rb drifted from conformance_ledger.json" unless ledger["schema_sha256"] == DocsAuditHelper.schema_sha256
      failures << "bin/mp* CLI manifest drifted from conformance_ledger.json" unless ledger["bin_manifest_sha256"] == DocsAuditHelper.bin_manifest_sha256
      current_surface = PanoramicFlowPillar.census
      ledger_surface = ledger["surface_coverage"].to_h
      failures << "conformance_ledger.json surface coverage drifted from live entrypoints" unless
        ledger_surface["unmapped"] == current_surface.dig(:coverage, :unmapped).transform_keys(&:to_s)
      failures << "conformance_ledger.json surface evidence availability drifted" unless
        ledger_surface["evidence_state"] == current_surface.dig(:evidence_matrix, :state)
      current_flow_evidence = current_surface.dig(:evidence_matrix, :flows).to_a
      current_unclosed = current_flow_evidence.sum { |flow| flow[:unclosed_interactions].to_i }
      current_live_unclosed = current_flow_evidence.sum { |flow| flow[:live_unclosed_interactions].to_i }
      current_terminal_unclosed = current_flow_evidence.sum { |flow| flow[:terminal_unclosed_interactions].to_i }
      failures << "conformance_ledger.json unclosed interaction count drifted" unless
        ledger_surface["unclosed_interactions"].to_i == current_unclosed
      failures << "conformance_ledger.json live unclosed interaction count drifted" unless
        ledger_surface["live_unclosed_interactions"].to_i == current_live_unclosed
      failures << "conformance_ledger.json terminal unclosed interaction count drifted" unless
        ledger_surface["terminal_unclosed_interactions"].to_i == current_terminal_unclosed
      current_unmapped_boundaries = current_surface.dig(:evidence_matrix, :unmapped_boundary_events).to_i
      failures << "conformance_ledger.json unmapped boundary count drifted" unless
        ledger_surface["unmapped_boundary_events"].to_i == current_unmapped_boundaries
      failures << "live Panoramic surface census is incomplete" unless current_surface.dig(:coverage, :complete)
      failures << "live Panoramic evidence query is unavailable" unless current_surface.dig(:evidence_matrix, :state) == "available"
      failures << "live or unlinked Panoramic interactions remain unclosed" if current_live_unclosed.positive?
      failures << "live Panoramic boundary events have no flow mapping" if current_unmapped_boundaries.positive?
    else
      failures << "Missing #{DocsAuditHelper::LEDGER_PATH}"
    end

    unless ENV["CI"].present?
      failures << "Missing public/docs/system-audit.html" unless Rails.root.join("public/docs/system-audit.html").file?
      failures << "Missing public/docs/yard/index.html" unless Rails.root.join("public/docs/yard/index.html").file?
    end
    gql_path = Rails.root.join("docs/schema.graphql")
    if gql_path.file?
      failures << "docs/schema.graphql drifted from MediaPipelineSchema.to_definition" unless gql_path.read == MediaPipelineSchema.to_definition
    else
      failures << "Missing docs/schema.graphql"
    end

    nist_report = NistComplianceService.evaluate
    unless nist_report["all_passed"]
      failing = nist_report["controls"].reject { |c| c["passed"] }.map { |c| "#{c["id"]}: #{c["detail"]}" }
      failures << "NIST compliance failed: #{failing.join("; ")}"
    end

    if failures.any?
      failures.each { |f| warn "[FAIL] #{f}" }
      exit 1
    end

    puts "[OK] docs:verify passed (#{cert["proved_count"]}/#{cert["total_count"]} Z3 PROVED in #{cert["total_elapsed_ms"]}ms, delta=0, schema/CLI in sync)."
  end
end
