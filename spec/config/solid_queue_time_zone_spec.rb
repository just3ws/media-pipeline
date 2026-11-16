# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Solid Queue recurring schedule time zone" do
  it "uses America/Chicago for operator wall-clock schedules" do
    expect(SolidQueue.time_zone).to eq("America/Chicago")
  end
end
