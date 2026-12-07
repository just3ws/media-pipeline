# frozen_string_literal: true

# Enriches the active OpenTelemetry job span (created by
# OpenTelemetry::Instrumentation::ActiveJob) with Solid Queue queue-wait
# latency and job metadata instead of opening a post-hoc orphan span.
module SolidQueueOtel
  module_function

  def enrich_current_span(job)
    span = OpenTelemetry::Trace.current_span
    return unless span&.context&.valid?

    span.set_attribute("app.job.class", job.class.name)
    span.set_attribute("app.job.queue", job.queue_name)
    if job.enqueued_at
      wait_ms = ((Time.now.to_f - job.enqueued_at.to_f) * 1000).round(2)
      span.set_attribute("app.job.queue_wait_ms", wait_ms)
    end
  rescue StandardError => e
    Rails.logger.warn "[SolidQueueOTel] Span enrichment failed (job unaffected): #{e.class}: #{e.message}"
  end
end

Rails.application.config.after_initialize do
  next if ENV["SKIP_OTEL"] || Rails.env.test?

  ActiveSupport.on_load(:active_job) do
    before_perform do |job|
      SolidQueueOtel.enrich_current_span(job)
    end
  end
end
