# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeSourceContentService do
  let(:source_id) { "source-#{"b" * 64}" }
  let(:source) do
    {
      "source_id" => source_id, "kind" => "article",
      "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "content_revision" => "2020-01-02", "visibility" => "public", "eligibility" => "approved",
      "rights" => "cleared", "consent" => "not_applicable", "approved_by" => "local_operator",
      "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-review-v1"]
    }
  end
  let(:catalog) do
    { "schema_version" => "1.0", "snapshot_id" => "catalog-approved-01", "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => [source] }
  end
  let(:html) { "<html><body><main id='main-content'><h1>Example article</h1><article><p>The reviewed passage.</p><script>private marker</script></article><nav>Navigation</nav></main></body></html>" }
  let(:store) { instance_double(EpisodeSourceContentStore) }
  let(:scanner) do
    Class.new do
      def self.screen(_text, **_options)
        EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil)
      end
    end
  end
  let(:transport) { ->(_uri) { { status: 200, content_type: "text/html; charset=utf-8", body: html } } }
  let(:service) do
    described_class.new(store: store, scanner: scanner, transport: transport, clock: -> { Time.utc(2026, 11, 18, 12) })
  end

  it "screens extracted public HTML before storing it for manual review" do
    expect(store).to receive(:write) do |args|
      expect(args[:source]).to eq(source)
      expect(args[:text]).to include("Example article", "The reviewed passage.")
      expect(args[:text]).to include("Passage 1:", "Section: Example article")
      expect(args[:text]).not_to include("private marker", "Navigation")
      expect(args[:content_sha256]).to eq(Digest::SHA256.hexdigest(args[:text].b))
      true
    end

    result = service.retrieve(source_id: source_id, catalog: catalog)
    expect(result.status).to eq("stored_for_human_review")
    expect(result.content_sha256).to match(/\A[a-f0-9]{64}\z/)
  end

  it "preserves UTF-8 punctuation from public HTML response bytes" do
    utf8_html = "<html><meta charset=\"UTF-8\"><body><main id=\"main-content\"><p>People talked; the machine didn’t witness it.</p></main></body></html>".b
    utf8_transport = ->(_uri) { { status: 200, content_type: "text/html; charset=utf-8", body: utf8_html } }
    utf8_service = described_class.new(store: store, scanner: scanner, transport: utf8_transport)
    expect(store).to receive(:write) do |args|
      expect(args[:text]).to include("machine didn’t witness it.")
      expect(args[:text]).not_to include("didnâ")
      true
    end

    result = utf8_service.retrieve(source_id: source_id, catalog: catalog)

    expect(result.status).to eq("stored_for_human_review")
  end

  it "uses the explicitly supplied public-surface scanner path" do
    scanner_path = "/opt/just3ws/bin/audit_public_surface.rb"
    expect(scanner).to receive(:screen).with(instance_of(String), scanner_path: scanner_path).and_call_original
    allow(store).to receive(:write).and_return(true)

    result = service.retrieve(source_id: source_id, catalog: catalog, scanner_path: scanner_path)

    expect(result.stored?).to be(true)
  end

  it "does not fetch or store unapproved sources" do
    expect(transport).not_to receive(:call)
    expect(store).not_to receive(:write)

    result = service.retrieve(source_id: source_id, catalog: catalog.deep_dup.tap { |copy| copy["sources"][0]["eligibility"] = "candidate" })
    expect(result.error_code).to eq("source_not_eligible")
  end

  it "rejects non-canonical hosts before network access" do
    expect(transport).not_to receive(:call)
    expect(store).not_to receive(:write)

    unsafe_catalog = catalog.deep_dup
    unsafe_catalog["sources"][0]["canonical_url"] = "https://example.invalid/2020/01/02/example/"
    result = service.retrieve(source_id: source_id, catalog: unsafe_catalog)
    expect(result.error_code).to eq("source_url_not_allowed")
  end

  it "does not store content when the scanner reports a finding" do
    finding_scanner = Class.new do
      def self.screen(_text, **_options)
        finding = { "detector" => "credential-pattern", "category" => "credential", "risk" => "high" }
        EpisodeArtifactScreenService::Result.new(status: "review_required", findings: [finding], error_code: nil)
      end
    end
    finding_service = described_class.new(store: store, scanner: finding_scanner, transport: transport)
    expect(store).not_to receive(:write)

    result = finding_service.retrieve(source_id: source_id, catalog: catalog)
    expect(result).to have_attributes(status: "held", finding_codes: ["credential-pattern"], error_code: "source_screen_review_required")
  end

  it "does not store content when the scanner is unavailable" do
    unavailable_scanner = Class.new do
      def self.screen(_text, **_options)
        EpisodeArtifactScreenService::Result.new(status: "unavailable", findings: [], error_code: "scanner_unavailable")
      end
    end
    unavailable_service = described_class.new(store: store, scanner: unavailable_scanner, transport: transport)
    expect(store).not_to receive(:write)

    result = unavailable_service.retrieve(source_id: source_id, catalog: catalog)
    expect(result).to have_attributes(status: "held", error_code: "scanner_unavailable", finding_codes: [])
  end

  it "rejects oversized responses before parsing or scanning" do
    oversized_transport = ->(_uri) { { status: 200, content_type: "text/html", body: "x" * (described_class::MAX_RESPONSE_BYTES + 1) } }
    oversized_service = described_class.new(store: store, scanner: scanner, transport: oversized_transport)
    expect(scanner).not_to receive(:screen)
    expect(store).not_to receive(:write)

    result = oversized_service.retrieve(source_id: source_id, catalog: catalog)
    expect(result.error_code).to eq("source_response_too_large")
  end

  it "does not follow redirects or store non-success responses" do
    redirect_service = described_class.new(store: store, scanner: scanner,
      transport: ->(_uri) { { status: 302, content_type: "text/html", body: html } })
    expect(store).not_to receive(:write)

    result = redirect_service.retrieve(source_id: source_id, catalog: catalog)
    expect(result.status).to eq("held")
  end

  it "prepares only hash-matched human-cleared content for the existing model-input gate" do
    content = "A reviewed passage."
    digest = Digest::SHA256.hexdigest(content.b)
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(catalog)
    allow(store).to receive(:read).with(source_id).and_return({
      "canonical_url" => source.fetch("canonical_url"), "content_revision" => source.fetch("content_revision"),
      "content_sha256" => digest, "text" => content,
      "review" => {
        "status" => "clear", "reviewer_kind" => "human", "reviewed_by" => "local_operator",
        "reviewed_at" => "2026-11-18T12:00:00Z", "content_sha256" => digest,
        "policy_ids" => EpisodeSourceContentStore::REVIEW_POLICY_IDS
      }
    })

    prepared = service.model_input_record(source_id: source_id, catalog: catalog)

    expect(prepared.fetch("source").dig("source_screen")).to include(
      "status" => "clear", "reviewer_kind" => "human", "content_sha256" => digest
    )
    expect(prepared.fetch("source").fetch("locator")).to eq(
      "type" => "public_record", "value" => source.fetch("canonical_url")
    )
    expect(prepared.fetch("source").fetch("evidence_locators")).to eq(
      ["passage:1@sha256:#{digest}"]
    )
    expect(prepared.fetch("human_review")).to include("source_id" => source_id, "content_sha256" => digest)
    expect(prepared.fetch("content")).to eq(content)
  end

  it "creates revision-bound passage locators from the reviewed content" do
    content = "Passage 1:\nSection: Example article\nThe reviewed passage."
    digest = Digest::SHA256.hexdigest(content.b)
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(catalog)
    allow(store).to receive(:read).with(source_id).and_return({
      "canonical_url" => source.fetch("canonical_url"), "content_revision" => source.fetch("content_revision"),
      "content_sha256" => digest, "text" => content,
      "review" => {
        "status" => "clear", "reviewer_kind" => "human", "reviewed_by" => "local_operator",
        "reviewed_at" => "2026-11-18T12:00:00Z", "content_sha256" => digest,
        "policy_ids" => EpisodeSourceContentStore::REVIEW_POLICY_IDS
      }
    })

    prepared = service.model_input_record(source_id: source_id, catalog: catalog)

    expect(prepared.dig("source", "evidence_locators")).to eq(["passage:1@sha256:#{digest}"])
  end

  it "does not prepare held source content for model input" do
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(catalog)
    allow(store).to receive(:read).with(source_id).and_return({
      "canonical_url" => source.fetch("canonical_url"), "content_revision" => source.fetch("content_revision"),
      "content_sha256" => "a" * 64, "text" => "Held.", "review" => { "status" => "held" }
    })

    expect(service.model_input_record(source_id: source_id, catalog: catalog)).to be_nil
  end

  it "retrieves only the approved line range from a revision-pinned public GitHub file and screens it before storage" do
    github = github_catalog
    code_source = github.fetch("sources").last
    code_body = "module Example\n  def call\n    :ok\n  end\nend\n"
    github_transport = lambda do |uri|
      expect(uri.to_s).to eq("https://raw.githubusercontent.com/just3ws/example/#{PINNED_GITHUB_COMMIT}/lib/example.rb")
      { status: 200, content_type: "text/plain; charset=utf-8", body: code_body }
    end
    github_service = described_class.new(store: store, scanner: scanner, transport: github_transport)
    expect(store).to receive(:write) do |args|
      expect(args[:source]).to eq(code_source)
      expect(args[:text]).to eq("Repository file: lib/example.rb\nPinned commit: #{PINNED_GITHUB_COMMIT}\nRequested lines: 2-4\nPassage 1:\nL2:   def call\nL3:     :ok\nL4:   end")
      expect(args[:content_sha256]).to eq(Digest::SHA256.hexdigest(args[:text].b))
      true
    end

    result = github_service.retrieve(source_id: code_source.fetch("source_id"), catalog: github)
    expect(result).to have_attributes(status: "stored_for_human_review", error_code: nil)
  end

  it "does not retrieve code unless both the file and parent repository have independent approval" do
    github = github_catalog
    code_source = github.fetch("sources").last
    github_transport = ->(_uri) { raise "network should not be called" }
    github_service = described_class.new(store: store, scanner: scanner, transport: github_transport)
    expect(store).not_to receive(:write)

    unapproved_file = github.deep_dup.tap { |copy| copy.fetch("sources").last["eligibility"] = "candidate" }
    expect(github_service.retrieve(source_id: code_source.fetch("source_id"), catalog: unapproved_file).error_code)
      .to eq("source_not_eligible")

    unapproved_parent = github.deep_dup.tap { |copy| copy.fetch("sources").first["eligibility"] = "candidate" }
    expect(github_service.retrieve(source_id: code_source.fetch("source_id"), catalog: unapproved_parent).error_code)
      .to eq("source_not_eligible")
  end

  it "holds code when the line range is outside the pinned file, content is binary, or the scanner finds a pattern" do
    github = github_catalog
    code_source = github.fetch("sources").last
    outside_range = described_class.new(store: store, scanner: scanner,
      transport: ->(_uri) { { status: 200, content_type: "text/plain", body: "one\ntwo\n" } })
    expect(store).not_to receive(:write)
    expect(outside_range.retrieve(source_id: code_source.fetch("source_id"), catalog: github).error_code)
      .to eq("source_text_unavailable")

    binary = described_class.new(store: store, scanner: scanner,
      transport: ->(_uri) { { status: 200, content_type: "application/octet-stream", body: "\x00\xff".b } })
    expect(binary.retrieve(source_id: code_source.fetch("source_id"), catalog: github).error_code)
      .to eq("source_text_unavailable")

    finding_scanner = Class.new do
      def self.screen(_text, **_options)
        finding = { "detector" => "credential-pattern", "category" => "credential", "risk" => "high" }
        EpisodeArtifactScreenService::Result.new(status: "review_required", findings: [finding], error_code: nil)
      end
    end
    flagged = described_class.new(store: store, scanner: finding_scanner,
      transport: ->(_uri) { { status: 200, content_type: "text/plain", body: "one\ntwo\nthree\nfour\nfive\n" } })
    expect(flagged.retrieve(source_id: code_source.fetch("source_id"), catalog: github))
      .to have_attributes(status: "held", error_code: "source_screen_review_required", finding_codes: ["credential-pattern"])
  end

  it "exposes exact line and commit evidence locators only after the code excerpt hash is human-cleared" do
    github = github_catalog
    code_source = github.fetch("sources").last
    content = "Repository file: lib/example.rb\nPinned commit: #{PINNED_GITHUB_COMMIT}\nRequested lines: 2-4\nPassage 1:\nL2:   def call\nL3:     :ok\nL4:   end"
    digest = Digest::SHA256.hexdigest(content.b)
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(github)
    allow(store).to receive(:read).with(code_source.fetch("source_id")).and_return({
      "canonical_url" => code_source.fetch("canonical_url"), "content_revision" => PINNED_GITHUB_COMMIT,
      "content_sha256" => digest, "text" => content,
      "review" => {
        "status" => "clear", "reviewer_kind" => "human", "reviewed_by" => "local_operator",
        "reviewed_at" => "2026-11-18T12:00:00Z", "content_sha256" => digest,
        "policy_ids" => EpisodeSourceContentStore::REVIEW_POLICY_IDS
      }
    })

    prepared = service.model_input_record(source_id: code_source.fetch("source_id"), catalog: github)
    expect(prepared.dig("source", "locator")).to eq(
      "type" => "commit_file_lines", "value" => code_source.fetch("canonical_url")
    )
    expect(prepared.dig("source", "evidence_locators")).to eq([
      "lines:2-4@commit:#{PINNED_GITHUB_COMMIT}@sha256:#{digest}"
    ])
    expect(prepared.fetch("content")).to eq(content)
  end

  private

  PINNED_GITHUB_COMMIT = "c" * 40

  def github_catalog
    repository_id = "source-#{Digest::SHA256.hexdigest("https://github.com/just3ws/example")}"
    file_url = "https://github.com/just3ws/example/blob/#{PINNED_GITHUB_COMMIT}/lib/example.rb#L2-L4"
    file_id = "source-#{Digest::SHA256.hexdigest(file_url)}"
    repository = {
      "source_id" => repository_id, "kind" => "github_repository", "canonical_url" => "https://github.com/just3ws/example",
      "content_revision" => PINNED_GITHUB_COMMIT, "visibility" => "public", "eligibility" => "approved", "rights" => "cleared",
      "consent" => "not_applicable", "approved_by" => "local_operator", "approved_at" => "2026-11-18T12:00:00Z",
      "approval_policy_ids" => ["public-source-review-v1"], "locators" => [{ "type" => "repository_commit", "commit" => PINNED_GITHUB_COMMIT,
        "url" => "https://github.com/just3ws/example/commit/#{PINNED_GITHUB_COMMIT}" }]
    }
    file = {
      "source_id" => file_id, "parent_source_id" => repository_id, "kind" => "github_file",
      "canonical_url" => file_url, "content_revision" => PINNED_GITHUB_COMMIT, "visibility" => "public",
      "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable",
      "approved_by" => "local_operator", "approved_at" => "2026-11-18T12:00:00Z",
      "approval_policy_ids" => ["public-source-review-v1"],
      "locators" => [{ "type" => "commit_file_lines", "url" => file_url, "commit" => PINNED_GITHUB_COMMIT,
        "path" => "lib/example.rb", "start_line" => 2, "end_line" => 4 }]
    }
    sources = [repository, file]
    { "schema_version" => "1.0", "snapshot_id" => EpisodeSourceCatalogSnapshot.id(sources),
      "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => sources }
  end
end
