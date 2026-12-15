# 10. Security Boundaries, Route Matrix, and OpenTelemetry Conformance

This chapter audits OpenTelemetry instrumentation, distributed W3C `traceparent` propagation, custom spans, PII scrubbing, and the route-by-route security and observability matrix.

## OpenTelemetry SDK and W3C Context Propagation

- **SDK Initialization:** `config/initializers/opentelemetry.rb:1-69` configures `opentelemetry-sdk`, `opentelemetry-exporter-otlp`, `opentelemetry-metrics-sdk`, and `opentelemetry-logs-sdk`.
- **Exporters:** In `development`/`production`, defaults to `OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318`, `OTEL_METRICS_EXPORTER=otlp`, `OTEL_LOGS_EXPORTER=otlp` (`config/initializers/opentelemetry.rb:17-19`). In `test`, all three exporters default to `"none"` (`lines 12-15`).
- **Auto-Instrumentation:** `c.use_all` (`lines 33-36`) enables Rails/Rack/ActiveRecord/ActiveJob/Net::HTTP hooks while explicitly disabling `OpenTelemetry::Instrumentation::PG` (Ruby 4.0 / arm64 safety) and excluding `/up` from Rack traces.
- **macOS Fork Safety:** Solid Queue worker/dispatcher/scheduler `on_start` hooks re-run `configure_otel.call` (`lines 45-49`) to reset batch processor mutexes after `fork`.
- **W3C Propagation Chain:**
  1. **Browser -> Nginx -> Puma:** `app/views/layouts/application.html.erb:53-54` emits `<meta name="traceparent">`; `app/javascript/otel_browser.js:93,140-141` injects `traceparent` on same-origin `fetch` calls.
  2. **Puma -> ActiveJob / Solid Queue:** `OpenTelemetry::Instrumentation::ActiveJob` propagates trace context across queue enqueue/perform; `config/initializers/solid_queue_otel.rb:9-18` enriches the active span with `app.job.class`, `app.job.queue`, and `app.job.queue_wait_ms`.
  3. **Rails -> Subprocess (`ztranscribe`):** `app/services/panoramic_trail_service.rb:270-329` extracts/injects `TRACEPARENT` into subprocess environments and creates `OpenTelemetry::Trace::Link` references.
  4. **Log Correlation:** `config/application.rb:60-76` injects `trace_id` and `span_id` into Lograge LTSV logs; `config/initializers/ahoy.rb:24,48` stamps `trace_id`/`span_id` onto `ahoy_visits` and `ahoy_events`.

## Custom Spans, Attributes, and PII Scrubbing Audit

| Span / Hook | Location | Attributes Set | Cardinality / PII Assessment |
| :--- | :--- | :--- | :--- |
| `queues.scan` | `app/jobs/scan_intake_queues_job.rb:13-102` | `queues.unblocked_after_reset_count`, `queues.corrupt_quarantined_count`, `queues.wip_throttled`, `queues.disk_degraded`, `queues.discovered_count` | Low cardinality, 0 PII |
| `sync.validate` | `app/jobs/validate_sync_state_job.rb:8-20` | `asset.id`, `asset.video_id`, `sync.status`, `sync.batch` | Trace-only attributes (never in metric labels), 0 PII |
| `PublishMediaAssetJob` active span | `app/jobs/publish_media_asset_job.rb:171-236` | `youtube.video_id`, `youtube.dry_run` | Public YouTube ID only, 0 PII |
| `PanoramicTrailService` checkpoints | `app/services/panoramic_trail_service.rb:234-254,596-606` | `pv.run_id`, `pv.workflow_id`, `pv.flow_id`, `pv.outcome`, `pv.duration_ms`, `pv.error.type` | Trace-scoped IDs; metric labels explicitly exclude high-cardinality UUIDs (`docs/man/mp.1:202-205`) |
| `error.captured` | `app/services/error_telemetry_subscriber.rb:107-117` | `record_exception(error)`, `Status.error` (truncated 200 chars) | Scrubbed via `filter_parameter_logging.rb` and zdots OTel Collector PHI redaction |
| `process_action.action_controller` OTLP log | `config/initializers/opentelemetry.rb:52-68` | `http.request.method`, `url.path`, `http.response.status_code`, `duration_ms` | Safe; `/up` excluded |

## Route-by-Route Security and Observability Matrix

