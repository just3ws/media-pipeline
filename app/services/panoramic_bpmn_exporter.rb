# frozen_string_literal: true

require "rexml/document"

class PanoramicBpmnExporter
  BPMN_NS = "http://www.omg.org/spec/BPMN/20100524/MODEL"
  TARGET_NAMESPACE = "https://media-pipeline.localhost/panoramic"

  def initialize(definition: PanoramicFlowRegistry.default, state_machine: MediaAsset.aasm)
    @definition = definition
    @state_machine = state_machine
  end

  def to_xml
    document = REXML::Document.new
    definitions = document.add_element("bpmn:definitions", {
      "xmlns:bpmn" => BPMN_NS,
      "targetNamespace" => TARGET_NAMESPACE,
      "id" => "definitions_#{safe_id(@definition.flow_id)}"
    })

    add_flow_process(definitions)
    add_statechart_process(definitions)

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
    @definition.nodes.each do |node|
      element = process.add_element("bpmn:#{bpmn_node_type(node.fetch('kind'))}", {
        "id" => "flow_#{safe_id(node.fetch('id'))}",
        "name" => node.fetch("name")
      })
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

  def bpmn_node_type(kind)
    { "startEvent" => "startEvent", "endEvent" => "endEvent", "gateway" => "exclusiveGateway", "task" => "task" }.fetch(kind)
  end

  def safe_id(value)
    value.to_s.gsub(/[^A-Za-z0-9_]/, "_")
  end
end
