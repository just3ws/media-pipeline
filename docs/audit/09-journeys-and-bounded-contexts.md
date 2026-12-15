# 09. Discovered User Journeys, Rails Engines, and Bounded Contexts

This chapter catalogs every discovered bounded context, mounted `Rails::Engine`, and actor-centric user journey across `media-pipeline`, mapped along the **Longitudinal** (horizontal actor progression) and **Latitudinal** (vertical full-stack wave) axes of Panoramic View 4D Cartography.

## 1. Bounded Contexts and Mounted Rails Engines

| Context / Engine | Mounted Path / Namespace | Core Models | Owned Tables | External Integrations | Entry Controllers |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Media Intake & Publication** | `/`, `/media_assets`, `/operations`, `/admin/operations` | `MediaAsset`, `MediaTarget`, `MediaAssetEvent`, `MediaAssetVersion`, `MediaAssetChunk` | `media_assets`, `media_targets`, `media_asset_events`, `media_asset_versions`, `media_asset_chunks` | YouTube Data API v3, Google Drive FileProvider, `ffmpeg-full`, `ztranscribe` | `DashboardController`, `MediaAssetsController`, `OperationsController`, `Admin::OperationsController` (`config/routes.rb:14-80,115-127`) |
| **Editorial Governance & Review** | `/media_assets/:id/complete_editorial_review`, `mike_said_so_override`, `bypass_publication_guard` | `EditorialReview`, `MediaAsset` | `editorial_reviews` (5 PG `CHECK` constraints) | Public Surface Scanner (`just3ws.github.io`) | `MediaAssetsController` (`app/controllers/media_assets_controller.rb:112-146`) |
| **YouTube Datalake & Telemetry** | `/api/datalake`, `/api/drift`, `/api/plan`, `/api/taxonomy`, `/api/youtube_requests`, `/reports` | `YoutubeVideo`, `YoutubeVideoSnapshot`, `YoutubePlaylist`, `DailyActivityReport` | `youtube_videos`, `youtube_video_snapshots`, `youtube_playlists`, `daily_activity_reports` | YouTube Data API v3 (0-unit local reads, nightly 02:15 CT sync) | `ApiController`, `ReportsController` (`config/routes.rb:98-108,130-134`) |
| **Panoramic View & Observability** | `/panoramic`, `/errors`, `/ahoy`, `/live/stream`, `/_docs` | `PanoramicRun`, `PanoramicObservation`, `PanoramicSloEvaluation`, `PipelineError`, `Ahoy::Visit`, `Ahoy::Event` | `panoramic_runs`, `panoramic_observations`, `panoramic_slo_evaluations`, `pipeline_errors`, `ahoy_visits`, `ahoy_events` | OTLP Collector (`:4318`), Jaeger (`:16686`), Z3 (`docs/proofs/*.smt2`) | `PanoramicController`, `ErrorsController`, `AhoyDashboardController`, `LiveStreamController`, `Internal::DocsController` (`config/routes.rb:6-46,97`) |
| **Episode Workbench (`Ramblin' & AImblin'`)** | `/episode_sources`, `/episode_workbench` | Private atomic JSON stores (`PrivateJsonStore`) | File-backed `storage/episode-*` | `llama-server:11500`, `agy` CLI, `mlx-audio` / macOS `say`, Google Drive `staged/` | `EpisodeSourcesController`, `EpisodeWorkbenchController` (`config/routes.rb:81-94`) |
| **Intelligence, Search & GraphQL** | `/api/search`, `/api/timeline`, `/api/palette`, `/api/ask`, `/graphql`, `/graphiql` | `MediaAsset`, `MediaAssetChunk` (`pgvector`) | `media_assets` (`embedding`), `media_asset_chunks` (`embedding`, `search_vector`) | Local embeddings (`768d`), `GraphiQL::Rails::Engine` (`config/routes.rb:2-4`) | `IntelligenceController`, `GraphqlController` (`config/routes.rb:31,109-112`) |
| **Ztranscribe Engine** (`Rails::Engine`) | `/ztranscribe` (`engines/ztranscribe`) | `Ztranscribe::MediaSource`, `Ztranscribe::PipelineRun`, `Ztranscribe::KnownTerm`, `Ztranscribe::Job`, `Ztranscribe::Lesson` | Engine-local storage / `transcription_jobs` | Local `ztranscribe` CLI, Whisper / Diarization, `aiq` | `Ztranscribe::TranscriptionsController`, `Ztranscribe::Api::V1::TranscriptionsController` (`engines/ztranscribe/config/routes.rb:3-29`) |
| **Solid Queue & Mission Control** (`Rails::Engine`) | `/jobs` (`MissionControl::Jobs::Engine`), `/pghero` (`PgHero::Engine`) | `SolidQueue::Job`, `SolidQueue::FailedExecution`, `SolidQueue::Process` | 11 `solid_queue_*` tables (`media_pipeline_development_queue`) | Embedded Puma Solid Queue supervisor (`config/puma.rb:38`) | `MissionControl::Jobs::Engine`, `PgHero::Engine` (`config/routes.rb:6-8,33`) |

## 2. Ranked Primary User Journeys

