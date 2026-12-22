# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeAutomatedArtifactReviewService do
  let(:content) { "A public, source-linked article with the required AI disclosure." }
  let(:content_sha256) { Digest::SHA256.hexdigest(content.b) }
  let(:screening) do
    EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil)
  end
  let(:scanner) { double(screen: screening) }
  let(:classifier) { ->(_kind, _content) { { status: "clear", reason_code: "no_material_risk" } } }
  let(:service) do
    described_class.new(scanner: scanner, classifier: classifier)
  end

  before do
    allow(PipelineConfigService).to receive(:llm_model).and_return("local-review-model")
  end

  it "clears exact-hash artifacts only after both the deterministic and contextual checks" do
    expect(scanner).to receive(:screen).with(content, scanner_path: "/local/scanner").and_return(screening)

    result = service.review(
      content: content, artifact_kind: "article", expected_content_sha256: content_sha256,
      scanner_path: "/local/scanner"
    )

    expect(result).to have_attributes(
      status: "automated_artifact_review_clear", policy_id: described_class::POLICY_ID,
      content_sha256: content_sha256, model: EpisodeLlmProvider.model_label, finding_codes: []
    )
  end

  it "holds when the deterministic public-surface scanner flags the artifact" do
    flagged = EpisodeArtifactScreenService::Result.new(
      status: "review_required", findings: [{ "detector" => "sensitive-context" }], error_code: nil
    )
    allow(scanner).to receive(:screen).and_return(flagged)
    expect(classifier).not_to receive(:call)

    result = service.review(content: content, artifact_kind: "article", expected_content_sha256: content_sha256)

    expect(result.status).to eq("held")
    expect(result.finding_codes).to eq(["sensitive-context"])
  end

  it "holds stale hashes and unsupported artifact kinds" do
    stale = service.review(content: content, artifact_kind: "article", expected_content_sha256: "c" * 64)
    invalid = service.review(content: content, artifact_kind: "thumbnail", expected_content_sha256: content_sha256)

    expect(stale.finding_codes).to eq(["artifact_hash_mismatch"])
    expect(invalid.finding_codes).to eq(["invalid_artifact"])
  end

  it "holds ambiguous contextual results" do
    unclear = described_class.new(scanner: scanner, classifier: ->(_kind, _content) {
      { status: "held", reason_code: "context_unclear" }
    })

    result = unclear.review(content: content, artifact_kind: "episode_script", expected_content_sha256: content_sha256)

    expect(result.status).to eq("held")
    expect(result.finding_codes).to eq(["context_unclear"])
  end
end
