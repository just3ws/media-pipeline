# 04. State Machines and Workflows Audit

This chapter documents every state machine, `ActiveRecord::Enum`, validated status column, and file-backed workflow state machine in `media-pipeline`, including states, transitions, guards, callbacks, and side effects.

## 1. `MediaAsset` AASM State Machine (`app/models/media_asset.rb:77-139`)

- **Column:** `media_assets.status` (`character varying`)
- **Initial State:** `:pending` (`app/models/media_asset.rb:80`)
- **States (13 total):** `:staged`, `:hydrating`, `:pending`, `:enriching`, `:enriched`, `:publishing`, `:processing` (legacy alias for `:enriching`), `:uploaded`, `:processed`, `:failed`, `:blocked`, `:duplicate`, `:canceled`.
- **Callback (`before_validation`):** `assign_panoramic_journey_id` on create (`app/models/media_asset.rb:73`).
- **Callback (`after_update`):** `record_version_snapshot` when `saved_change_to_content?` (`app/models/media_asset.rb:75`), creating a `MediaAssetVersion` snapshot on metadata edits.

### AASM Events and Transitions

| Event | From States | To State | Source |
| :--- | :--- | :--- | :--- |
| `queue_for_ingest` | `staged`, `failed`, `blocked` | `pending` | `app/models/media_asset.rb:92-94` |
| `begin_hydration` | `staged`, `pending`, `failed`, `blocked` | `hydrating` | `app/models/media_asset.rb:96-98` |
| `finish_hydration` | `hydrating` | `pending` | `app/models/media_asset.rb:100-102` |
| `begin_enrich` | `pending`, `failed`, `blocked` | `enriching` | `app/models/media_asset.rb:104-106` |
| `finish_enrich` | `enriching`, `processing` | `enriched` | `app/models/media_asset.rb:108-110` |
| `begin_publish` | `enriched`, `failed`, `blocked` | `publishing` | `app/models/media_asset.rb:112-114` |
| `defer_publish` | `publishing` | `enriched` | `app/models/media_asset.rb:116-118` |
| `begin_processing` | `pending`, `blocked`, `failed` | `processing` | `app/models/media_asset.rb:120-122` |
| `mark_uploaded` | `processing`, `publishing` | `uploaded` | `app/models/media_asset.rb:124-126` |
| `complete` | `processing`, `publishing`, `uploaded` | `processed` | `app/models/media_asset.rb:128-130` |
| `block_quota` | `processing`, `publishing` | `blocked` | `app/models/media_asset.rb:132-134` |
| `fail_processing` | `processing`, `enriching`, `publishing`, `pending`, `uploaded` | `failed` | `app/models/media_asset.rb:136-138` |

### Operator Transition Methods and Side Effects

- **`reprocess_by_operator!`** (`app/models/media_asset.rb:154-169`): Guarded against `canceled?`, `duplicate?`, `cancel_requested_at`, and active in-flight statuses (`hydrating`, `processing`, `enriching`, `publishing`, `uploaded`). Resets `status` to `:hydrating`, optionally clears `transcript_text`/`transcript_vtt` when `stage == "transcription"`, records `MediaAssetEvent`, starts a `PanoramicRun`, and enqueues `HydrateMediaAssetJob.perform_later(id)`.
- **`cancel_by_operator!`** (`app/models/media_asset.rb:183-212`): If active and not at a checkpoint, records `cancel_requested_at` for deferred cancellation; refuses if `processed?`, `video_id.present?`, or `youtube_upload_session_url.present?`. Moves files via `transition_queue_dir!("canceled")`, closes active `PanoramicRun` records, and logs `asset_canceled`.
- **`honor_cancellation!`** (`app/models/media_asset.rb:214-228`): Called at job checkpoints; transitions to `:blocked` if remote upload evidence exists, otherwise completes cancellation.
- **`restore_by_operator!`** (`app/models/media_asset.rb:230-241`): Restores a `:canceled` asset to its recorded `previous_status` (`staged`, `pending`, `enriched`, `blocked`, `failed`) and moves its Maildir directory back.
- **`complete_cancel_after_remote_upload!`** (`app/models/media_asset.rb:243-250`): Guarded to require `blocked? && cancel_requested_at && video_id.present? && youtube_upload_session_url.blank?`.

## 2. `PanoramicRun` Enum (`app/models/panoramic_run.rb:36`)

- **Column:** `panoramic_runs.status` (`character varying`, default `"running"`)
- **States (7 total):** `running`, `held`, `completed`, `failed`, `canceled`, `interrupted`, `duplicate`.
- **Side Effects:** Driven by `PanoramicTrailService.start!` and `PanoramicTrailService.checkpoint!`, which write `PanoramicObservation` records correlated to `media_asset_events` and `pipeline_errors`.

## 3. `PanoramicSloEvaluation` Status (`app/models/panoramic_slo_evaluation.rb:23-26`)

- **Column:** `panoramic_slo_evaluations.state` (`character varying`, validated via `inclusion: { in: STATES }`)
- **States (4 total):** `calibration`, `insufficient_data`, `met`, `breached`.
- **Driver:** `PanoramicSloEvaluationJob` (`config/recurring.yml`).

## 4. `TranscriptionJob` Status (`app/models/transcription_job.rb:7-14`)

- **Column:** `transcription_jobs.status` (`character varying`, default `"queued"`)
- **States (4 total):** `queued`, `running`, `completed`, `failed`.
- **Driver:** `TranscribeMediaJob` (`app/jobs/transcribe_media_job.rb:10-17`, queue `media_processing`).

## 5. `EditorialReview` Check-Constrained Matrix (`app/models/editorial_review.rb:6-16`)

Enforced both in ActiveRecord validations and PostgreSQL `CHECK` constraints (`editorial_reviews_*_valid`):

| Column | Permitted Values |
| :--- | :--- |
| `decision` | `publish`, `publish_short`, `hold_for_edit`, `private_candidate`, `discard_candidate` |
| `recording_quality` | `complete`, `short_form`, `incomplete` |
| `consent_status` | `confirmed`, `not_applicable`, `needs_review` |
| `rights_status` | `cleared`, `not_applicable`, `needs_review` |
| `sensitive_content_status` | `cleared`, `needs_edit`, `hold` |

## 6. `DailyActivityReport` Status (`app/models/daily_activity_report.rb:4-11`)

- **Column:** `daily_activity_reports.status` (`character varying`, default `"nominal"`)
- **States (3 total):** `nominal`, `quota_exhausted`, `attention_needed`.

## 7. `EpisodeDailyCycleStore` Workflow (`app/services/episode_daily_cycle_store.rb`)

File-backed atomic JSON state machine (`storage/episode-daily-cycles/<YYYY-MM-DDTHH>.json`) orchestrated by `EpisodeDailyCycleJob` (`app/jobs/episode_daily_cycle_job.rb:8-68`):

- **Phases / States:** `running` -> `candidate_ready` -> `package_ready` -> `media_ready` -> `completed` (or terminal `held` with structured `reason_code` such as `source_content_review_required`, `context_unclear`, `writing_output_screen_required`, `render_review_held`).
- **Side Effects:** `EpisodeDailyResearchCycleService` -> `EpisodeDailyPackageCycleService` -> `EpisodeDailyMediaCycleService` -> stages rendered MP4 + VTT + metadata sidecar into Google Drive `ramblin-amblin/staged/`.
