# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  around_perform do |job, block|
    start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status = "completed"
    error = nil
    begin
      PanoramicTrailService.with_job_context(job, &block)
    rescue StandardError => e
      status = "failed"
      error = "#{e.class}: #{e.message.to_s.gsub(/\s+/, ' ').slice(0, 120)}"
      raise
    ensure
      duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time) * 1000.0).round(2)
      span = OpenTelemetry::Trace.current_span
      trace_id = span&.context&.valid? ? span.context.hex_trace_id : nil
      span_id = span&.context&.valid? ? span.context.hex_span_id : nil

      fields = [
        "type:job",
        "time:#{Time.now.utc.iso8601}",
        "job:#{job.class.name}",
        "job_id:#{job.job_id}",
        "queue:#{job.queue_name}",
        "status:#{status}",
        "duration_ms:#{duration_ms}"
      ]
      fields << "args:#{job.arguments.to_json}" if job.arguments.present?
      fields << "error:#{error}" if error
      fields << "trace_id:#{trace_id}" if trace_id
      fields << "span_id:#{span_id}" if span_id

      Rails.logger.info fields.join("\t")
    end
  end
end
