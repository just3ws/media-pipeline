# frozen_string_literal: true

require "json"
require "open3"

module Ztranscribe
  # ponytail: synchronous shell to ai-query; fine for a single-operator local app.
  # Move to the jobs queue if this ever serves more than one user.
  class DoubtTriage
    ZDOTDIR = ENV["ZDOTDIR"] || File.expand_path("~/.config/zsh")
    AIQ = File.join(ZDOTDIR, "bin", "ai-query")
    ENV_FOR_AIQ = { "PATH" => "#{ZDOTDIR}/bin:/opt/homebrew/bin:/usr/bin:/bin", "ZDOTDIR" => ZDOTDIR }.freeze
    CATEGORIES = KnownTerm::CATEGORIES

    Suggestion = Struct.new(:heard, :verdict, :canonical, :category, :confidence, keyword_init: true) do
      def fix? = verdict == "fix"
      def keep? = verdict == "keep"
      def high? = confidence == "high"
      def numeric? = heard.match?(/\A[\d.,:%$+\-\s]+\z/)

      def effective_category
        (category == "number" && !numeric?) ? "jargon" : category
      end

      def auto?
        return false unless high?
        return false if numeric?

        (fix? && !canonical.empty? && !canonical.casecmp?(heard)) || keep?
      end
    end

    def initialize(source, doubts)
      @source = source
      @doubts = Array(doubts)
    end

    def analyze
      return [] if @doubts.empty?

      out, status = Open3.capture2(ENV_FOR_AIQ, AIQ, prompt, stdin_data: terms_block)
      status.success? ? parse(out) : []
    rescue StandardError
      []
    end

    private

    def context_line
      snap = @source.source_snapshot || {}
      chan = (snap["channel"] || snap["uploader"]).to_s
      [@source.title.to_s, (chan.empty? ? nil : "channel: #{chan}")].compact.join(" - ")
    end

    def prompt
      <<~TASK
        You are fixing speech-to-text errors in a video transcript.
        VIDEO: #{context_line}

        Each input line is a word the transcriber was UNSURE of, with its surrounding
        context. Using the video's topic as your guide, classify each word:
          - "fix":    a clear mis-hearing of a real name/term - give the correct spelling
          - "keep":   already correct (a real word, name, or number) - canonical = unchanged
          - "unsure": you genuinely cannot tell - leave it for a human

        Reply with ONLY a JSON array, one object per input line, in the same order:
        [{"heard":"<exact word>","verdict":"fix|keep|unsure","canonical":"<spelling>","category":"#{CATEGORIES.join('|')}","confidence":"high|medium|low"}]
      TASK
    end

    def terms_block
      @doubts.first(40).each_with_index.map do |d, i|
        ctx = d.context.to_s.gsub(/\s+/, " ").strip[0, 160]
        %(#{i + 1}. "#{d.heard}" - context: "#{ctx}")
      end.join("\n")
    end

    def parse(out)
      json = out[/\[.*\]/m] or return []
      Array(JSON.parse(json)).filter_map do |h|
        heard = h["heard"].to_s
        next if heard.empty?

        Suggestion.new(
          heard: heard,
          verdict: h["verdict"].to_s,
          canonical: h["canonical"].to_s,
          category: CATEGORIES.include?(h["category"]) ? h["category"] : "jargon",
          confidence: h["confidence"].to_s
        )
      end
    rescue JSON::ParserError
      []
    end
  end
end
