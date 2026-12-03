# frozen_string_literal: true

require "set"

module Ztranscribe
  class KnownTerm < Record
    self.table_name = "known_terms"

    CATEGORIES = %w[
      word person brand organization place product title event jargon
      acronym abbreviation foreign slang filler number
    ].freeze

    def self.known_forms
      forms = Set.new
      select(:canonical, :aliases).find_each do |term|
        forms << term.canonical.downcase
        Array(term.aliases).each { |a| forms << a.to_s.downcase }
      end
      forms
    end

    def self.learn(canonical:, category: "jargon", heard: nil, source: "confirmed", tags: [])
      term = find_or_initialize_by(canonical: canonical)
      aliases = Array(term.aliases).dup
      aliases << heard if heard.present? && !heard.casecmp?(canonical) && !aliases.include?(heard)
      merged_tags = (Array(term.tags) + Array(tags)).compact.map(&:to_s).reject(&:empty?).uniq
      term.assign_attributes(category: category, aliases: aliases, source: source, tags: merged_tags)
      term.save!
      term
    end
  end
end
