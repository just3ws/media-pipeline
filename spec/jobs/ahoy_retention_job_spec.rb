# frozen_string_literal: true

require "rails_helper"

RSpec.describe AhoyRetentionJob, type: :job do
  it "deletes analytics records older than the retention window" do
    old_visit = Ahoy::Visit.create!(
      visit_token: SecureRandom.uuid,
      visitor_token: SecureRandom.uuid,
      started_at: 91.days.ago
    )
    old_event = Ahoy::Event.create!(
      visit_id: old_visit.id,
      name: "cockpit.page_view",
      properties: { surface: "dashboard" }.to_json,
      time: 91.days.ago
    )
    recent_visit = Ahoy::Visit.create!(
      visit_token: SecureRandom.uuid,
      visitor_token: SecureRandom.uuid,
      started_at: 1.day.ago
    )

    described_class.perform_now

    expect(Ahoy::Event.exists?(old_event.id)).to be(false)
    expect(Ahoy::Visit.exists?(old_visit.id)).to be(false)
    expect(Ahoy::Visit.exists?(recent_visit.id)).to be(true)
  end
end
