# frozen_string_literal: true

# Emits Solid Queue golden-signal spans to the zdots OpenTelemetry Collector.
# Provides queue latency, job duration percentiles, and exception telemetry.
module SolidQueueOtel
  module_function

  def record_perform(tracer, *)
    emit_span(tracer, ActiveSupport::Notifications::Event.new(*))
  rescue StandardError => e
    Rails.logger.warn "[SolidQueueOTel] Span emission failed (job unaffected): #{e.class}: #{e.message}"
  end

  def emit_span(tracer, event)
    tracer.in_span("solid_queue.perform", attributes: span_attributes(event)) do |span|
      record_exception(span, event.payload[:exception_object])
      record_queue_wait(span, event, event.payload[:job])
    end
  end

  def span_attributes(event)
    job_fields(event.payload[:job]).merge(outcome_fields(event, event.payload[:exception_object]))
  end

  def job_fields(job)
    { "app.job.class" => job.class.name, "app.job.queue" => job.queue_name }
  end

  def outcome_fields(event, exception)
    { "app.job.duration_ms" => event.duration.round(2), "app.job.outcome" => exception ? "error" : "success" }
  end

  def record_exception(span, exception)
    return unless exception

    span.status = OpenTelemetry::Trace::Status.error(exception.message)
    span.record_exception(exception)
  end

  def record_queue_wait(span, event, job)
    return unless job.enqueued_at

    wait_ms = ((event.time - job.enqueued_at.to_f) * 1000).round(2)
    span.set_attribute("app.job.queue_wait_ms", wait_ms)
  end
end

Rails.application.config.after_initialize do
  next if ENV["SKIP_OTEL"]

  tracer = OpenTelemetry.tracer_provider.tracer("solid_queue")
  ActiveSupport::Notifications.subscribe("perform.active_job") do |*args|
    SolidQueueOtel.record_perform(tracer, *args)
  end
end
