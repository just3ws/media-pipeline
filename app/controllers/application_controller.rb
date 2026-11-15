class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  after_action :track_cockpit_page_view

  private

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
