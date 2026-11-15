# frozen_string_literal: true

class Ahoy::Store < Ahoy::DatabaseStore
  EVENT_PROPERTIES = {
    "cockpit.page_view" => {
      "surface" => %w[dashboard media_assets panoramic operations]
    },
    "cockpit.tab_selected" => {
      "tab" => %w[queue teleprompter status audit live workshop analytics reports map bpmn architecture]
    }
  }.freeze

  def track_event(data)
    allowed_properties = EVENT_PROPERTIES[data[:name]]
    return unless allowed_properties

    properties = data[:properties].to_h
    data[:properties] = allowed_properties.each_with_object({}) do |(key, values), safe_properties|
      value = properties[key] || properties[key.to_sym]
      safe_properties[key] = value.to_s if values.include?(value.to_s)
    end
    return unless data[:properties].size == allowed_properties.size

    span = OpenTelemetry::Trace.current_span
    if span&.context&.valid?
      data[:properties] ||= {}
      data[:properties][:trace_id] = span.context.hex_trace_id
      data[:properties][:span_id] = span.context.hex_span_id
    end
    super(data)
  end

  def track_visit(data)
    # Store only the normalized, low-cardinality cockpit path. Query strings
    # and asset identifiers do not belong in analytics records.
    data[:landing_page] = request.path
    super(data)
  end
end

# Ahoy.js sends only allowlisted UI events; Rails creates and owns visits.
Ahoy.api = true
Ahoy.server_side_visits = true
Ahoy.geocode = false
Ahoy.exclude_method = lambda do |_controller, request|
  safe_cockpit_path = %w[/ /media_assets /panoramic /admin/operations].include?(request.path)
  safe_event_api = request.post? && request.path == "/ahoy/events"
  !safe_cockpit_path && !safe_event_api
end

Rails.application.config.after_initialize do
  Ahoy.logger = nil
end
