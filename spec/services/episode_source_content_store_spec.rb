# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeSourceContentStore do
  let(:temporary_root) { Dir.mktmpdir }
  let(:store) { described_class.new(storage_root: File.join(temporary_root, "private-content")) }
  let(:source_id) { "source-#{"a" * 64}" }
  let(:source) do
    {
      "source_id" => source_id,
      "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "content_revision" => "2020-01-02"
    }
  end
  let(:content) { "Public source passage for local editorial review." }
  let(:content_sha256) { Digest::SHA256.hexdigest(content.b) }

  after { FileUtils.remove_entry(temporary_root) }

  it "stores only hash-verified screened text with private permissions" do
    expect(store.write(source: source, text: content, content_sha256: content_sha256, fetched_at: Time.utc(2026, 11, 18))).to be(true)

    record = store.read(source_id)
    expect(record.fetch("text")).to eq(content)
    expect(record.fetch("scan_status")).to eq("no_patterns_detected")
    record_path = Dir[File.join(temporary_root, "private-content", "*.json")].fetch(0)
    expect(File.stat(record_path).mode & 0o777).to eq(0o600)
    expect(File.stat(File.dirname(record_path)).mode & 0o777).to eq(0o700)
  end

  it "binds content review to the exact current hash" do
    store.write(source: source, text: content, content_sha256: content_sha256, fetched_at: Time.utc(2026, 11, 18))

    expect(store.review(source_id: source_id, expected_content_sha256: "0" * 64, decision: "clear")).to be(false)
    expect(store.review(source_id: source_id, expected_content_sha256: content_sha256, decision: "clear")).to be(true)

    review = store.read(source_id).fetch("review")
    expect(review).to include("status" => "clear", "reviewer_kind" => "human", "reviewed_by" => "local_operator",
      "content_sha256" => content_sha256, "policy_ids" => described_class::REVIEW_POLICY_IDS)
  end

  it "discards stored text when the human review places the source on hold" do
    store.write(source: source, text: content, content_sha256: content_sha256, fetched_at: Time.utc(2026, 11, 18))

    expect(store.review(source_id: source_id, expected_content_sha256: content_sha256,
      decision: "hold", hold_code: "sensitive_context")).to be(true)

    held_record = store.read(source_id)
    expect(held_record["text"]).to be_nil
    expect(held_record.dig("review", "status")).to eq("held")
    expect(held_record.dig("review", "hold_code")).to eq("sensitive_context")
  end

  it "rejects unsafe source IDs and content that does not match the supplied hash" do
    expect(store.write(source: source.merge("source_id" => "../escape"), text: content, content_sha256: content_sha256,
      fetched_at: Time.utc(2026, 11, 18))).to be(false)
    expect(store.write(source: source, text: content, content_sha256: "0" * 64, fetched_at: Time.utc(2026, 11, 18))).to be(false)
  end

  it "accepts only a revision-pinned just3ws GitHub file locator as an additional public source type" do
    url = "https://github.com/just3ws/example/blob/#{"f" * 40}/lib/example.rb#L4-L12"
    github_source = source.merge("canonical_url" => url, "content_revision" => "f" * 40)
    expect(store.write(source: github_source, text: content, content_sha256: content_sha256,
      fetched_at: Time.utc(2026, 11, 18))).to be(true)

    expect(store.read(source_id).fetch("canonical_url")).to eq(url)
    expect(store.write(source: github_source.merge("canonical_url" => "https://raw.githubusercontent.com/just3ws/example/file.rb"),
      text: content, content_sha256: content_sha256, fetched_at: Time.utc(2026, 11, 18))).to be(false)
  end
end