| Rank | Journey Slug | Primary Actor | Criticality | State Mutations | External Integrations | Terminal Outcome |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | `media_intake_to_youtube` | Operator + Scheduled Worker | Critical | `staged -> pending -> hydrating -> enriching -> enriched -> publishing -> uploaded -> processed` | Google Drive, `ffmpeg-full`, `ztranscribe`, YouTube API v3, OTLP | Public/unlisted YouTube video + playlist + Drive eviction |
| 2 | `editorial_review_and_release` | Operator (Editorial Reviewer) | High | `blocked -> enriched -> publishing -> processed` | Public Surface Scanner, YouTube API v3 | Hash-bound `EditorialReview` or `--mike-said-so` release |
| 3 | `ztranscribe_and_episode_cycle` | Scheduled Worker + Producer | High | `running -> candidate_ready -> package_ready -> media_ready -> completed` (or `held`) | `llama-server:11500`, `agy`, `mlx-audio`/`say`, `ztranscribe`, Drive | Staged episode bundle + verified captions |
| 4 | `datalake_sync_and_drift_reconcile` | Scheduled Worker / CLI | Medium | `YoutubeVideo` upsert + `YoutubeVideoSnapshot` daily insert | YouTube Data API v3 (`~25u/night`), `just3ws.github.io` | Sovereign PG datalake synced with `0` drift |
| 5 | `mcp_and_docs_audit_inquiry` | AI Agent / Principal Architect | Medium | Read-only + Z3 proof certificate write (`docs/proofs/proof_certificate.json`) | MCP stdio, `z3`, `d2`, `mmdc`, `mandoc`, `pandoc` | Verified `4/4` Z3 theorems and `delta = 0` |

## 3. Longitudinal and Latitudinal Axis Mappings

### Journey 1: `media_intake_to_youtube`

- **4D Wave Diagram:** `docs/diagrams/src/journeys/media_intake_to_youtube_4d_wave.d2` (`docs/diagrams/rendered/journey-media-intake-to-youtube-4d-wave.svg`)
- **Longitudinal Progression:**
  1. **Stage Left (Ingress):** Operator drops MP4 into Drive `staged/` and triggers `POST /operations/enqueue_staged` (`app/controllers/operations_controller.rb:114`) or `bin/mp scan` -> `ScanIntakeQueuesJob` (`app/jobs/scan_intake_queues_job.rb:12`).
  2. **Hydration:** `HydrateMediaAssetJob` (`app/jobs/hydrate_media_asset_job.rb:10`) runs `begin_hydration` -> `finish_hydration` (`app/models/media_asset.rb:96-102`).
  3. **Enrichment:** `EnrichMediaAssetJob` runs `begin_enrich` -> `finish_enrich` (`app/models/media_asset.rb:104-110`), executing `ffprobe`, `ztranscribe`, `VideoAutoGradeService`, and `EmbeddingService`.
  4. **Dispatch & Publication:** `PublishDispatchJob` invokes `RoundRobinPublishSelectorService` and `PublishMediaAssetJob` (`app/jobs/publish_media_asset_job.rb:8`), running `begin_publish` -> `mark_uploaded` -> `complete` (`app/models/media_asset.rb:112-130`).
  5. **Stage Right (Closeout):** Post-publish `GoogleDriveWorkspaceService` evicts local FileProvider blocks; `PanoramicRun` transitions to `completed` (`app/models/panoramic_run.rb:36`); Cockpit receives SSE event on `GET /live/stream`.
- **Latitudinal Wave (Per Step):** `Actor -> Nginx :443 (media-pipeline.conf:17-57) -> Puma :32000 -> Rack (HostAuth, RequestId, CSP) -> Controller/Job -> MediaAsset AASM + PanoramicTrailService -> YouTube/Drive -> PostgreSQL 18.7 (media_assets, media_asset_events, panoramic_observations) -> Upward HTML/JSON/SSE`.

### Journey 2: `editorial_review_and_release`

- **4D Wave Diagram:** `docs/diagrams/src/journeys/editorial_review_and_release_4d_wave.d2` (`docs/diagrams/rendered/journey-editorial-review-and-release-4d-wave.svg`)
- **Longitudinal Progression:**
  1. **Stage Left (Hold):** Asset reaches `blocked` when `editorial_review_required` is true or `VideoAutoGradeService` flags clipping/title review.
  2. **Review Submission:** Operator submits `POST /media_assets/:id/complete_editorial_review` (`app/controllers/media_assets_controller.rb:127`) with `editorial_review_params` (`L490-493`) or `POST /media_assets/:id/mike_said_so_override` (`L134`) / `bin/mp review clear --mike-said-so`.
  3. **Guard & Dispatch:** `PublicationGuardService` verifies 5 PostgreSQL `CHECK` constraints on `editorial_reviews` and clears the asset to `enriched`, dispatching `PublishDispatchJob`.
  4. **Stage Right (Published):** Asset transitions through `publishing` -> `processed`.

### Journey 3: `ztranscribe_and_episode_cycle`

- **4D Wave Diagram:** `docs/diagrams/src/journeys/ztranscribe_and_episode_cycle_4d_wave.d2` (`docs/diagrams/rendered/journey-ztranscribe-and-episode-cycle-4d-wave.svg`)
- **Longitudinal Progression:**
  1. **Stage Left (Trigger):** Scheduled `EpisodeDailyCycleJob` (`app/jobs/episode_daily_cycle_job.rb:8`) or `POST /episode_workbench/research` (`app/controllers/episode_workbench_controller.rb:13`).
  2. **Research & Screening:** `EpisodeWorkbenchService` (`app/services/episode_workbench_service.rb:57-71`) draws public sources (falling back through alternates) and screens via `EpisodeAutomatedSourceReviewService`.
  3. **Packaging & Narration:** `EpisodePackageDraftService` -> `EpisodeNarrationBundleService` (`app/services/episode_narration_bundle_service.rb:212-280`, `mlx-audio` with macOS `say` fallback) -> `EpisodeRenderBundleService` (`app/services/episode_render_bundle_service.rb:601-603`, angle-bracket stripping and 100-char title truncation).
  4. **Stage Right (Handoff or Hold):** Cleared bundle stages into Google Drive `ramblin-amblin/staged/` (joining Journey 1) or halts in `held` with structured `reason_code` in `storage/episode-daily-cycles/*.json`.
