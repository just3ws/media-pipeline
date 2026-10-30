# frozen_string_literal: true

class VideoTitleGenerator
  MAX_TITLE_LENGTH = 100

  def self.generate(series_name:, recorded_at:, topic: nil, hook: nil)
    subject = topic.presence || hook.to_s.strip
    date = recorded_at.strftime("%b %-d, %Y")
    suffix = " | #{series_name.to_s.strip} | #{date}"
    subject_limit = MAX_TITLE_LENGTH - suffix.length
    subject = subject.to_s.gsub(/\s+/, " ").strip
    raise ArgumentError, "Series and date leave no room for a distinct title topic" if subject_limit <= 0

    if subject.length > subject_limit
      clipped_words = []
      subject.split.each do |word|
        candidate = (clipped_words + [word]).join(" ")
        break if candidate.length > subject_limit

        clipped_words << word
      end
      subject = clipped_words.join(" ")
      subject = "Topic"[0, subject_limit] if subject.blank?
    end

    "#{subject}#{suffix}"
  end

  def self.review_title(series_name:, recorded_at:)
    generate(series_name: series_name, recorded_at: recorded_at, topic: "Title review required")
  end

  def self.generated_title?(title, series_name:)
    escaped_series = Regexp.escape(series_name.to_s.strip)
    title.to_s.match?(/\A#{escaped_series} \(\d{4}-\d{2}-\d{2}(?: [0-9:]+)?\):/) ||
      title.to_s.include?(" | #{series_name.to_s.strip} | ")
  end

  def self.canonical_title?(title, series_name:)
    escaped_series = Regexp.escape(series_name.to_s.strip)
    title.to_s.match?(/\A.+ \| #{escaped_series} \| [A-Z][a-z]{2} \d{1,2}, \d{4}\z/)
  end
end
