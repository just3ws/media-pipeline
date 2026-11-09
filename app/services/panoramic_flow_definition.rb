# frozen_string_literal: true

require "yaml"

class PanoramicFlowDefinition
  FLOW_PATH = Rails.root.join("config/panoramic_flows/media-publication.v1.yml")

  def self.load(path: FLOW_PATH)
    data = YAML.safe_load_file(path, aliases: false)
    new(data)
  end

  attr_reader :data

  def initialize(data)
    @data = data.deep_stringify_keys
    validate!
  end

  def flow_id
    data.fetch("flow_id")
  end

  def workflow_id
    data.fetch("workflow_id")
  end

  def contract_version
    Integer(data.fetch("contract_version", 1))
  end

  def name
    data.fetch("name")
  end

  def stages
    data.fetch("stages").map { |stage| [stage.fetch("id"), stage.fetch("label")] }
  end

  def nodes
    data.fetch("nodes")
  end

  def flows
    data.fetch("flows")
  end

  def expected_checkpoints
    nodes.flat_map { |node| Array(node["checkpoint_ids"]) }.uniq
  end

  def node_by_id(node_id)
    nodes.find { |node| node["id"] == node_id.to_s }
  end

  def flows_from(node_id)
    flows.select { |flow| flow["from"] == node_id.to_s }
  end

  def flows_to(node_id)
    flows.select { |flow| flow["to"] == node_id.to_s }
  end

  def gateways
    nodes.select { |node| node["kind"] == "gateway" }
  end

  def tasks
    nodes.select { |node| node["kind"] == "task" }
  end

  def start_event
    nodes.find { |node| node["kind"] == "startEvent" }
  end

  def end_events
    nodes.select { |node| node["kind"] == "endEvent" }
  end

  def gate_decisions_for(gateway_id)
    node = node_by_id(gateway_id)
    return nil unless node && node["kind"] == "gateway"

    outgoing = flows_from(gateway_id)
    checkpoints = Array(node["checkpoint_ids"])

    exit_flows = outgoing.select do |flow|
      cond = flow["condition"].to_s
      cond.start_with?("exit:") || (!cond.start_with?("error:") && cond.present?)
    end

    error_flows = outgoing.select do |flow|
      flow["condition"].to_s.start_with?("error:")
    end

    {
      "gateway_id" => node["id"],
      "gateway_name" => node["name"],
      "checkpoints" => checkpoints,
      "entry" => {
        "identifier" => "entry",
        "checkpoints" => checkpoints,
        "description" => node["description"] || "Evaluating #{node['name']}"
      },
      "exit" => exit_flows.map do |flow|
        {
          "condition" => flow["condition"],
          "to_node_id" => flow["to"],
          "to_node_name" => node_by_id(flow["to"])&.dig("name")
        }
      end,
      "error" => error_flows.map do |flow|
        {
          "condition" => flow["condition"],
          "to_node_id" => flow["to"],
          "to_node_name" => node_by_id(flow["to"])&.dig("name")
        }
      end
    }
  end

  def gate_decision_map
    gateways.each_with_object({}) do |gate, hash|
      hash[gate["id"]] = gate_decisions_for(gate["id"])
    end
  end

  def to_diagram_data
    {
      "flow_id" => flow_id,
      "workflow_id" => workflow_id,
      "contract_version" => contract_version,
      "name" => name,
      "stages" => stages.map { |id, label| { "id" => id, "label" => label } },
      "nodes" => nodes.map do |node|
        decisions = node["kind"] == "gateway" ? gate_decisions_for(node["id"]) : nil
        node.merge({
          "incoming_count" => flows_to(node["id"]).size,
          "outgoing_count" => flows_from(node["id"]).size,
          "gate_decisions" => decisions
        })
      end,
      "flows" => flows.map do |flow|
        cond = flow["condition"].to_s
        decision_type = if cond.start_with?("exit:")
          "exit"
        elsif cond.start_with?("error:")
          "error"
        else
          "sequence"
        end
        flow.merge("decision_type" => decision_type)
      end,
      "gate_decision_map" => gate_decision_map
    }
  end

  def to_mermaid
    lines = ["flowchart TD"]
    lines << "  %% Generated canonically from #{flow_id} (contract v#{contract_version})"

    nodes_by_stage = nodes.group_by { |n| n["stage"].presence || "lifecycle" }
    stage_labels = stages.to_h.merge("lifecycle" => "Lifecycle Invariants & Offramps")

    nodes_by_stage.each do |stage_id, stage_nodes|
      label = stage_labels[stage_id] || stage_id.to_s.humanize
      lines << "  subgraph stage_#{stage_id} [\"#{label}\"]"
      stage_nodes.each do |node|
        node_id = node["id"]
        safe_name = node["name"].to_s.gsub('"', "'")
        shape = case node["kind"]
        when "startEvent"
          "#{node_id}([\"#{safe_name}\"]):::startNode"
        when "gateway"
          "#{node_id}{\"#{safe_name}\"}:::gatewayNode"
        when "endEvent"
          if node_id.include?("hold")
            "#{node_id}(([\"#{safe_name}\"])):::holdNode"
          elsif node_id.include?("cancel") || node_id.include?("interrupt") || node_id.include?("duplicate")
            "#{node_id}(([\"#{safe_name}\"])):::errorNode"
          elsif node_id.include?("noop")
            "#{node_id}(([\"#{safe_name}\"])):::noopNode"
          else
            "#{node_id}(([\"#{safe_name}\"])):::endNode"
          end
        else
          "#{node_id}[\"#{safe_name}\"]:::taskNode"
        end
        lines << "    #{shape}"
      end
      lines << "  end"
    end

    flows.each do |flow|
      from = flow["from"]
      to = flow["to"]
      cond = flow["condition"]

      if cond.present?
        safe_cond = cond.to_s.gsub('"', "'")
        lines << "  #{from} -->|\"#{safe_cond}\"| #{to}"
      else
        lines << "  #{from} --> #{to}"
      end
    end

    lines << "  classDef startNode fill:#f0fdf4,stroke:#16a34a,stroke-width:2px,color:#15803d;"
    lines << "  classDef taskNode fill:#ffffff,stroke:#0284c7,stroke-width:1.5px,color:#0f172a;"
    lines << "  classDef gatewayNode fill:#faf5ff,stroke:#7c3aed,stroke-width:2.5px,color:#6d28d9;"
    lines << "  classDef endNode fill:#f8fafc,stroke:#475569,stroke-width:2px,color:#334155;"
    lines << "  classDef holdNode fill:#fef3c7,stroke:#d97706,stroke-width:2px,color:#92400e;"
    lines << "  classDef errorNode fill:#fef2f2,stroke:#dc2626,stroke-width:2px,color:#991b1b;"
    lines << "  classDef noopNode fill:#f1f5f9,stroke:#64748b,stroke-width:1.5px,stroke-dasharray:4 2,color:#475569;"

    lines.join("\n")
  end

  private

  def validate!
    node_ids = nodes.map { |node| node.fetch("id") }
    raise ArgumentError, "Panoramic flow contains duplicate node IDs" unless node_ids.uniq == node_ids

    checkpoint_ids = nodes.flat_map { |node| Array(node["checkpoint_ids"]) }
    raise ArgumentError, "Panoramic flow contains duplicate checkpoint IDs" unless checkpoint_ids.uniq == checkpoint_ids

    flows.each do |flow|
      unless node_ids.include?(flow.fetch("from")) && node_ids.include?(flow.fetch("to"))
        raise ArgumentError, "Panoramic flow references an unknown node"
      end
    end
  end
end
