# frozen_string_literal: true

require "yaml"

class PanoramicOutcomeContractService
  PATH = Rails.root.join("config/panoramic_outcome_contracts.yml")
  REQUIRED_METRIC_FIELDS = %w[
    id outcome_id event_semantics numerator denominator cohort window unit source revision
    missing_evidence zero_denominator active
  ].freeze

  class InvalidContract < StandardError; end

  def self.load(path: PATH)
    new(YAML.safe_load_file(path, aliases: false).deep_stringify_keys)
  end

  attr_reader :contract

  def initialize(contract)
    @contract = contract
    validate!
  end

  def as_json
    contract
  end

  private

  def validate!
    raise InvalidContract, "schema_version must be 1" unless contract["schema_version"] == 1
    validate_occurrence_identity!
    outcomes = contract.fetch("outcomes")
    metrics = contract.fetch("metric_contracts")
    ids = outcomes.map { |item| item.fetch("id") } + metrics.map { |item| item.fetch("id") }
    raise InvalidContract, "outcome and metric IDs must be unique" unless ids.uniq == ids

    outcomes.each { |outcome| validate_outcome!(outcome) }
    metrics.each { |metric| validate_metric!(metric, outcomes) }
    validate_cost_contracts!(contract.fetch("cost_contracts"), outcomes)
    self
  rescue KeyError, TypeError, ArgumentError => error
    raise InvalidContract, "invalid outcome contract: #{error.message}"
  end

  def validate_occurrence_identity!
    identity = contract.fetch("identity_contract")
    %w[business_process business_decision codepoint boundary].each do |key|
      raise InvalidContract, "definition identity #{key} is required" if identity.dig("definition_ids", key).blank?
    end
    %w[journey_id run_id observation_uuid causation_id trace_id span_id].each do |key|
      raise InvalidContract, "occurrence identity #{key} is required" if identity.dig("occurrence_ids", key).blank?
    end
    raise InvalidContract, "runtime identifiers must not be metric labels" unless
      identity["metric_label_policy"] == "runtime_and_business_identifiers_forbidden"
  end

  def validate_outcome!(outcome)
    definition = PanoramicFlowRegistry.fetch(outcome.fetch("flow_id"))
    unless definition.workflow_id == outcome.fetch("workflow_id") &&
        definition.contract_version == Integer(outcome.fetch("contract_version"))
      raise InvalidContract, "workflow contract drift for #{outcome.fetch('id')}"
    end
    %w[ingress success].each do |role|
      boundary = outcome.fetch(role)
      raise InvalidContract, "#{role} boundary is incomplete for #{outcome.fetch('id')}" if
        boundary.values_at("checkpoint_id", "boundary_role").any?(&:blank?)
    end
    source = outcome.fetch("source")
    path = Rails.root.join(source.fetch("path"))
    raise InvalidContract, "missing source file for #{outcome.fetch('id')}" unless path.file?
    first = Integer(source.fetch("start_line"))
    last = Integer(source.fetch("end_line"))
    lines = File.readlines(path)
    raise InvalidContract, "source line range is invalid for #{outcome.fetch('id')}" unless
      first.positive? && last >= first && last <= lines.length
    raise InvalidContract, "source symbol is not present for #{outcome.fetch('id')}" unless
      lines[(first - 1)..(last - 1)].join.include?(source.fetch("symbol").delete_prefix("#{File.basename(path, '.rb')}#")) ||
      lines[(first - 1)..(last - 1)].join.include?(source.fetch("symbol").split("#").last)
  end

  def validate_metric!(metric, outcomes)
    missing = REQUIRED_METRIC_FIELDS.reject do |field|
      metric.key?(field) && (field == "active" || metric[field].present?)
    end
    raise InvalidContract, "metric #{metric['id']} missing fields: #{missing.join(', ')}" if missing.any?
    raise InvalidContract, "metric references unknown outcome: #{metric.fetch('outcome_id')}" unless
      outcomes.any? { |outcome| outcome["id"] == metric["outcome_id"] }
    raise InvalidContract, "metric revision must be positive" unless Integer(metric.fetch("revision")).positive?
  end

  def validate_cost_contracts!(costs, outcomes)
    costs.each do |cost|
      raise InvalidContract, "cost references unknown outcome: #{cost.fetch('outcome_id')}" unless
        outcomes.any? { |outcome| outcome["id"] == cost["outcome_id"] }
      components = cost.fetch("components")
      raise InvalidContract, "cost component set is incomplete for #{cost.fetch('id')}" unless
        %w[compute queue_wait external human_review].all? { |component| components[component].is_a?(Hash) }
      raise InvalidContract, "cost overlap rule is required for #{cost.fetch('id')}" if cost["overlap_rule"].blank?
      raise InvalidContract, "incomplete cost data must not claim a monetary total" if
        cost["status"] == "incomplete" && cost["missing_component_policy"].exclude?("do not publish")
    end
  end
end