| Route Group | Verbs & Paths | Controller#Action | Auth / Env Gate | CSRF | Strong Params / Risk | OTel Span Coverage |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Cockpit Root | `GET /`, `GET /ahoy`, `GET /backlog`, `GET /errors` | `DashboardController`, `AhoyDashboardController`, `BacklogController`, `ErrorsController` | Localhost Nginx TLS | Verified | Read-only query filters (`status`, `label`, `trace_id`); Low risk | Rack + ActionController + OTLP log + Ahoy trace_id |
| Media Assets CRUD & Actions | `GET/PATCH /media_assets`, `POST /media_assets/:id/*` (20 member actions) | `MediaAssetsController` (`app/controllers/media_assets_controller.rb:6-505`) | Localhost Nginx TLS | Verified | `media_asset_params` (`L468`), `editorial_review_params` (`L490`), `guard_override_params` (`L495`); Low risk | Rack + ActionController + PanoramicTrailService |
| Episode Sources & Workbench | `GET/POST /episode_sources/*`, `/episode_workbench/*` | `EpisodeSourcesController`, `EpisodeWorkbenchController` | Localhost Nginx TLS | Verified | Strict `params.require().permit()` on all mutations (`L70,87,104`, `L14,58,94,141`) + Public Surface Scanner | Rack + ActionController |
| Read-Only API | `GET /api/status`, `capabilities`, `datalake`, `drift`, `plan`, `taxonomy`, `youtube_requests`, `reports*`, `search`, `timeline`, `palette`, `GET/POST /api/ask`, `GET /.well-known/media-pipeline-capabilities.json` | `ApiController`, `IntelligenceController` | Localhost Nginx TLS | Verified (`GET` safe; `POST /api/ask` standard CSRF) | Integer-clamped `limit`/`days`; read-only `PipelineInquiryService`; Low risk | Rack + ActionController + OTLP log |
| Operations Deck | `POST /operations/*` (12 actions), `GET /operations/staged_report`, `asset_report/:id` | `OperationsController` (`app/controllers/operations_controller.rb:4`) | Localhost Nginx TLS | Skipped on selected CLI endpoints (`L4`) | Explicit target/id lookup; Medium CSRF surface mitigated by localhost-only bind | Rack + ActionController + ActiveJob |
| Admin Operations | `GET /admin/operations`, `POST /admin/operations/*` (7 actions) | `Admin::OperationsController` | Localhost Nginx TLS | Verified | Zero user-controlled file paths; Low risk | Rack + ActionController |
| GraphQL & GraphiQL | `POST /graphql`, `MOUNT /graphiql` | `GraphqlController#execute` (`app/controllers/graphql_controller.rb:4`) | `/graphiql` gated to `development?` (`config/routes.rb:2-4`) | Skipped (`L4`) | Schema-typed mutations (`MediaPipelineSchema`); Marginalia tags GraphQL operation/field | Rack + GraphQL query log tags |
| Panoramic View | `GET /panoramic/*` (10 routes) | `PanoramicController` | Localhost Nginx TLS | Verified (GET only) | Read-only flow registry & run inspection; Low risk | Rack + ActionController |
| Reports & Transcriptions | `GET/POST/DELETE /reports/*`, `GET/POST/PATCH /transcriptions/*` | `ReportsController`, `TranscriptionsController` | Localhost Nginx TLS | Verified | File uploads saved to temp scratch; `ActiveModel::Type::Boolean` casts; Low risk | Rack + ActionController + `TranscribeMediaJob` |
| Realtime SSE | `GET /live/stream` | `LiveStreamController#stream` | Localhost Nginx TLS | Verified (GET only) | Read-only SSE telemetry (`proxy_buffering off`); Low risk | Excluded from high-freq noise; snapshot polls PG |
| Mounted Engines | `MOUNT /jobs`, `MOUNT /pghero`, `MOUNT /ztranscribe` | `MissionControl::Jobs`, `PgHero`, `Ztranscribe::Engine` | `/pghero` gated to `development? \|\| test?` (`config/routes.rb:6-8`) | Engine defaults | `Ztranscribe::TranscriptionsController` validates stages & categories against allowlists | Rack + Engine controllers |
| Internal Docs Portal | `GET /_docs`, `/_docs/chapters/:name`, `/_docs/diagrams/:name`, `/_docs/diagrams/:name/svg`, `/_docs/man/:page` | `Internal::DocsController` (`app/controllers/internal/docs_controller.rb`) | Gated to `development? \|\| test?` (`config/routes.rb:6-16`) | Verified (GET only) | Regex `SAFE_SLUG` + `expand_path` boundary + directory allowlist + Brakeman 0 warnings | Rack + ActionController |
| Healthcheck | `GET /up` | `rails/health#show` | Open localhost | Verified (GET only) | Read-only health probe | Intentionally untraced (`config/initializers/opentelemetry.rb:35,55`) |
