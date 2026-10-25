# frozen_string_literal: true

class Ahoy::Store < Ahoy::DatabaseStore
  def track_event(data)
    span = OpenTelemetry::Trace.current_span
    if span&.context&.valid?
      data[:properties] ||= {}
      data[:properties][:trace_id] = span.context.hex_trace_id
      data[:properties][:span_id] = span.context.hex_span_id
    end
    super(data)
  end

  def track_visit(data)
    span = OpenTelemetry::Trace.current_span
    if span&.context&.valid?
      data[:landing_page] = request.original_url
    end
    super(data)
  end
end

Ahoy.api = true
Ahoy.server_side_visits = :when_needed
Ahoy.geocode = false

Rails.application.config.after_initialize do
  Ahoy.logger = nil
end
