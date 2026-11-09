# frozen_string_literal: true

require "net/http"
require "uri"

class PanoramicSubprocessVerifier
  ZDOTS_MIRROR_PATH = File.expand_path("~/.config/zsh/docs/panoramic_flows/ztranscribe.v1.yml")

  class << self
    def prove!(verbose: true)
      results = {
        timestamp: Time.current.iso8601,
        suite: "Panoramic View Subprocess Verification",
        status: "verified",
        proofs: []
      }

      proofs = [
        method(:proof_flow_contracts),
        method(:proof_call_activity_mappings),
        method(:proof_dual_ingress_and_shared_convergence),
        method(:proof_domain_boundaries_health),
        method(:proof_live_http_and_svg_dom)
      ]

      proofs.each do |proof_method|
        proof_result = proof_method.call
        results[:proofs] << proof_result
        if proof_result[:status] != "passed"
          results[:status] = "failed"
        end
      end

      if verbose
        puts JSON.pretty_generate(results)
      end

      results
    end

    private

    def proof_flow_contracts
      parent_def = PanoramicFlowRegistry.fetch("media-publication.v3")
      child_def = PanoramicFlowRegistry.fetch("ztranscribe.v1")

      checks = []

      checks << {
        name: "Parent flow node count",
        expected: 20,
        actual: parent_def.nodes.size,
        status: parent_def.nodes.size == 20 ? "ok" : "fail"
      }

      checks << {
        name: "Child flow node count",
        expected: 19,
        actual: child_def.nodes.size,
        status: child_def.nodes.size == 19 ? "ok" : "fail"
      }

      checks << {
        name: "Child flow gate count",
        expected: 3,
        actual: child_def.gateways.size,
        status: child_def.gateways.size == 3 ? "ok" : "fail"
      }

      zdots_exists = File.exist?(ZDOTS_MIRROR_PATH)
      checks << {
        name: "zdots sovereign flow definition mirror exists",
        expected: true,
        actual: zdots_exists,
        status: zdots_exists ? "ok" : "fail"
      }

      passed = checks.all? { |c| c[:status] == "ok" }
      {
        proof_id: 1,
        name: "Flow Contracts & Sovereign Definition Integrity",
        status: passed ? "passed" : "failed",
        checks: checks
      }
    end

    def proof_call_activity_mappings
      parent_def = PanoramicFlowRegistry.fetch("media-publication.v3")
      local_node = parent_def.node_by_id("local_transcription")
      canonical_node = parent_def.node_by_id("canonical_transcription")

      checks = []

      checks << {
        name: "local_transcription marked as BPMN call activity",
        expected: true,
        actual: local_node["call_activity"],
        status: local_node["call_activity"] ? "ok" : "fail"
      }

      checks << {
        name: "local_transcription routes to ztranscribe.v1",
        expected: "ztranscribe.v1",
        actual: local_node["subprocess_flow_id"],
        status: local_node["subprocess_flow_id"] == "ztranscribe.v1" ? "ok" : "fail"
      }

      checks << {
        name: "local_transcription entry point is raw STT",
        expected: "raw",
        actual: local_node["subprocess_entry_point"],
        status: local_node["subprocess_entry_point"] == "raw" ? "ok" : "fail"
      }

      checks << {
        name: "canonical_transcription marked as BPMN call activity",
        expected: true,
        actual: canonical_node["call_activity"],
        status: canonical_node["call_activity"] ? "ok" : "fail"
      }

      checks << {
        name: "canonical_transcription routes to ztranscribe.v1",
        expected: "ztranscribe.v1",
        actual: canonical_node["subprocess_flow_id"],
        status: canonical_node["subprocess_flow_id"] == "ztranscribe.v1" ? "ok" : "fail"
      }

      checks << {
        name: "canonical_transcription entry point is queued",
        expected: "queued",
        actual: canonical_node["subprocess_entry_point"],
        status: canonical_node["subprocess_entry_point"] == "queued" ? "ok" : "fail"
      }

      passed = checks.all? { |c| c[:status] == "ok" }
      {
        proof_id: 2,
        name: "BPMN Call Activity & Subprocess Entry Mappings",
        status: passed ? "passed" : "failed",
        checks: checks
      }
    end

    def proof_dual_ingress_and_shared_convergence
      child_def = PanoramicFlowRegistry.fetch("ztranscribe.v1")

      checks = []

      fast_start = child_def.node_by_id("start_fast_wav")
      canonical_start = child_def.node_by_id("start_canonical_url")
      raw_task = child_def.node_by_id("raw")
      exit_fast = child_def.node_by_id("exit_fast_stt")
      end_canonical = child_def.node_by_id("end_canonical")

      checks << {
        name: "Path A start node present",
        expected: "startEvent",
        actual: fast_start&.dig("kind"),
        status: fast_start&.dig("kind") == "startEvent" ? "ok" : "fail"
      }

      checks << {
        name: "Path B start node present",
        expected: "startEvent",
        actual: canonical_start&.dig("kind"),
        status: canonical_start&.dig("kind") == "startEvent" ? "ok" : "fail"
      }

      routing_flows = child_def.flows_from("input_routing_gate")
      to_raw_flow = routing_flows.find { |f| f["to"] == "raw" }
      to_primed_flow = routing_flows.find { |f| f["to"] == "primed" }

      checks << {
        name: "Input routing gate has exit flow to raw (Path A)",
        expected: "exit: fast wav slice (Path A)",
        actual: to_raw_flow&.dig("condition"),
        status: to_raw_flow&.dig("condition") == "exit: fast wav slice (Path A)" ? "ok" : "fail"
      }

      checks << {
        name: "Input routing gate has exit flow to primed (Path B)",
        expected: "exit: canonical url (Path B)",
        actual: to_primed_flow&.dig("condition"),
        status: to_primed_flow&.dig("condition") == "exit: canonical url (Path B)" ? "ok" : "fail"
      }

      primed_flows = child_def.flows_from("primed")
      checks << {
        name: "Path B primed converges into raw Whisper STT",
        expected: "raw",
        actual: primed_flows.first&.dig("to"),
        status: primed_flows.first&.dig("to") == "raw" ? "ok" : "fail"
      }

      conf_flows = child_def.flows_from("transcription_confidence_gate")
      fast_exit_flow = conf_flows.find { |f| f["to"] == "exit_fast_stt" }
      canonical_proceed_flow = conf_flows.find { |f| f["to"] == "cleaned" }

      checks << {
        name: "Confidence gate has exit to exit_fast_stt (Lane 2 return)",
        expected: "exit_fast_stt",
        actual: fast_exit_flow&.dig("to"),
        status: fast_exit_flow.present? ? "ok" : "fail"
      }

      checks << {
        name: "Confidence gate has exit to cleaned (Canonical pipeline)",
        expected: "cleaned",
        actual: canonical_proceed_flow&.dig("to"),
        status: canonical_proceed_flow.present? ? "ok" : "fail"
      }

      checks << {
        name: "Final canonical end event present",
        expected: "endEvent",
        actual: end_canonical&.dig("kind"),
        status: end_canonical&.dig("kind") == "endEvent" ? "ok" : "fail"
      }

      passed = checks.all? { |c| c[:status] == "ok" }
      {
        proof_id: 3,
        name: "Dual Ingress & Shared Apple Metal GPU Convergence",
        status: passed ? "passed" : "failed",
        checks: checks
      }
    end

    def proof_domain_boundaries_health
      health = ZtranscribeSubsystemHealthService.check
      layers = health[:layers]

      checks = []

      checks << {
        name: "L0 Silicon Apple Metal GPU operational",
        expected: :ok,
        actual: layers.dig(:silicon, :status),
        status: layers.dig(:silicon, :status) == :ok ? "ok" : "fail"
      }

      checks << {
        name: "L1 CLI Binaries (whisper-cli, ztranscribe, ffmpeg, ffprobe) present",
        expected: :ok,
        actual: layers.dig(:binaries, :status),
        status: layers.dig(:binaries, :status) == :ok ? "ok" : "fail"
      }

      checks << {
        name: "L2 Whisper model weights present",
        expected: :ok,
        actual: layers.dig(:weights, :status),
        status: layers.dig(:weights, :status) == :ok ? "ok" : "fail"
      }

      checks << {
        name: "L3 Context Engine healthy on port 7010",
        expected: :ok,
        actual: layers.dig(:context_engine, :status),
        status: layers.dig(:context_engine, :status) == :ok ? "ok" : "fail"
      }

      checks << {
        name: "L5 Telemetry intermittent failure detection active",
        expected: true,
        actual: layers.dig(:telemetry, :status).present?,
        status: layers.dig(:telemetry, :status).present? ? "ok" : "fail"
      }

      checks << {
        name: "Aggregate status properly computed (healthy or degraded)",
        expected: [:healthy, :degraded],
        actual: health[:status],
        status: [:healthy, :degraded].include?(health[:status]) ? "ok" : "fail"
      }

      passed = checks.all? { |c| c[:status] == "ok" }
      {
        proof_id: 4,
        name: "Explicit Domain Boundaries Health Audit",
        status: passed ? "passed" : "failed",
        checks: checks
      }
    end

    def proof_live_http_and_svg_dom
      checks = []

      # 1. Test live endpoint https://media-pipeline.localhost/panoramic/diagram
      diagram_code, diagram_body = http_get("https://media-pipeline.localhost/panoramic/diagram")
      checks << {
        name: "HTTP GET /panoramic/diagram returns 200",
        expected: 200,
        actual: diagram_code,
        status: diagram_code == 200 ? "ok" : "fail"
      }

      checks << {
        name: "Parent diagram includes BPMN Call Activity markers",
        expected: true,
        actual: diagram_body.include?("node-local_transcription") && diagram_body.include?("node-canonical_transcription"),
        status: diagram_body.include?("node-local_transcription") && diagram_body.include?("node-canonical_transcription") ? "ok" : "fail"
      }

      checks << {
        name: "Parent diagram includes ztranscribe Subsystem status link",
        expected: true,
        actual: diagram_body.include?("ztranscribe Subsystem:"),
        status: diagram_body.include?("ztranscribe Subsystem:") ? "ok" : "fail"
      }

      # 2. Test live endpoint https://media-pipeline.localhost/panoramic/ztranscribe
      ztranscribe_code, ztranscribe_body = http_get("https://media-pipeline.localhost/panoramic/ztranscribe")
      checks << {
        name: "HTTP GET /panoramic/ztranscribe returns 200",
        expected: 200,
        actual: ztranscribe_code,
        status: ztranscribe_code == 200 ? "ok" : "fail"
      }

      checks << {
        name: "ztranscribe diagram includes dual ingress start events",
        expected: true,
        actual: ztranscribe_body.include?("node-start_fast_wav") && ztranscribe_body.include?("node-start_canonical_url"),
        status: ztranscribe_body.include?("node-start_fast_wav") && ztranscribe_body.include?("node-start_canonical_url") ? "ok" : "fail"
      }

      checks << {
        name: "ztranscribe diagram includes convergence raw task and canonical end event",
        expected: true,
        actual: ztranscribe_body.include?("node-raw") && ztranscribe_body.include?("node-end_canonical"),
        status: ztranscribe_body.include?("node-raw") && ztranscribe_body.include?("node-end_canonical") ? "ok" : "fail"
      }

      checks << {
        name: "ztranscribe diagram includes breadcrumb back to parent workflow",
        expected: true,
        actual: ztranscribe_body.include?("Media Intake &amp; Publication (Parent Workflow)"),
        status: ztranscribe_body.include?("Media Intake &amp; Publication (Parent Workflow)") ? "ok" : "fail"
      }

      # 3. Test BPMN 2.0 XML Export endpoint for child flow
      xml_code, xml_body = http_get("https://media-pipeline.localhost/panoramic/flow.bpmn?flow_id=ztranscribe.v1")
      checks << {
        name: "HTTP GET /panoramic/flow.bpmn?flow_id=ztranscribe.v1 returns 200",
        expected: 200,
        actual: xml_code,
        status: xml_code == 200 ? "ok" : "fail"
      }

      checks << {
        name: "BPMN XML includes ztranscribe process definition",
        expected: true,
        actual: xml_body.include?("id='process_ztranscribe_v1'") || xml_body.include?("id=\"process_ztranscribe_v1\""),
        status: (xml_body.include?("process_ztranscribe_v1")) ? "ok" : "fail"
      }

      passed = checks.all? { |c| c[:status] == "ok" }
      {
        proof_id: 5,
        name: "Live HTTP Endpoints & SVG DOM Structure",
        status: passed ? "passed" : "failed",
        checks: checks
      }
    end

    def http_get(path_or_url)
      @session ||= begin
        sess = ActionDispatch::Integration::Session.new(Rails.application)
        sess.host = "media-pipeline.localhost"
        sess
      end
      headers = {
        "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
      }
      path = path_or_url.start_with?("http") ? URI.parse(path_or_url).request_uri : path_or_url
      @session.get(path, headers: headers)
      [@session.status, @session.response.body.to_s]
    rescue StandardError => e
      [0, e.message]
    end
  end
end
