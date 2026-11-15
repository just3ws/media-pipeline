# frozen_string_literal: true

require "rails_helper"

RSpec.describe EditorialReview do
  it "clears publication only for an approved publish decision with every check complete" do
    review = described_class.new(
      decision: "publish_short",
      recording_quality: "short_form",
      consent_status: "not_applicable",
      rights_status: "cleared",
      sensitive_content_status: "cleared",
      metadata_approved: true,
      reviewer: "local_operator",
      rationale: "Complete standalone short with cleared metadata.",
      reviewed_at: Time.current
    )

    expect(review).to be_publication_cleared
  end

  it "holds publication when consent, rights, or sensitive content needs review" do
    review = described_class.new(
      decision: "publish",
      recording_quality: "complete",
      consent_status: "needs_review",
      rights_status: "needs_review",
      sensitive_content_status: "hold",
      metadata_approved: true,
      reviewer: "local_operator",
      rationale: "Review required.",
      reviewed_at: Time.current
    )

    expect(review).not_to be_publication_cleared
  end
end
