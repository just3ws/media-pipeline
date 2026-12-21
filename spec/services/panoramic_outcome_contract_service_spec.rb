# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicOutcomeContractService do
  subject(:contract) { described_class.load }

  it "loads versioned business outcomes with distinct definition and occurrence identities" do
    expect(contract.contract.fetch("schema_version")).to eq(1)
    expect(contract.contract.fetch("identity_contract").fetch("definition_ids").keys)
      .to contain_exactly("business_process", "business_decision", "codepoint", "boundary")
    expect(contract.contract.fetch("identity_contract").fetch("occurrence_ids").keys)
      .to contain_exactly("journey_id", "run_id", "observation_uuid", "causation_id", "trace_id", "span_id")
    expect(contract.contract.fetch("outcomes").map { |item| item.fetch("id") }).to include(
      "outcome/media-publication-acknowledged", "outcome/canonical-transcription-completed"
    )
  end

  it "keeps publication acknowledgment separate from remote visibility and playlist reconciliation" do
    outcome = contract.contract.fetch("outcomes").find { |item| item.fetch("id") == "outcome/media-publication-acknowledged" }
    expect(outcome.fetch("semantics")).to include("not independent proof of remote visibility")
    expect(outcome.fetch("success")).to include("checkpoint_id" => "publication.complete", "outcome" => "exit")
  end

  it "requires complete metric semantics and returns no data for an empty denominator" do
    expect(contract.contract.fetch("metric_contracts")).to all(include(
      "event_semantics", "numerator", "denominator", "cohort", "window", "unit", "source",
      "revision", "missing_evidence", "zero_denominator", "active"
    ))
    expect(contract.contract.fetch("metric_contracts").map { |metric| metric.fetch("zero_denominator") })
      .to all(include("null"))
  end

  it "keeps cost components separate and marks unmeasured money and human effort incomplete" do
    cost = contract.contract.fetch("cost_contracts").first

    expect(cost.fetch("components").keys).to contain_exactly("compute", "queue_wait", "external", "human_review")
    expect(cost.fetch("components").dig("external", "state")).to eq("units_observed_dollars_not_available")
    expect(cost.fetch("components").dig("human_review", "state")).to eq("not_instrumented")
    expect(cost.fetch("status")).to eq("incomplete")
    expect(cost.fetch("overlap_rule")).to include("never add parent wall time to child intervals")
  end

  it "rejects a metric that omits its cohort definition" do
    data = contract.contract.deep_dup
    data.fetch("metric_contracts").first.delete("cohort")

    expect { described_class.new(data) }.to raise_error(described_class::InvalidContract, /missing fields: cohort/)
  end

  it "rejects an outcome mapped to a different workflow version" do
    data = contract.contract.deep_dup
    data.fetch("outcomes").first["contract_version"] = 99

    expect { described_class.new(data) }.to raise_error(described_class::InvalidContract, /workflow contract drift/)
  end
end
