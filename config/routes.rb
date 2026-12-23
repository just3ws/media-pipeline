Rails.application.routes.draw do
  if Rails.env.development?
    mount GraphiQL::Rails::Engine, at: "/graphiql", graphql_path: "/graphql"
  end

  if Rails.env.development? || Rails.env.test?
    mount PgHero::Engine, at: "/pghero"

    scope "/_docs", module: :internal, as: :internal_docs do
      get "/" => "docs#index", as: :root
      get "chapters/:name" => "docs#chapter", as: :chapter, constraints: { name: /[a-zA-Z0-9._-]+/ }
      get "diagrams/:name" => "docs#diagram", as: :diagram, constraints: { name: /[a-zA-Z0-9._-]+/ }
      get "diagrams/:name/svg" => "docs#diagram_svg", as: :diagram_svg, constraints: { name: /[a-zA-Z0-9._-]+/ }
      get "man/:page" => "docs#man_page", as: :man_page, constraints: { page: /[a-zA-Z0-9._-]+/ }
    end
  end
  get "/ahoy" => "ahoy_dashboard#index", as: :ahoy_dashboard
  get "/analytics" => redirect("/ahoy")
  get "/backlog" => "backlog#index", as: :backlog

  # Process Supervision & Operations Admin Deck
  namespace :admin do
    get "operations" => "operations#index"
    post "operations/stage_drive" => "operations#stage_drive", as: :stage_drive
    post "operations/sweep_corrupt" => "operations#sweep_corrupt", as: :sweep_corrupt
    post "operations/sweep_ephemerality" => "operations#sweep_ephemerality", as: :sweep_ephemerality
    post "operations/publish_next" => "operations#publish_next", as: :publish_next
    post "operations/clear_failed_jobs" => "operations#clear_failed_jobs", as: :clear_failed_jobs
    post "operations/rotate_logs" => "operations#rotate_logs", as: :rotate_logs
    post "operations/run_doctor" => "operations#run_doctor", as: :run_doctor
  end
  get "/admin" => redirect("/admin/operations")
  resources :errors, only: [:index] do
    member do
      post :resolve
      post :reopen
    end
  end
  post "/graphql", to: "graphql#execute"
  get "/jobs/failed", to: redirect("/jobs/failed/jobs")
  mount MissionControl::Jobs::Engine, at: "/jobs"
  mount Ztranscribe::Engine, at: "/ztranscribe"

  # Media Assets & Central Publication Surface
  get "panoramic" => "panoramic#index", as: :panoramic
  get "panoramic/audit" => "panoramic#audit", as: :panoramic_audit, defaults: { format: :json }
  get "panoramic/catalog" => "panoramic#catalog", as: :panoramic_catalog, defaults: { format: :json }
  get "panoramic/orbit" => "panoramic#orbit", as: :panoramic_orbit
  get "panoramic/graph" => "panoramic#graph", as: :panoramic_graph, defaults: { format: :json }
  get "panoramic/diagram.svg" => "panoramic#diagram_svg", as: :panoramic_diagram_svg, defaults: { format: :svg }
  get "panoramic/diagram" => "panoramic#diagram", as: :panoramic_diagram
  get "panoramic/atlas" => "panoramic#atlas", as: :panoramic_atlas
  get "panoramic/ztranscribe/diagram.svg" => "panoramic#ztranscribe_diagram_svg", as: :panoramic_ztranscribe_diagram_svg, defaults: { format: :svg }
  get "panoramic/ztranscribe" => "panoramic#ztranscribe", as: :panoramic_ztranscribe
  get "panoramic/flow.bpmn" => "panoramic#flow_bpmn", as: :panoramic_flow_bpmn
  get "panoramic/compare" => "panoramic#compare", as: :panoramic_compare
  get "panoramic/compare_windows" => "panoramic#compare_windows", as: :panoramic_compare_windows, defaults: { format: :json }
  get "panoramic/:run_id/diagram.svg" => "panoramic#run_diagram_svg", as: :panoramic_run_diagram_svg, defaults: { format: :svg }
  get "panoramic/:run_id" => "panoramic#show", as: :panoramic_run

  resources :transcriptions, only: [:index, :create, :show, :update] do
    collection do
      post :preflight
    end
  end

  resources :media_assets, only: [:index, :show, :edit, :update] do
    member do
      post :recover_interruption
      post :reprocess
      post :cancel
      post :complete_cancel_after_upload
      post :restore
      post :propagate
      post :verify_sync
      post :set_privacy
      post :mark_duplicate
      post :toggle_evergreen
      post :complete_editorial_review
      post :mike_said_so_override
      post :bypass_publication_guard
      post :sync_captions
      post :sync_playlist
      post :refresh_stats
      post :reveal_source
      get :thumbnail
      get :screencap
      post :refresh_screencaps
    end
    collection do
      get :jump
    end
  end
  resources :episode_sources, only: [:index, :show] do
    post :review, on: :member
    post :retrieve, on: :member
    post :add_code_file, on: :member
    post :content_review, on: :member
  end
  get "episode_workbench" => "episode_workbench#index", as: :episode_workbench
  post "episode_workbench/research" => "episode_workbench#create", as: :research_episode_workbench
  get "episode_workbench/runs/:id" => "episode_workbench#show_run", as: :episode_workbench_run
  post "episode_workbench/runs/:id/review" => "episode_workbench#review", as: :review_episode_workbench_run
  post "episode_workbench/runs/:id/package" => "episode_workbench#create_package", as: :draft_episode_workbench_run
  get "episode_workbench/packages/:id" => "episode_workbench#show_package", as: :episode_workbench_package
  post "episode_workbench/packages/:id/review" => "episode_workbench#review_package", as: :review_episode_workbench_package
  post "episode_workbench/packages/:id/revise" => "episode_workbench#revise_package", as: :revise_episode_workbench_package

  # Real-time Telemetry & SSE Stream
  get "live/stream" => "live_stream#stream"
  get "api/status" => "api#status"
  get "api/capabilities" => "api#capabilities"
  get "api/datalake" => "api#datalake"
  get "api/drift" => "api#drift"
  get "api/plan" => "api#plan"
  get "api/taxonomy" => "api#taxonomy"
  get ".well-known/media-pipeline-capabilities.json" => "api#capabilities"
  get "api/youtube_requests" => "api#youtube_requests"
  get "api/reports" => "api#reports"
  get "api/reports/compare" => "api#report_compare"
  get "api/reports/:date" => "api#report_detail"
  get "api/search" => "intelligence#search"
  get "api/timeline" => "intelligence#timeline"
  get "api/palette" => "intelligence#palette"
  match "api/ask" => "intelligence#ask", via: [:get, :post]

  # Operations Control Deck
  post "operations/scan" => "operations#scan"
  post "operations/pause" => "operations#pause"
  post "operations/resume" => "operations#resume"
  post "operations/generate_report" => "operations#generate_report", as: :operations_generate_report
  post "operations/requeue/:id" => "operations#requeue", as: :operations_requeue
  post "operations/requeue_all_failed" => "operations#requeue_all_failed", as: :operations_requeue_all_failed
  post "operations/enqueue_staged" => "operations#enqueue_staged", as: :operations_enqueue_staged
  post "operations/enqueue_all_staged" => "operations#enqueue_all_staged", as: :operations_enqueue_all_staged
  get "operations/staged_report" => "operations#staged_report", as: :operations_staged_report
  get "operations/asset_report/:id" => "operations#asset_report", as: :operations_asset_report
  post "operations/sync_targets" => "operations#sync_targets"
  post "operations/sync_datalake" => "operations#sync_datalake", as: :operations_sync_datalake
  post "operations/verify_all_sync" => "operations#verify_all_sync"

  get "up" => "rails/health#show", as: :rails_health_check
  get "reports/compare" => "reports#compare", as: :compare_reports
  get "reports/exceptions" => "reports#exceptions", as: :exceptions_reports
  post "reports/generate" => "reports#generate", as: :generate_reports
  post "reports/mark_patreon_published" => "reports#mark_patreon_published", as: :mark_patreon_published_reports
  resources :reports, only: [:index, :show, :destroy]
  root "dashboard#index"
end
