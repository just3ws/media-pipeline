# frozen_string_literal: true

require "open3"

module Internal
  class DocsController < ApplicationController
    layout false

    AUDIT_DIR = Rails.root.join("docs/audit").freeze
    DIAGRAM_SRC_DIR = Rails.root.join("docs/diagrams/src").freeze
    DIAGRAM_SVG_DIR = Rails.root.join("docs/diagrams/rendered").freeze
    MAN_DIR = Rails.root.join("docs/man").freeze
    SAFE_SLUG = /\A[a-zA-Z0-9._-]+\z/

    content_security_policy do |policy|
      policy.default_src :self
      policy.img_src :self, :data
      policy.style_src :self, :unsafe_inline
      policy.script_src :self, :unsafe_inline
      policy.frame_src :self
      policy.object_src :none
    end

    def index
      @chapters = list_basenames(AUDIT_DIR, ".md")
      @diagrams = list_basenames(DIAGRAM_SVG_DIR, ".svg")
      @man_pages = list_basenames(MAN_DIR, ".1")
      @has_pandoc_bundle = Rails.root.join("public/docs/system-audit.html").file?
      @has_yard_portal = Rails.root.join("public/docs/yard/index.html").file?
      @active_tab = %w[overview journeys panoramic otel proofs telemetry cascades security ponytail graphql nist].include?(params[:tab]) ? params[:tab] : "overview"
      @ledger = load_json_file(Rails.root.join("docs/proofs/conformance_ledger.json"))
      @certificate = load_json_file(Rails.root.join("docs/proofs/proof_certificate.json"))
      @nist = NistComplianceService.evaluate
      @smt_sources = load_smt_sources if @active_tab == "proofs"
      @pg_telemetry = load_pg_telemetry if @active_tab == "telemetry"
      @ponytail_items = load_ponytail_ledger if @active_tab == "ponytail"
      @graphql_sdl = load_graphql_sdl if @active_tab == "graphql"
      @live_schema_sha = Digest::SHA256.file(Rails.root.join("db/schema.rb")).hexdigest
      @schema_in_sync = @ledger && @ledger["schema_sha256"] == @live_schema_sha
    end

    def chapter
      @name = validated_slug(params[:name])
      path = safe_file_path(AUDIT_DIR, "#{@name}.md")
      return head :not_found unless path

      @chapters = list_basenames(AUDIT_DIR, ".md")
      @html_body = render_markdown_to_html(path)
    end

    def diagram
      @name = validated_slug(params[:name])
      svg_path = safe_file_path(DIAGRAM_SVG_DIR, "#{@name}.svg")
      return head :not_found unless svg_path

      @diagrams = list_basenames(DIAGRAM_SVG_DIR, ".svg")
      @source_ext, @source_text = load_diagram_source(@name)
    end

    def diagram_svg
      matched = list_basenames(DIAGRAM_SVG_DIR, ".svg").find { |entry| entry == params[:name].to_s }
      return head :not_found unless matched

      send_data DIAGRAM_SVG_DIR.join("#{matched}.svg").binread, type: "image/svg+xml", disposition: "inline"
    end

    def man_page
      @page = validated_slug(params[:page])
      path = safe_file_path(MAN_DIR, "#{@page}.1")
      return head :not_found unless path

      @man_pages = list_basenames(MAN_DIR, ".1")
      @html_body = render_mandoc_to_html(path)
    end

    private

    def validated_slug(raw)
      slug = raw.to_s
      slug.match?(SAFE_SLUG) ? slug : nil
    end

    def safe_file_path(base_dir, filename)
      return nil unless filename.present? && !filename.start_with?(".")

      candidate = base_dir.join(filename).expand_path
      root = base_dir.expand_path.to_s
      return nil unless candidate.to_s.start_with?("#{root}/") && candidate.file?

      candidate
    end

    def list_basenames(dir, ext)
      return [] unless dir.directory?

      Dir.children(dir)
        .select { |entry| entry.end_with?(ext) }
        .map { |entry| File.basename(entry, ext) }
        .sort
    end

    def load_diagram_source(name)
      candidates = [
        [DIAGRAM_SRC_DIR, name],
        [DIAGRAM_SRC_DIR.join("cascades"), "#{name.sub(/\Acascade-/, "")}-callbacks"],
        [DIAGRAM_SRC_DIR.join("journeys"), name.sub(/\Ajourney-/, "").tr("-", "_")]
      ]
      candidates.each do |dir, stem|
        %w[d2 mmd dot].each do |ext|
          path = safe_file_path(dir, "#{stem}.#{ext}")
          return [ext, path.read] if path
        end
      end
      [nil, nil]
    end

    def render_markdown_to_html(path)
      stdout, _stderr, status = Open3.capture3("pandoc", "--from=gfm", "--to=html5", "--wrap=none", path.to_s)
      return stdout if status.success?

      "<pre>#{ERB::Util.html_escape(path.read)}</pre>"
    rescue Errno::ENOENT
      "<pre>#{ERB::Util.html_escape(path.read)}</pre>"
    end

    def render_mandoc_to_html(path)
      stdout, _stderr, status = Open3.capture3("/usr/bin/mandoc", "-Thtml", "-Ofragment", path.to_s)
      return stdout if status.success?

      "<pre>#{ERB::Util.html_escape(path.read)}</pre>"
    rescue Errno::ENOENT
      "<pre>#{ERB::Util.html_escape(path.read)}</pre>"
    end

    def load_json_file(path)
      return nil unless path.file?

      JSON.parse(path.read)
    rescue JSON::ParserError
      nil
    end

    def load_smt_sources
      dir = Rails.root.join("docs/proofs")
      return {} unless dir.directory?

      Dir.children(dir).select { |f| f.end_with?(".smt2") }.sort.each_with_object({}) do |file, memo|
        memo[file] = dir.join(file).read
      end
    end

    def load_pg_telemetry
      conn = ActiveRecord::Base.connection
      tables = conn.select_all("SELECT relname, seq_scan, idx_scan, n_live_tup, n_dead_tup FROM pg_stat_user_tables ORDER BY seq_scan DESC LIMIT 12").to_a
      unused = conn.select_all("SELECT relname, indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) AS sz FROM pg_stat_user_indexes WHERE idx_scan = 0 ORDER BY pg_relation_size(indexrelid) DESC LIMIT 12").to_a
      { tables: tables, unused_indexes: unused }
    rescue StandardError
      { tables: [], unused_indexes: [] }
    end

    def load_ponytail_ledger
      stdout, _, status = Open3.capture3("git", "-C", Rails.root.to_s, "grep", "-n", "ponytail:", "--", "app/", "lib/", "bin/", "config/")
      return [] unless status.success?

      stdout.lines.map do |line|
        file, lineno, text = line.split(":", 3)
        { file: file, line: lineno, text: text.to_s.strip }
      end
    rescue Errno::ENOENT
      []
    end

    def load_graphql_sdl
      path = Rails.root.join("docs/schema.graphql")
      path.file? ? path.read : MediaPipelineSchema.to_definition
    end
  end
end
