# frozen_string_literal: true

require "json"
require "net/http"
require "open3"

# Fetches pre-transcription metadata (title, description) for a YouTube URL or
# local media file, prepopulates distilled Whisper training guidance, and
# generates LLM-suggested tags before transcription starts.
class TranscriptionPreflightService
  YTDLP_BIN = ENV.fetch("YTDLP_BIN", "/opt/homebrew/bin/yt-dlp")
  URL_PATTERN = %r{https?://\S+}i

  def self.preflight(source_url: nil, file_path: nil)
    new.preflight(source_url: source_url, file_path: file_path)
  end

  def self.suggest_from_description(title:, description:)
    new.suggest_from_description(title: title, description: description)
  end

  def preflight(source_url: nil, file_path: nil)
    meta =
      if source_url.present?
        fetch_youtube_metadata(source_url)
      elsif file_path.present? && File.file?(file_path)
        fetch_local_metadata(file_path)
      else
        raise ArgumentError, "Provide a source_url or existing file_path."
      end

    suggestions = suggest_from_description(title: meta[:title], description: meta[:description])
    meta.merge(suggestions)
  end

  def suggest_from_description(title:, description:)
    cleaned_desc = strip_noise(description.to_s)
    llm_result = query_local_llm(title: title.to_s, description: cleaned_desc)
    if llm_result
      llm_result
    else
      {
        training_guidance: fallback_guidance(title: title.to_s, description: cleaned_desc),
        tags: fallback_tags(title: title.to_s, description: cleaned_desc),
        suggestion_source: "deterministic_fallback"
      }
    end
  end

  private

  def fetch_youtube_metadata(url)
    ytdlp = File.executable?(YTDLP_BIN) ? YTDLP_BIN : "yt-dlp"
    stdout, stderr, status = Open3.capture3(ytdlp, "--dump-json", "--no-playlist", "--no-warnings", url.to_s)
    raise "yt-dlp metadata fetch failed: #{stderr.lines.first.to_s.strip}" unless status.success?

    data = JSON.parse(stdout)
    {
      title: data["title"].to_s.strip,
      description: data["description"].to_s.strip,
      duration_seconds: data["duration"]&.to_f
    }
  end

  def fetch_local_metadata(path)
    ffprobe = PipelineConfigService.ffprobe_bin
    stdout, _err, status = Open3.capture3(
      ffprobe, "-v", "quiet", "-print_format", "json", "-show_format", path
    )
    tags = status.success? ? (JSON.parse(stdout).dig("format", "tags") || {}) : {}
    title = tags["title"].presence || File.basename(path, File.extname(path)).tr("_-", " ").strip
    description = tags["comment"].presence || tags["description"].to_s
    {
      title: title,
      description: description,
      duration_seconds: status.success? ? JSON.parse(stdout).dig("format", "duration")&.to_f : nil
    }
  end

  def strip_noise(text)
    text.gsub(URL_PATTERN, "")
        .lines
        .reject { |l| l.strip.empty? }
        .first(25)
        .join("\n")
        .strip
  end

  def query_local_llm(title:, description:)
    endpoint = PipelineConfigService.apfel_chat_url
    return nil if endpoint.blank?

    uri = URI(endpoint)
    prompt_body = <<~PROMPT
      Given this video title and description, return strict JSON with two keys:
      1. "training_guidance": a concise comma-separated Whisper initial-prompt vocabulary list (proper nouns, speaker names, technical/philosophical terms, max 180 words, no URLs).
      2. "tags": an array of 5 to 8 concise topic tags (Title Case strings).

      Title: #{title}
      Description:
      #{description[0, 2000]}
    PROMPT

    req = Net::HTTP::Post.new(uri)
    req["Content-Type"] = "application/json"
    req.body = JSON.generate({
      messages: [
        { role: "system", content: "Return valid JSON only with keys training_guidance and tags." },
        { role: "user", content: prompt_body }
      ],
      temperature: 0.2
    })

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == "https"
    http.open_timeout = 3
    http.read_timeout = 15
    res = http.request(req)
    return nil unless res.is_a?(Net::HTTPSuccess)

    content = JSON.parse(res.body).dig("choices", 0, "message", "content").to_s
    json_match = content.match(/\{.*\}/m)
    return nil unless json_match

    parsed = JSON.parse(json_match[0])
    guidance = parsed["training_guidance"].to_s.strip
    tags = Array(parsed["tags"]).map { |t| t.to_s.strip }.reject(&:empty?).uniq.first(10)
    return nil if guidance.empty? && tags.empty?

    {
      training_guidance: guidance.presence || fallback_guidance(title: title, description: description),
      tags: tags.presence || fallback_tags(title: title, description: description),
      suggestion_source: "local_llm"
    }
  rescue StandardError
    nil
  end

  def fallback_guidance(title:, description:)
    combined = [title, description.lines.first(4).join(" ")].reject(&:empty?).join(". ")
    combined.gsub(/\s+/, " ").strip[0, 400]
  end

  def fallback_tags(title:, description:)
    stop = %w[the and for with that this from into about your have will what when where]
    words = "#{title} #{description[0, 400]}".scan(/[A-Za-z][A-Za-z0-9'-]{3,}/)
    words.reject { |w| stop.include?(w.downcase) }
         .uniq(&:downcase)
         .first(6)
         .map { |w| w[0].upcase + w[1..] }
  end
end
