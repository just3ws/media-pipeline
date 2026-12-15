# frozen_string_literal: true

require "json"

# Lightweight runtime Tombstone gate for suspected dead code paths.
# Plant `Tombstone.hit(:legacy_path, reason: "...", remove_after: "2027-01-15")`
# in suspect code. Hits append to log/tombstones.jsonl and emit an OTel span event.
# Zero hits past remove_after confirms safe deletion.
module Tombstone
  LOG_PATH = Rails.root.join("log/tombstones.jsonl")

  module_function

  def hit(slug, reason: nil, remove_after: nil, context: {}, log_path: LOG_PATH)
    entry = {
      timestamp: Time.now.utc.iso8601,
      slug: slug.to_s,
      reason: reason,
      remove_after: remove_after,
      caller: caller_locations(1, 1)&.first&.to_s,
      trace_id: current_trace_id,
      context: context
    }.compact

    record_otel_event(entry)
    FileUtils.mkdir_p(File.dirname(log_path))
    File.open(log_path, "a") { |f| f.puts(JSON.generate(entry)) }
    entry
  rescue StandardError
    nil
  end

  def ledger(log_path: LOG_PATH)
    return {} unless File.file?(log_path)

    counts = Hash.new { |h, k| h[k] = { "hits" => 0, "last_seen_at" => nil, "remove_after" => nil } }
    File.foreach(log_path) do |line|
      parsed = JSON.parse(line)
      row = counts[parsed["slug"]]
      row["hits"] += 1
      row["last_seen_at"] = parsed["timestamp"]
      row["remove_after"] ||= parsed["remove_after"]
    rescue JSON::ParserError
      next
    end
    counts
  end

  def current_trace_id
    return nil unless defined?(OpenTelemetry::Trace)

    span = OpenTelemetry::Trace.current_span
    span&.context&.valid? ? span.context.hex_trace_id : nil
  end

  def record_otel_event(entry)
    return unless defined?(OpenTelemetry::Trace)

    span = OpenTelemetry::Trace.current_span
    return unless span&.context&.valid?

    span.add_event("tombstone.hit", attributes: { "tombstone.slug" => entry[:slug] })
  end
end
