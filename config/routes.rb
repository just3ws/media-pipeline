Rails.application.routes.draw do
  mount MissionControl::Jobs::Engine, at: "/jobs"

  # Real-time Telemetry & SSE Stream
  get "live/stream" => "live_stream#stream"
  get "api/status" => "live_stream#status"

  # Operations Control Deck
  post "operations/scan" => "live_stream#scan"
  post "operations/sync_targets" => "live_stream#sync_targets"

  get "up" => "rails/health#show", as: :rails_health_check
  root "dashboard#index"
end
