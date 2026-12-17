# frozen_string_literal: true

require "rails_helper"

RSpec.describe PipelineErrorOccurrence do
  let(:pipeline_error) do
    PipelineError.create!(fingerprint: SecureRandom.hex(32), exception_class: "RuntimeError",
      message: "safe test error", source: "spec", severity: "error", handled: true,
      occurrences_count: 1, first_seen_at: Time.current, last_seen_at: Time.current)
  end

  let(:occurrence) do
    described_class.create!(pipeline_error: pipeline_error, error_uuid: SecureRandom.uuid,
      occurred_at: Time.current, context: { "reason_code" => "safe_test" })
  end

  it "rejects ActiveRecord updates and deletes" do
    record = occurrence

    expect { record.update!(context: { "reason_code" => "changed" }) }
      .to raise_error(ActiveRecord::ReadOnlyRecord, /append-only/)
    expect { record.destroy! }
      .to raise_error(ActiveRecord::ReadOnlyRecord, /append-only/)
  end

  it "prevents deleting an aggregate error that owns occurrence history" do
    occurrence

    expect { pipeline_error.destroy! }.to raise_error(ActiveRecord::DeleteRestrictionError)
    expect(described_class.exists?(error_uuid: occurrence.error_uuid)).to be(true)
  end

  it "prevents deleting a Panoramic run referenced by occurrence evidence" do
    run_id = PanoramicTrailService.start!(actor_kind: "subprocess", intent_id: "canonical_transcription",
      trigger: "occurrence_spec", flow_id: "ztranscribe.v1", point_id: "transcription.canonical_ingress",
      stage: "ingress", component: "ztranscribe")
    record = described_class.create!(pipeline_error: pipeline_error, panoramic_run_id: run_id,
      error_uuid: SecureRandom.uuid, occurred_at: Time.current)

    expect { PanoramicRun.find(run_id).destroy! }.to raise_error(ActiveRecord::DeleteRestrictionError)
    expect(described_class.exists?(record.id)).to be(true)
  end

  it "rejects database-level occurrence mutation" do
    record = occurrence

    expect do
      described_class.where(id: record.id).update_all(context: { "reason_code" => "changed" })
    end.to raise_error(ActiveRecord::StatementInvalid, /append-only evidence/)
  end
end
