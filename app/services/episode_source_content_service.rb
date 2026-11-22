# frozen_string_literal: true

require "digest"
require "json"
require "net/http"
require "nokogiri"
require "openssl"
require "time"
require "timeout"
require "uri"
require "json_schemer"
require_relative "episode_artifact_screen_service"
require_relative "pipeline_config_service"
require_relative "episode_source_catalog_store"
require_relative "episode_source_content_store"
require_relative "episode_github_file_source_service"
require_relative "episode_automated_source_review_service"
require_relative "episode_package_contract"

class EpisodeSourceContentService
  MAX_RESPONSE_BYTES = 2_000_000
  MAX_TEXT_BYTES = EpisodeSourceContentStore::MAX_CONTENT_BYTES
  MAX_CODE_FILE_BYTES = 1_000_000
  MAX_CODE_FILE_LINES = 50_000
  ALLOWED_KINDS = %w[interview article public_video github_file].freeze
  SITE_HOST = "www.just3ws.com"
  PATHS = [
    %r{\A/interviews/[^/]+/?\z},
    %r{\A/videos/[^/]+/?\z},
    %r{\A/(?:19|20)\d{2}/\d{2}/\d{2}/[^/]+/?\z}
  ].freeze

  Result = Data.define(:status, :source_id, :content_sha256, :finding_codes, :error_code) do
    def stored? = status == "stored_for_human_review"
    def held? = status == "held"
  end

  def initialize(store: EpisodeSourceContentStore.new, scanner: EpisodeArtifactScreenService, transport: nil, clock: -> { Time.now.utc })
    @store = store
    @scanner = scanner
    @transport = transport || method(:fetch_response)
    @clock = clock
  end

  def retrieve(source_id:, catalog:, scanner_path: PipelineConfigService.public_surface_scanner_path)
    source = approved_source(source_id, catalog)
    return result("held", source_id, error_code: "source_not_eligible") unless source

    uri = canonical_uri(source, catalog)
    return result("held", source_id, error_code: "source_url_not_allowed") unless uri

    response = @transport.call(uri)
    return result("held", source_id, error_code: response[:error_code] || "source_fetch_failed") unless response[:status] == 200
    unless supported_content_type?(source, response[:content_type])
      return result("held", source_id, error_code: "source_content_type_unsupported")
    end
    return result("held", source_id, error_code: "source_response_too_large") unless response[:body].is_a?(String) && response[:body].bytesize <= MAX_RESPONSE_BYTES

    text = source["kind"] == "github_file" ? extract_code_excerpt(source, catalog, response[:body]) : extract_text(response[:body])
    return result("held", source_id, error_code: "source_text_unavailable") unless text && text.bytesize.between?(1, MAX_TEXT_BYTES)

    screening = @scanner.screen(text, scanner_path: scanner_path)
    unless screening.status == "no_patterns_detected"
      codes = screening.findings.map { |finding| finding.fetch("detector") }
      return result("held", source_id, finding_codes: codes, error_code: screening.error_code || "source_screen_review_required")
    end

    digest = Digest::SHA256.hexdigest(text.b)
    return result("held", source_id, error_code: "source_content_store_failed") unless @store.write(
      source: source, text: text, content_sha256: digest, fetched_at: @clock.call
    )

    result("stored_for_human_review", source_id, content_sha256: digest)
  rescue JSON::ParserError, Nokogiri::SyntaxError, URI::InvalidURIError, SystemCallError, Timeout::Error
    result("held", source_id, error_code: "source_fetch_failed")
  rescue StandardError
    result("held", source_id, error_code: "source_retrieval_failed")
  end

  def review(source_id:, expected_content_sha256:, decision:, hold_code: nil, reviewed_at: @clock.call)
    return result("held", source_id, error_code: "source_not_eligible") unless current_approved_source(source_id)

    saved = @store.review(
      source_id: source_id,
      expected_content_sha256: expected_content_sha256,
      decision: decision,
      hold_code: hold_code,
      reviewed_at: reviewed_at
    )
    return result("held", source_id, error_code: "stale_or_invalid_content_review") unless saved

    record = @store.read(source_id)
    result("review_recorded", source_id, content_sha256: record.fetch("content_sha256"))
  rescue StandardError
    result("held", source_id, error_code: "content_review_persistence_failed")
  end

  def model_input_record(source_id:, catalog:, automation_policy_id: nil)
    source = approved_source(source_id, catalog)
    return unless source
    return unless EpisodeSourceCatalogStore.read&.fetch("snapshot_id") == catalog.fetch("snapshot_id")

    record = @store.read(source_id)
    return unless record && record["canonical_url"] == source["canonical_url"]
    return unless record["content_revision"] == source["content_revision"]

    review = record["review"]
    return unless review && review["status"] == "clear" && review["content_sha256"] == record["content_sha256"]
    if review["reviewer_kind"] == "automated"
      return unless automation_policy_id == EpisodeAutomatedSourceReviewService::POLICY_ID
    elsif review["reviewer_kind"] != "human"
      return
    end

    source_screen = {
      "status" => "clear",
      "reviewer_kind" => review.fetch("reviewer_kind"),
      "reviewer_id" => review.fetch("reviewed_by"),
      "reviewed_at" => review.fetch("reviewed_at"),
      "policy_ids" => review.fetch("policy_ids"),
      "content_sha256" => record.fetch("content_sha256")
    }
    review_record = {
      "source_id" => source_id,
      "status" => "clear",
      "reviewer_kind" => review.fetch("reviewer_kind"),
      "reviewed_at" => review.fetch("reviewed_at"),
      "policy_ids" => review.fetch("policy_ids"),
      "content_sha256" => record.fetch("content_sha256")
    }
    review_record["reviewer_id"] = review.fetch("reviewed_by")
    review_record["provider"] = review["provider"] if review["provider"]
    review_record["model"] = review["model"] if review["model"]
    review_record["finding_codes"] = review["finding_codes"] if review["finding_codes"]
    locator = if source["kind"] == "github_file"
      { "type" => "commit_file_lines", "value" => source.fetch("canonical_url") }
    else
      { "type" => "public_record", "value" => source.fetch("canonical_url") }
    end
    source = source.merge(
      "source_screen" => source_screen,
      "locator" => locator,
      "evidence_locators" => evidence_locators(record.fetch("text"), record.fetch("content_sha256"), source)
    )
    review_key = review["reviewer_kind"] == "human" ? "human_review" : "automated_review"
    { "source" => source, review_key => review_record, "content" => record.fetch("text") }
  rescue StandardError
    nil
  end

  def autonomous_model_input_record(source_id:, catalog:, scanner_path: PipelineConfigService.public_surface_scanner_path)
    existing = model_input_record(
      source_id: source_id, catalog: catalog,
      automation_policy_id: EpisodeAutomatedSourceReviewService::POLICY_ID
    )
    return existing if existing

    source = approved_source(source_id, catalog)
    return unless source

    record = @store.read(source_id)
    unless record && record["canonical_url"] == source["canonical_url"] && record["content_revision"] == source["content_revision"]
      retrieved = retrieve(source_id: source_id, catalog: catalog, scanner_path: scanner_path)
      return unless retrieved.stored?

      record = @store.read(source_id)
    end
    return if record && record["canonical_url"] == source["canonical_url"] &&
      record["content_revision"] == source["content_revision"] && record.dig("review", "status") == "held"
    return unless record && record["text"].is_a?(String)

    review_result = EpisodeAutomatedSourceReviewService.new(
      catalog_store: EpisodeSourceCatalogStore, content_store: @store, clock: @clock
    ).review(source_id: source_id, expected_content_sha256: record.fetch("content_sha256"), scanner_path: scanner_path)
    return unless review_result.clear?

    model_input_record(
      source_id: source_id, catalog: catalog,
      automation_policy_id: EpisodeAutomatedSourceReviewService::POLICY_ID
    )
  rescue StandardError
    nil
  end

  private

  def approved_source(source_id, catalog)
    return nil unless catalog.is_a?(Hash) && catalog_schema.validate(catalog).none?

    sources = catalog.fetch("sources")
    return nil unless sources.map { |source| source["source_id"] }.uniq.length == sources.length

    source = sources.find { |entry| entry["source_id"] == source_id }
    return nil unless source && ALLOWED_KINDS.include?(source["kind"])
    return nil unless source["eligibility"] == "approved" && source["visibility"] == "public"
    return nil unless %w[cleared not_applicable].include?(source["rights"])
    return nil unless %w[confirmed not_applicable].include?(source["consent"])
    return nil if %w[interview public_video].include?(source["kind"]) && source["consent"] != "confirmed"
    return nil if source["kind"] == "github_file" && !approved_parent_repository?(source, sources)

    source
  rescue JSON::ParserError, SystemCallError
    nil
  end

  def current_approved_source(source_id)
    catalog = EpisodeSourceCatalogStore.read
    approved_source(source_id, catalog)
  end

  def canonical_uri(source, catalog)
    return github_raw_uri(source, catalog) if source["kind"] == "github_file"

    uri = URI.parse(source.fetch("canonical_url"))
    valid_path = PATHS.any? { |pattern| uri.path.match?(pattern) }
    return nil unless uri.scheme == "https" && uri.host == SITE_HOST && uri.port == 443
    return nil unless uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil? && valid_path

    uri
  end

  def supported_content_type?(source, content_type)
    media_type = content_type.to_s.downcase.split(";", 2).first.to_s.strip
    return media_type == "text/html" unless source["kind"] == "github_file"

    %w[text/plain application/octet-stream].include?(media_type)
  end

  def approved_parent_repository?(source, sources)
    parent = sources.find { |entry| entry["source_id"] == source["parent_source_id"] }
    return false unless parent && parent["kind"] == "github_repository" && parent["visibility"] == "public"
    return false unless parent["eligibility"] == "approved" && %w[cleared not_applicable].include?(parent["rights"])
    return false unless parent["consent"] == "not_applicable"

    github_file_details(source, parent) != nil
  end

  def github_file_details(source, parent)
    locator = Array(source["locators"]).find { |entry| entry["type"] == "commit_file_lines" }
    return unless locator

    commit = locator["commit"]
    path = locator["path"]
    start_line = locator["start_line"]
    end_line = locator["end_line"]
    return unless commit.is_a?(String) && commit.match?(/\A[0-9a-f]{40}\z/)
    return unless path.is_a?(String) && path.bytesize.between?(1, 1_024)
    return if path.match?(/[\x00-\x1f\x7f\\?#]/)
    return unless path.split("/", -1).none? { |part| part.empty? || [".", ".."].include?(part) }
    return unless start_line.is_a?(Integer) && end_line.is_a?(Integer) && start_line.positive? && end_line >= start_line
    return unless end_line - start_line + 1 <= EpisodeGithubFileSourceService::MAX_LINE_RANGE

    parent_uri = URI.parse(parent.fetch("canonical_url"))
    return unless parent_uri.scheme == "https" && parent_uri.host == "github.com" && parent_uri.userinfo.nil? && parent_uri.query.nil? && parent_uri.fragment.nil?
    return unless parent_uri.path.match?(%r{\A/just3ws/[A-Za-z0-9_.-]+\z})
    return unless parent["source_id"] == "source-#{Digest::SHA256.hexdigest(parent.fetch("canonical_url"))}"
    return unless source["source_id"] == "source-#{Digest::SHA256.hexdigest(source.fetch("canonical_url"))}"

    encoded_path = URI::DEFAULT_PARSER.escape(path, /[^A-Za-z0-9._~\/-]/)
    canonical_url = "#{parent_uri}/blob/#{commit}/#{encoded_path}#L#{start_line}-L#{end_line}"
    return unless source["content_revision"] == commit && source["canonical_url"] == canonical_url && locator["url"] == canonical_url

    { commit: commit, path: path, start_line: start_line, end_line: end_line, canonical_url: canonical_url, repository_path: parent_uri.path }
  rescue URI::InvalidURIError
    nil
  end

  def github_raw_uri(source, catalog)
    parent = catalog.fetch("sources").find { |entry| entry["source_id"] == source["parent_source_id"] }
    details = parent && github_file_details(source, parent)
    return unless details && approved_parent_repository?(source, catalog.fetch("sources"))

    encoded_path = URI::DEFAULT_PARSER.escape(details.fetch(:path), /[^A-Za-z0-9._~\/-]/)
    repository_path = details.fetch(:repository_path)
    URI.parse("https://raw.githubusercontent.com#{repository_path}/#{details.fetch(:commit)}/#{encoded_path}")
  rescue URI::InvalidURIError
    nil
  end

  def extract_code_excerpt(source, catalog, body)
    parent = catalog.fetch("sources").find { |entry| entry["source_id"] == source["parent_source_id"] }
    details = parent && github_file_details(source, parent)
    return unless details && body.bytesize <= MAX_CODE_FILE_BYTES

    contents = body.dup.force_encoding(Encoding::UTF_8)
    return unless contents.valid_encoding? && !contents.include?("\0")

    lines = contents.lines(chomp: true)
    return if lines.empty? || lines.length > MAX_CODE_FILE_LINES || details.fetch(:end_line) > lines.length

    excerpt = lines[(details.fetch(:start_line) - 1)...details.fetch(:end_line)]
    header = [
      "Repository file: #{details.fetch(:path)}",
      "Pinned commit: #{details.fetch(:commit)}",
      "Requested lines: #{details.fetch(:start_line)}-#{details.fetch(:end_line)}",
      "Passage 1:"
    ]
    numbered_lines = excerpt.each_with_index.map do |line, index|
      "L#{details.fetch(:start_line) + index}: #{line}"
    end
    (header + numbered_lines).join("\n")
  end

  def fetch_response(uri)
    http = Net::HTTP.new(uri.host, uri.port, nil)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    http.open_timeout = 5
    http.read_timeout = 10
    request = Net::HTTP::Get.new(uri.request_uri)
    request["Accept"] = "text/html"
    request["Accept-Encoding"] = "identity"
    request["User-Agent"] = "RamblinAimblinSourceReview/1.0"
    response_payload = nil

    http.start do |connection|
      connection.request(request) do |response|
        length = response["content-length"].to_i
        if length.positive? && length > MAX_RESPONSE_BYTES
          response_payload = { status: nil, error_code: "source_response_too_large" }
          next
        end

        body = +""
        response.read_body do |chunk|
          body << chunk
          if body.bytesize > MAX_RESPONSE_BYTES
            response_payload = { status: nil, error_code: "source_response_too_large" }
            break
          end
        end
        response_payload ||= { status: response.code.to_i, content_type: response["content-type"], body: body }
      end
    end
    response_payload || { status: nil, error_code: "source_fetch_failed" }
  end

  def extract_text(html)
    utf8_html = html.dup.force_encoding(Encoding::UTF_8)
    return nil unless utf8_html.valid_encoding?

    document = Nokogiri::HTML5.parse(utf8_html, nil, "UTF-8", max_errors: 10)
    document.css("script, style, noscript, template, nav, footer, form, .transcript-report, .no-print").each(&:remove)
    main = document.at_css("main#main-content") || document.at_css("main") || document.at_css("body")
    return nil unless main

    blocks = main.css("h1, h2, h3, h4, p, blockquote, li, pre").reject do |node|
      node.ancestors.any? { |ancestor| ancestor != main && %w[p blockquote li pre].include?(ancestor.name) }
    end
    headings = []
    passages = []
    blocks.each do |node|
      value = normalized_block_text(node)
      next if value.empty?

      if node.name.match?(/\Ah[1-4]\z/)
        headings[node.name[1].to_i - 1] = value
        headings.slice!(node.name[1].to_i..) if headings.length > node.name[1].to_i
      else
        prefix = headings.compact.last(2).join(" > ")
        passages << [prefix.empty? ? nil : "Section: #{prefix}", value].compact.join("\n")
      end
    end
    passages = [normalized_block_text(main)] if passages.empty?
    text = passages.each_with_index.map { |passage, index| "Passage #{index + 1}:\n#{passage}" }.join("\n\n")
    text.bytesize <= MAX_TEXT_BYTES ? text : nil
  end

  def normalized_block_text(node)
    node.text.gsub(/\u00a0/, " ").lines.map(&:strip).reject(&:empty?).join(" ").gsub(/\s+/, " ").strip
  end

  def evidence_locators(text, content_sha256, source)
    if source["kind"] == "github_file"
      locator = Array(source["locators"]).find { |entry| entry["type"] == "commit_file_lines" }
      return ["lines:#{locator.fetch("start_line")}-#{locator.fetch("end_line")}@commit:#{locator.fetch("commit")}@sha256:#{content_sha256}"]
    end

    passage_numbers = text.scan(/^Passage (\d+):/).flatten
    passage_numbers = ["1"] if passage_numbers.empty? && !text.empty?
    passage_numbers.map do |number|
      "passage:#{number}@sha256:#{content_sha256}"
    end
  end

  def catalog_schema
    @catalog_schema ||= JSONSchemer.schema(JSON.parse(File.read(EpisodePackageContract::SOURCE_CATALOG_SCHEMA_PATH)))
  end

  def result(status, source_id, content_sha256: nil, finding_codes: [], error_code: nil)
    Result.new(status: status, source_id: source_id, content_sha256: content_sha256,
      finding_codes: finding_codes.freeze, error_code: error_code)
  end
end
