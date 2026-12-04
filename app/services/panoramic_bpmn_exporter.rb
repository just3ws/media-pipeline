# frozen_string_literal: true

require "rexml/document"

class PanoramicBpmnExporter
  BPMN_NS = "http://www.omg.org/spec/BPMN/20100524/MODEL"
  BPMNDI_NS = "http://www.omg.org/spec/BPMN/20100524/DI"
  DC_NS = "http://www.omg.org/spec/DD/20100524/DC"
  DI_NS = "http://www.omg.org/spec/DD/20100524/DI"
  TARGET_NAMESPACE = "#{PipelineConfigService.public_url}/panoramic"

  MEDIA_PUB_BOUNDS = {
    "start" => [34, 54, 32, 32],
    "content_identity" => [95, 50, 130, 40],
    "metadata_extract" => [255, 50, 135, 40],
    "gate_identity" => [418, 48, 44, 44],
    "duplicate" => [520, 54, 130, 32],
    "cancel_hold" => [680, 54, 130, 32],
    "posix_hold" => [855, 54, 130, 32],
    "audio_extract" => [95, 170, 130, 40],
    "local_transcription" => [255, 168, 145, 44],
    "enrichment" => [430, 170, 145, 40],
    "title_gate" => [613, 168, 44, 44],
    "title_hold" => [720, 174, 130, 32],
    "round_robin_gate" => [95, 293, 44, 44],
    "round_robin_noop" => [210, 299, 135, 32],
    "quota_gate" => [418, 293, 44, 44],
    "quota_hold" => [535, 299, 130, 32],
    "daily_preflight" => [710, 295, 135, 40],
    "publishing" => [95, 425, 130, 40],
    "post_publish_gate" => [293, 423, 44, 44],
    "publish_retry_hold" => [250, 485, 130, 32],
    "archive" => [405, 425, 130, 40],
    "canonical_transcription" => [590, 423, 150, 44],
    "post_publish_hooks" => [760, 423, 150, 44],
    "end_published" => [930, 429, 32, 32],
    "end" => [930, 429, 32, 32]
  }.freeze

  ZTRANSCRIBE_BOUNDS = {
    "start_fast_wav" => [34, 42, 32, 32],
    "start_canonical_url" => [34, 82, 32, 32],
    "input_routing_gate" => [163, 53, 44, 44],
    "primed" => [320, 53, 180, 44],
    "input_error" => [550, 20, 140, 30],
    "raw" => [240, 173, 180, 44],
    "transcription_confidence_gate" => [473, 173, 44, 44],
    "exit_fast_stt" => [630, 160, 140, 32],
    "transcription_error" => [630, 210, 140, 30],
    "cleaned" => [150, 293, 180, 44],
    "boundaries" => [398, 293, 180, 44],
    "distilled" => [40, 428, 160, 44],
    "timeline" => [238, 428, 150, 44],
    "diarization_gate" => [438, 428, 44, 44],
    "diarized" => [508, 400, 130, 36],
    "diarization_error" => [508, 450, 140, 30],
    "embedded" => [698, 428, 160, 44],
    "published" => [908, 428, 150, 44],
    "end_canonical" => [1118, 434, 32, 32]
  }.freeze

  def initialize(definition: PanoramicFlowRegistry.default, state_machine: MediaAsset.aasm)
    @definition = definition
    @state_machine = state_machine
  end

  def to_xml
    document = REXML::Document.new
    definitions = document.add_element("bpmn:definitions", {
      "xmlns:bpmn" => BPMN_NS,
      "xmlns:bpmndi" => BPMNDI_NS,
      "xmlns:dc" => DC_NS,
      "xmlns:di" => DI_NS,
      "targetNamespace" => TARGET_NAMESPACE,
      "id" => "definitions_#{safe_id(@definition.flow_id)}"
    })

    add_flow_process(definitions)
    if @definition.flow_id == "ztranscribe.v1"
      add_ztranscribe_statechart_process(definitions)
    else
      add_statechart_process(definitions)
    end
    add_diagram_interchange(definitions)

    output = +""
    REXML::Formatters::Default.new.write(document, output)
    output
  end

  private

  def add_flow_process(definitions)
    process = definitions.add_element("bpmn:process", {
      "id" => "process_#{safe_id(@definition.flow_id)}",
      "name" => @definition.name,
      "isExecutable" => "false"
    })

    # LaneSet grouping
    if @definition.stages.any?
      lane_set = process.add_element("bpmn:laneSet", { "id" => "laneSet_#{safe_id(@definition.flow_id)}" })
      @definition.stages.each do |stage_id, stage_name|
        lane = lane_set.add_element("bpmn:lane", {
          "id" => "lane_#{safe_id(stage_id)}",
          "name" => stage_name
        })
        matching_nodes = @definition.nodes.select { |n| n["stage"] == stage_id }
        matching_nodes.each do |n|
          lane.add_element("bpmn:flowNodeRef").text = "flow_#{safe_id(n.fetch('id'))}"
        end
      end
    end

    @definition.nodes.each do |node|
      kind = node.fetch("kind")
      element_type = if node["call_activity"] == true
        "callActivity"
      else
        bpmn_node_type(kind)
      end

      attrs = {
        "id" => "flow_#{safe_id(node.fetch('id'))}",
        "name" => node.fetch("name")
      }
      if node["call_activity"] == true && node["subprocess_flow_id"].present?
        attrs["calledElement"] = "process_#{safe_id(node['subprocess_flow_id'])}"
      end

      element = process.add_element("bpmn:#{element_type}", attrs)
      checkpoint_ids = Array(node["checkpoint_ids"])
      if checkpoint_ids.any?
        element.add_element("bpmn:documentation").text = "Expected tracker points: #{checkpoint_ids.join(', ')}"
      end
    end

    @definition.flows.each_with_index do |flow, index|
      attributes = {
        "id" => "flow_edge_#{index + 1}",
        "sourceRef" => "flow_#{safe_id(flow.fetch('from'))}",
        "targetRef" => "flow_#{safe_id(flow.fetch('to'))}"
      }
      attributes["name"] = flow["condition"] if flow["condition"].present?
      process.add_element("bpmn:sequenceFlow", attributes)
    end
  end

  def add_statechart_process(definitions)
    process = definitions.add_element("bpmn:process", {
      "id" => "media_asset_lifecycle_statechart",
      "name" => "MediaAsset AASM lifecycle statechart",
      "isExecutable" => "false"
    })
    states = @state_machine.states
    initial_state = @state_machine.initial_state || states.first.name
    process.add_element("bpmn:startEvent", { "id" => "statechart_start", "name" => "Asset accepted" })
    states.each do |state|
      process.add_element("bpmn:task", {
        "id" => "state_#{safe_id(state.name)}",
        "name" => state.name.to_s.humanize
      })
    end
    process.add_element("bpmn:sequenceFlow", {
      "id" => "statechart_initial",
      "sourceRef" => "statechart_start",
      "targetRef" => "state_#{safe_id(initial_state)}"
    })

    transition_index = 0
    @state_machine.events.each do |event|
      event.transitions.each do |transition|
        Array(transition.from).each do |from_state|
          transition_index += 1
          process.add_element("bpmn:sequenceFlow", {
            "id" => "statechart_transition_#{transition_index}",
            "name" => event.name.to_s,
            "sourceRef" => "state_#{safe_id(from_state)}",
            "targetRef" => "state_#{safe_id(transition.to)}"
          })
        end
      end
    end
  end

  def add_ztranscribe_statechart_process(definitions)
    process = definitions.add_element("bpmn:process", {
      "id" => "ztranscribe_lifecycle_statechart",
      "name" => "Ztranscribe::MediaSource ingest_status lifecycle statechart",
      "isExecutable" => "false"
    })
    process.add_element("bpmn:startEvent", { "id" => "zt_statechart_start", "name" => "Source accepted" })
    %w[queued running done failed cancelled].each do |state|
      process.add_element("bpmn:task", { "id" => "zt_state_#{state}", "name" => state.humanize })
    end
    [
      %w[zt_statechart_start zt_state_queued enqueue],
      %w[zt_state_queued zt_state_running claim],
      %w[zt_state_running zt_state_done complete],
      %w[zt_state_running zt_state_failed fail],
      %w[zt_state_failed zt_state_queued retry],
      %w[zt_state_queued zt_state_cancelled cancel],
      %w[zt_state_running zt_state_cancelled cancel]
    ].each_with_index do |(from, to, label), idx|
      process.add_element("bpmn:sequenceFlow", {
        "id" => "zt_statechart_transition_#{idx + 1}",
        "name" => label,
        "sourceRef" => from,
        "targetRef" => to
      })
    end
  end

  def add_diagram_interchange(definitions)
    diagram = definitions.add_element("bpmndi:BPMNDiagram", {
      "id" => "BPMNDiagram_#{safe_id(@definition.flow_id)}",
      "name" => @definition.name
    })
    plane = diagram.add_element("bpmndi:BPMNPlane", {
      "id" => "BPMNPlane_1",
      "bpmnElement" => "process_#{safe_id(@definition.flow_id)}"
    })

    bounds_map = (@definition.flow_id == "ztranscribe.v1" ? ZTRANSCRIBE_BOUNDS : MEDIA_PUB_BOUNDS)

    @definition.nodes.each do |node|
      node_id = node.fetch("id")
      coords = bounds_map[node_id] || [100, 100, 120, 40]
      shape = plane.add_element("bpmndi:BPMNShape", {
        "id" => "shape_flow_#{safe_id(node_id)}",
        "bpmnElement" => "flow_#{safe_id(node_id)}"
      })
      shape.add_element("dc:Bounds", {
        "x" => coords[0].to_s,
        "y" => coords[1].to_s,
        "width" => coords[2].to_s,
        "height" => coords[3].to_s
      })
    end

    @definition.flows.each_with_index do |flow, index|
      edge = plane.add_element("bpmndi:BPMNEdge", {
        "id" => "edge_flow_edge_#{index + 1}",
        "bpmnElement" => "flow_edge_#{index + 1}"
      })
      from_coords = bounds_map[flow["from"]] || [100, 100, 120, 40]
      to_coords = bounds_map[flow["to"]] || [300, 100, 120, 40]

      source_x = from_coords[0] + (from_coords[2] / 2)
      source_y = from_coords[1] + (from_coords[3] / 2)
      target_x = to_coords[0] + (to_coords[2] / 2)
      target_y = to_coords[1] + (to_coords[3] / 2)

      edge.add_element("di:waypoint", { "x" => source_x.to_s, "y" => source_y.to_s })
      edge.add_element("di:waypoint", { "x" => target_x.to_s, "y" => target_y.to_s })
    end
  end

  def bpmn_node_type(kind)
    { "startEvent" => "startEvent", "endEvent" => "endEvent", "gateway" => "exclusiveGateway", "task" => "task" }.fetch(kind)
  end

  def safe_id(value)
    value.to_s.gsub(/[^A-Za-z0-9_]/, "_")
  end
end
