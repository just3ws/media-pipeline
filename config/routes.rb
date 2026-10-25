Rails.application.routes.draw do
  if Rails.env.development?
    mount GraphiQL::Rails::Engine, at: "/graphiql", graphql_path: "/graphql"
    mount PgHero::Engine, at: "/pghero"
  end
  post "/graphql", to: "graphql#execute"
  get "/jobs/failed", to: redirect("/jobs/failed/jobs")
  mount MissionControl::Jobs::Engine, at: "/jobs"

  # Media Assets & Central Publication Surface
  resources :media_assets, only: [:index, :show, :edit, :update] do
    member do
      post :propagate
      post :verify_sync
    end
  end

  # Real-time Telemetry & SSE Stream
  get "live/stream" => "live_stream#stream"
  get "api/status" => "api#status"

  # Operations Control Deck
  post "operations/scan" => "operations#scan"
  post "operations/pause" => "operations#pause"
  post "operations/resume" => "operations#resume"
  post "operations/sync_targets" => "operations#sync_targets"
  post "operations/verify_all_sync" => "operations#verify_all_sync"

  get "up" => "rails/health#show", as: :rails_health_check
  root "dashboard#index"
end
