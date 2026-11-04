# frozen_string_literal: true

require "json"
require "fileutils"
require "securerandom"
require "time"
require "uri"

class YoutubeRequestLoggerService
  class << self
    def log_file
      PipelineConfigService.youtube_request_log
    end

    def log_request(method:, url:, operation:, status_code: nil, duration_ms: 0.0, quota_cost: 0,
                    request_body_size: nil, response_body_size: nil, request_summary: nil,
                    response_summary: nil, params: nil, headers: nil, error: nil, caller_trace: nil)
      uri = URI(url.to_s) rescue nil
      endpoint = uri ? uri.path : url.to_s.split("?").first
      sanitized_url = sanitize_url(url.to_s)
      extracted_params = params || extract_params(uri)
      sanitized_headers = sanitize_headers(headers)
      caller_str = caller_trace || extract_caller

      entry = {
        "id" => SecureRandom.uuid,
        "timestamp" => Time.now.utc.iso8601,
        "operation" => operation.to_s,
        "method" => method.to_s.upcase,
        "endpoint" => endpoint,
        "url" => sanitized_url,
        "params" => extracted_params,
        "headers" => sanitized_headers,
        "status_code" => status_code&.to_i,
        "duration_ms" => duration_ms.to_f.round(1),
        "quota_cost" => quota_cost.to_i,
        "request_size_bytes" => request_body_size&.to_i,
        "response_size_bytes" => response_body_size&.to_i,
        "request_summary" => request_summary,
        "response_summary" => response_summary,
        "error" => error,
        "caller" => caller_str
      }.compact

      append_entry(entry)
      record_telemetry(entry)

      entry
    rescue StandardError => e
      Rails.logger.warn("[YoutubeRequestLoggerService] Failed to log request: #{e.message}") if defined?(Rails)
      nil
    end

    def read_entries(limit: 50, days: nil, operation: nil, error_only: false)
      limit = limit.to_i
      return [] unless limit.positive?

      target_file = log_file
      return [] unless File.exist?(target_file)

      cutoff = days ? (Time.now.utc - days.to_i.days).iso8601 : nil
      entries = []

      each_line_reverse(target_file) do |line|
        next if line.strip.empty?

        parsed = JSON.parse(line) rescue nil
        next unless parsed.is_a?(Hash)

        timestamp = parsed["timestamp"]
        next if cutoff && timestamp && timestamp < cutoff
        next if operation.present? && parsed["operation"] != operation.to_s
        if error_only
          status = parsed["status_code"].to_i
          has_error = parsed["error"].present? || status >= 400 || status.zero?
          next unless has_error
        end

        entries << parsed
        break if entries.length >= limit
      end

      entries
    rescue StandardError => e
      Rails.logger.warn("[YoutubeRequestLoggerService] Failed to read entries: #{e.message}") if defined?(Rails)
      []
    end

    def summary(days: 7)
      target_file = log_file
      default_summary = {
        "days" => days.to_i,
        "total_requests" => 0,
        "total_quota_spent" => 0,
        "success_count" => 0,
        "error_count" => 0,
        "success_rate_percent" => 100.0,
        "avg_duration_ms" => 0.0,
        "max_duration_ms" => 0.0,
        "by_operation" => {},
        "by_status_code" => {},
        "daily_usage" => {},
        "optimization_insights" => []
      }

      return default_summary unless File.exist?(target_file)

      cutoff = (Time.now.utc - days.to_i.days).iso8601
      total_requests = 0
      total_quota = 0
      total_duration = 0.0
      max_duration = 0.0
      success_count = 0
      error_count = 0
      by_op = Hash.new { |h, k| h[k] = { "count" => 0, "quota" => 0, "total_ms" => 0.0, "errors" => 0 } }
      by_status = Hash.new(0)
      daily = Hash.new { |h, k| h[k] = { "requests" => 0, "quota" => 0, "errors" => 0 } }
      video_queries = Hash.new { |h, k| h[k] = [] }

      each_line_reverse(target_file) do |line|
        next if line.strip.empty?

        entry = JSON.parse(line) rescue nil
        next unless entry.is_a?(Hash)

        ts = entry["timestamp"]
        break if cutoff && ts && ts < cutoff

        total_requests += 1
        quota = entry["quota_cost"].to_i
        total_quota += quota
        duration = entry["duration_ms"].to_f
        total_duration += duration
        max_duration = duration if duration > max_duration

        status = entry["status_code"].to_i
        is_error = entry["error"].present? || status >= 400 || status.zero?

        if is_error
          error_count += 1
        else
          success_count += 1
        end

        op = entry["operation"] || "unknown"
        by_op[op]["count"] += 1
        by_op[op]["quota"] += quota
        by_op[op]["total_ms"] += duration
        by_op[op]["errors"] += 1 if is_error

        status_key = status.zero? ? "network_error" : status.to_s
        by_status[status_key] += 1

        day_key = ts ? ts[0..9] : "unknown"
        daily[day_key]["requests"] += 1
        daily[day_key]["quota"] += quota
        daily[day_key]["errors"] += 1 if is_error

        # Track video query repetition for optimization detection
        if op == "get_video" && entry.dig("params", "id").present? && ts
          vid_id = entry.dig("params", "id")
          video_queries[vid_id] << ts
        end
      end

      return default_summary if total_requests.zero?

      by_op_summary = {}
      by_op.each do |k, v|
        by_op_summary[k] = {
          "count" => v["count"],
          "quota" => v["quota"],
          "avg_duration_ms" => (v["total_ms"] / [v["count"], 1].max).round(1),
          "errors" => v["errors"]
        }
      end

      insights = generate_optimization_insights(
        total_requests: total_requests,
        total_quota: total_quota,
        by_op: by_op_summary,
        by_status: by_status,
        video_queries: video_queries,
        days: days
      )

      {
        "days" => days.to_i,
        "total_requests" => total_requests,
        "total_quota_spent" => total_quota,
        "success_count" => success_count,
        "error_count" => error_count,
        "success_rate_percent" => ((success_count.to_f / total_requests) * 100.0).round(1),
        "avg_duration_ms" => (total_duration / total_requests).round(1),
        "max_duration_ms" => max_duration.round(1),
        "by_operation" => by_op_summary,
        "by_status_code" => by_status,
        "daily_usage" => daily,
        "optimization_insights" => insights
      }
    end

    def clear_log!
      target_file = log_file
      return false unless File.exist?(target_file)

      File.truncate(target_file, 0)
      true
    end

    private

    def append_entry(entry)
      target_file = log_file
      FileUtils.mkdir_p(File.dirname(target_file))

      File.open(target_file, "a") do |f|
        f.flock(File::LOCK_EX)
        entry["timestamp"] = Time.now.utc.iso8601
        f.puts(JSON.generate(entry))
      ensure
        f.flock(File::LOCK_UN) rescue nil
      end
    end

    def each_line_reverse(path, chunk_size: 64 * 1024)
      File.open(path, "rb") do |file|
        position = file.size
        buffer = +""

        while position.positive?
          length = [chunk_size, position].min
          position -= length
          file.seek(position)
          buffer = file.read(length) + buffer
          lines = buffer.split("\n")
          buffer = lines.shift || ""
          lines.reverse_each { |line| yield line }
        end

        yield buffer unless buffer.empty?
      end
    end

    def record_telemetry(entry)
      if defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger
        Rails.logger.info(
          "[YouTube API] #{entry['method']} #{entry['operation']} -> " \
          "HTTP #{entry['status_code'] || 'ERR'} (#{entry['duration_ms']}ms, #{entry['quota_cost']} units)"
        )
      end

      return unless defined?(OpenTelemetry::Trace)

      current_span = OpenTelemetry::Trace.current_span rescue nil
      return unless current_span&.recording?

      current_span.add_event(
        "youtube.api_request",
        attributes: {
          "youtube.operation" => entry["operation"].to_s,
          "youtube.quota_cost" => entry["quota_cost"].to_i,
          "http.status_code" => entry["status_code"].to_i,
          "http.method" => entry["method"].to_s,
          "duration_ms" => entry["duration_ms"].to_f
        }
      )
    rescue StandardError => e
      Rails.logger.warn("[YoutubeRequestLoggerService] Telemetry trace failed: #{e.message}") if defined?(Rails)
    end

    def sanitize_url(raw_url)
      uri = URI(raw_url) rescue nil
      return raw_url unless uri

      if uri.query
        params = URI.decode_www_form(uri.query).to_h
        params.transform_values! do |v|
          v.to_s.length > 50 ? "#{v[0..6]}...[REDACTED]" : v
        end
        params.delete("key")
        params.delete("access_token")
        uri.query = URI.encode_www_form(params)
      end
      uri.to_s
    end

    def extract_params(uri)
      return {} unless uri&.query

      params = URI.decode_www_form(uri.query).to_h
      params.delete("key")
      params.delete("access_token")
      params
    rescue StandardError
      {}
    end

    def sanitize_headers(headers)
      return nil if headers.blank?

      sanitized = {}
      headers.each do |k, v|
        key_str = k.to_s
        if key_str.casecmp("authorization").zero?
          sanitized[key_str] = "Bearer [REDACTED]"
        else
          sanitized[key_str] = v.to_s
        end
      end
      sanitized
    end

    def extract_caller
      locations = caller_locations(2, 15) || []
      app_loc = locations.find do |loc|
        p = loc.path.to_s
        p.include?("/app/") || p.include?("/bin/")
      end
      return nil unless app_loc

      "#{File.basename(app_loc.path)}:#{app_loc.lineno} in `#{app_loc.label}`"
    end

    def generate_optimization_insights(total_requests:, total_quota:, by_op:, by_status:, video_queries:, days:)
      insights = []

      # 1. Redundant Video Queries Pattern
      redundant_vids = video_queries.select do |_id, timestamps|
        timestamps.size >= 3 && has_close_calls?(timestamps, 300)
      end

      if redundant_vids.any?
        sample_ids = redundant_vids.keys.first(3).join(", ")
        insights << {
          "level" => "tip",
          "title" => "Redundant Metadata Reads Detected",
          "message" => "Found repeated get_video calls for IDs (#{sample_ids}) within 5-minute windows. " \
                       "Consider short-term memoization in MediaAsset#sync_to_youtube! to save read quota."
        }
      end

      # 2. Upload Latency & Throughput Pattern
      if by_op["upload_video_chunk"]
        chunk_stats = by_op["upload_video_chunk"]
        avg_ms = chunk_stats["avg_duration_ms"]
        if avg_ms > 15_000
          insights << {
            "level" => "warning",
            "title" => "High Video Upload Latency",
            "message" => "Video chunk upload latency averages #{(avg_ms / 1000.0).round(1)}s. " \
                         "Check uplink bandwidth or verify whether resumable chunk sizes should be tuned."
          }
        elsif avg_ms < 5_000 && chunk_stats["count"] >= 3
          insights << {
            "level" => "info",
            "title" => "Optimal Upload Throughput",
            "message" => "Video chunk upload latency is fast (#{(avg_ms / 1000.0).round(1)}s avg across #{chunk_stats['count']} uploads)."
          }
        end
      end

      # 3. Quota Exhaustion / 403 Errors Pattern
      quota_errors = by_status["403"].to_i
      if quota_errors.positive?
        insights << {
          "level" => "alert",
          "title" => "Quota Exhaustion Events (HTTP 403)",
          "message" => "Detected #{quota_errors} quota-blocked requests. YoutubeQuotaService cooldown preserved " \
                       "system stability until the 02:00 CT reset window."
        }
      end

      # 4. Heavyweight Quota Operations
      if total_quota.positive?
        by_op.each do |op_name, data|
          ratio = (data["quota"].to_f / total_quota) * 100.0
          if ratio >= 70.0 && total_quota >= 7000
            insights << {
              "level" => "info",
              "title" => "Dominant Quota Consumer: #{op_name}",
              "message" => "#{op_name} accounts for #{ratio.round(1)}% of all quota consumed (#{data['quota']}/#{total_quota} units)."
            }
          end
        end
      end

      # 5. Token Refresh Frequency
      refresh_count = by_op.dig("refresh_token", "count").to_i
      if refresh_count > 20 && total_requests.positive? && (refresh_count.to_f / total_requests) > 0.4
        insights << {
          "level" => "tip",
          "title" => "High OAuth2 Token Refresh Frequency",
          "message" => "Detected #{refresh_count} token refreshes out of #{total_requests} requests. " \
                       "Verify that the cached access token lifetime is respected across worker jobs."
        }
      end

      insights
    end

    def has_close_calls?(iso_timestamps, max_seconds_gap)
      times = iso_timestamps.map { |t| Time.parse(t) rescue nil }.compact.sort
      return false if times.size < 2

      times.each_cons(2).any? { |t1, t2| (t2 - t1).abs <= max_seconds_gap }
    end
  end
end
