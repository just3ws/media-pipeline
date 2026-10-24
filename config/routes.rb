Rails.application.routes.draw do
  mount MissionControl::Jobs::Engine, at: "/jobs"

  # Real-time Telemetry & SSE Stream
  get "live/stream" => "live_stream#stream"
  get "api/status" => "api#status"

  # Operations Control Deck
  post "operations/scan" => "operations#scan"
  post "operations/sync_targets" => "operations#sync_targets"

  get "up" => "rails/health#show", as: :rails_health_check
  root "dashboard#index"
end
