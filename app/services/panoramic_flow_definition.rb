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
