# frozen_string_literal: true

require "rails_helper"

RSpec.describe NistComplianceService do
  it "evaluates all declarative NIST SP 800-53 / CSF 2.0 controls as PASS" do
    report = described_class.evaluate
    expect(report["total_count"]).to be >= 10
    expect(report["all_passed"]).to be(true), "Failing controls: #{report["controls"].reject { |c| c["passed"] }.inspect}"
    expect(report["score_pct"]).to eq(100.0)
  end
end
