class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :attach_ahoy_otel_context
  around_action :with_panoramic_http_pillar, unless: -> { request.get? || request.head? }
  after_action :track_cockpit_page_view

  private

  def with_panoramic_http_pillar(&action)
    flow_meta = PanoramicFlowPillar.flow_for_route(controller_path, action_name)
    uri = "http://#{request.request_method}/#{controller_path}/#{action_name}"
    PanoramicFlowPillar.with_pillar(
      surface: "http",
      boundary_uri: uri,
      flow_id: flow_meta&.dig(:flow_id),
      actor_kind: "operator",
      trigger: "#{controller_path}##{action_name}",
      success_predicate: ->(_result) { response.status < 400 },
      &action
    )
  end

  def attach_ahoy_otel_context
    return unless defined?(OpenTelemetry)

    span = OpenTelemetry::Trace.current_span
    return unless span&.context&.valid?
    return unless respond_to?(:ahoy) && ahoy

    attrs = {}
    attrs["ahoy.visit_token"] = ahoy.visit_token.to_s if ahoy.visit_token.present?
    attrs["ahoy.visitor_token"] = ahoy.visitor_token.to_s if ahoy.visitor_token.present?
    span.add_attributes(attrs) if attrs.any?
  rescue StandardError
    nil
  end

  def track_cockpit_page_view
    return unless request.get? && response.successful?

    surface = {
      "/" => "dashboard",
      "/media_assets" => "media_assets",
      "/panoramic" => "panoramic",
      "/admin/operations" => "operations"
    }[request.path]
    return unless surface

    ahoy.track("cockpit.page_view", surface: surface)
  end
end
