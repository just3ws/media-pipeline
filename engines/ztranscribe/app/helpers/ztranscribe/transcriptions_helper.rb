# frozen_string_literal: true

module Ztranscribe
  module TranscriptionsHelper
    def highlight_terms(text, terms)
      safe = ERB::Util.html_escape(text.to_s)
      terms = Array(terms).map(&:to_s).reject(&:empty?).uniq
      return safe if terms.empty?

      pattern = Regexp.union(terms.map { |t| /\b#{Regexp.escape(ERB::Util.html_escape(t))}\b/i })
      safe.gsub(pattern) { |m| "<mark>#{m}</mark>" }.html_safe
    end

    def suggested_category(doubt)
      return "number" if doubt.heard.match?(/\A[\d.,:%$+-]+\z/)
      return "acronym" if doubt.heard == doubt.heard.upcase && doubt.heard.match?(/[A-Z]/)

      doubt.signal == "UNKNOWN_ENTITY" ? "person" : "jargon"
    end
  end
end
