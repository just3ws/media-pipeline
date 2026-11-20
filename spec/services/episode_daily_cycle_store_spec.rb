# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EpisodeDailyCycleStore do
  around do |example|
    Dir.mktmpdir("episode-cycle-store-") do |root|
      @store = described_class.new(storage_root: root)
      example.run
    end
  end

  let(:cycle_key) { "2026-11-19" }

  it "claims a current scheduled cycle once and prevents an overlapping retry" do
    now = Time.iso8601("2026-11-19T14:00:00Z")

    first = @store.claim(cycle_key: cycle_key, trigger: "scheduled", now: now)
    retry_result = @store.claim(cycle_key: cycle_key, trigger: "scheduled", now: now + 1.minute)

    expect(first).to have_attributes(status: "claimed", error_code: nil)
    expect(retry_result).to have_attributes(status: "in_progress", error_code: "cycle_in_progress")
    expect(retry_result.record.fetch("started_at")).to eq(now.iso8601)
  end

  it "resumes an abandoned cycle from its last checkpoint with a bounded attempt count" do
    now = Time.iso8601("2026-11-19T14:00:00Z")
    @store.claim(cycle_key: cycle_key, trigger: "manual", now: now)
    @store.advance(cycle_key: cycle_key, status: "researching", now: now + 1.minute)

    resumed = @store.claim(cycle_key: cycle_key, trigger: "manual", now: now + 32.minutes)

    expect(resumed).to have_attributes(status: "resumed", error_code: nil)
    expect(resumed.record).to include("status" => "researching", "attempts" => 2)
    expect(resumed.record.fetch("events").last).to include("action" => "resumed")
  end

  it "enforces the 12.5-hour minimum interval across rolling 13-hour prime slots" do
    first = @store.claim(cycle_key: "2026-11-19T08", trigger: "scheduled", now: Time.iso8601("2026-11-19T14:00:00Z"))
    too_soon = @store.claim(cycle_key: "2026-11-19T20", trigger: "scheduled", now: Time.iso8601("2026-11-20T02:00:00Z"))
    next_cycle = @store.claim(cycle_key: "2026-11-19T21", trigger: "scheduled", now: Time.iso8601("2026-11-20T03:00:00Z"))

    expect(first.claimed?).to be(true)
    expect(too_soon).to have_attributes(status: "held", error_code: "minimum_interval_not_elapsed")
    expect(next_cycle.claimed?).to be(true)

    manual_override = @store.claim(cycle_key: "2026-11-19T22", trigger: "manual", now: Time.iso8601("2026-11-20T04:00:00Z"))
    expect(manual_override.claimed?).to be(true)
  end

  it "does not replay a missed scheduled window as a catch-up cycle" do
    result = @store.claim(cycle_key: cycle_key, trigger: "scheduled", now: Time.iso8601("2026-11-19T17:00:00Z"))

    expect(result).to have_attributes(status: "held", error_code: "missed_cycle_window")
    expect(@store.read(cycle_key)).to be_nil
  end

  it "requires the cycle key to match the local Chicago date" do
    result = @store.claim(cycle_key: "2026-11-18", trigger: "manual", now: Time.iso8601("2026-11-19T14:00:00Z"))

    expect(result).to have_attributes(status: "held", error_code: "cycle_key_not_current")
  end

  it "allows only the next lifecycle transition and stores redacted evidence" do
    now = Time.iso8601("2026-11-19T14:00:00Z")
    @store.claim(cycle_key: cycle_key, trigger: "manual", now: now)

    invalid = @store.advance(cycle_key: cycle_key, status: "released", now: now + 1.minute)
    advanced = @store.advance(cycle_key: cycle_key, status: "researching", now: now + 1.minute,
      evidence: { "source_ids" => ["src-public-1"], "sha256" => "a" * 64 })

    expect(invalid).to have_attributes(status: "held", error_code: "invalid_cycle_transition")
    expect(advanced).to have_attributes(status: "advanced", error_code: nil)
    expect(advanced.record.fetch("events").last.fetch("evidence")).to eq(
      "source_ids" => ["src-public-1"], "sha256" => "a" * 64
    )
    expect(JSON.generate(advanced.record)).not_to include("private text", "source content")
  end

  it "rejects free-form evidence and reason text" do
    now = Time.iso8601("2026-11-19T14:00:00Z")
    @store.claim(cycle_key: cycle_key, trigger: "manual", now: now)

    text_evidence = @store.advance(cycle_key: cycle_key, status: "researching", now: now + 1.minute,
      evidence: { "source_text" => "private text" })
    text_reason = @store.advance(cycle_key: cycle_key, status: "researching", now: now + 1.minute,
      reason_code: "private text")

    expect(text_evidence.error_code).to eq("invalid_cycle_evidence")
    expect(text_reason.error_code).to eq("invalid_reason_code")
  end

  it "serializes concurrent claims for the same cycle" do
    now = Time.iso8601("2026-11-19T14:00:00Z")
    results = 2.times.map do
      Thread.new { @store.claim(cycle_key: cycle_key, trigger: "manual", now: now) }
    end.map(&:value)

    expect(results.map(&:status).sort).to eq(%w[claimed in_progress])
  end
end
