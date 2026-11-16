---
title: Media Pipeline CLI Reference (mp-*)
slug: cli-reference
version: 1.1.0
last_updated: "2026-11-12T14:00:00Z"
namespace: "mp-*"
subcommands:
  - mp-status
  - mp-query
  - mp-queue
  - mp-retry
  - mp-resume
  - mp-reconcile
  - mp-recover
  - mp-titles
  - mp-sentiment
  - mp-classify
  - mp-report
  - mp-youtube
  - mp-inventory
  - mp-metadata
  - mp-scan
  - mp-sync
  - mp-backup
  - mp-mcp
  - mp-swiftbar
  - mp-verify
  - mp-typecheck
  - mp-panoramic
  - mp-playlists
  - mp-languages
  - mp-quota
---

# Media Pipeline CLI Reference (`mp-*`)

The `mp` suite uses namespaced command-line binaries following the pattern of tools like `kubectl` or `git`.
You can execute commands through the `mp` dispatcher or invoke each binary directly.

## Dispatcher: `mp`

```bash
mp <command> [options]
```

Examples:

```bash
mp status --compact
mp status --check
mp status --stale-after 300
mp query
mp query --failed
mp query --blocked
mp retry 408
mp retry 330 --force
mp retry --all-failed
mp resume
mp report
mp report -t 7
mp sentiment --flagged
mp youtube --stats
mp reconcile videos
mp reconcile videos --youtube
mp reconcile upload <ID> --video-id <YOUTUBE_ID>
mp reconcile upload <ID> --confirm-no-video
mp recover source 290 --verify
mp titles review --target ramblin-amblin
mp titles reconcile --target ramblin-amblin
mp playlists
mp languages
mp quota --video-updates 223
mp scan
mp panoramic runs 20
mp panoramic calibrate media-publication --flow media-publication.v3 --class operational
mp backup --list
mp verify
```

## Subcommands

### 1. `mp-status`

Displays queue counts, quota cooldown state, and recent activity.

- `--compact`, `-c`: Prints single-line pulse for scripts or terminal status bars.
- `--json`, `-j`: Outputs structured JSON matching `docs/schemas/status.schema.json`.
- `--queues`, `-q`: Displays only queue metrics.
- `--stale-after SECONDS`: Marks in-flight assets older than the threshold as `STALLED` (default: 300 seconds).
- `--check`: Returns a nonzero exit status when the web endpoint is down or the pipeline is stalled, blocked, or needs failed-asset review.
- Status output separates local HTTP health from pipeline state; failed historical assets show as `REVIEW`, not web-server failure.

### 2. `mp-reconcile`

Provides read-only video comparison and explicit recovery for ambiguous uploads.

- `mp reconcile videos`: Finds duplicate local YouTube IDs, same-title candidates with distinct IDs, and non-YouTube legacy identifiers without API access.
- `mp reconcile videos --youtube`: Also checks linked video metadata and configured active/vault playlists, accounting for private retired assets in ephemerality-enabled series. This performs YouTube API reads and consumes quota, but changes no local or remote records.
- `mp reconcile upload <ID> --video-id <YOUTUBE_ID>`: After verifying the matching upload in YouTube Studio, associates its ID with an ambiguous or interrupted upload and queues completion. For an explicitly requested cancellation, it records cancellation and retains the verified video without queuing publication. It makes no YouTube API call and never uploads another video.
- `mp reconcile upload <ID> --confirm-no-video`: After confirming in YouTube Studio that no upload exists, clears the saved session. It queues publish dispatch for normal recovery, or completes a requested cancellation without queuing work. This command makes no YouTube API call.
- `--json`: Outputs the report as JSON for scripting.

### 3. `mp-recover`

Inspects a media asset's source file and gives a safe recovery next step.

- `mp recover source <ID_OR_FILENAME>`: Reports the database path, File Provider state, logical and recorded sizes, and free disk.
- `--verify`: Runs `ffprobe` only after the source is local and its size matches the asset record.
- `--md5 HEX`: Optionally verifies a supplied expected MD5 after local availability is confirmed.
- Online-only Drive files are normal. `mp inventory retry <ID>` queues a failed asset through the hydration lane, which copies the source on demand into local staging and verifies it before continuing. Finder's **Available offline** is an optional fallback if Drive cannot serve the source. Do not requeue an asset that is already processing, publishing, uploaded, or processed.
- A failed or blocked asset with an available source can be queued with `mp inventory retry <ID>`; container validation happens against the local staged copy.

### 4. `mp-titles`

Curates concise YouTube title candidates from transcript evidence using the on-device Apple Foundation Model through Apfel, with the configured local language model as a fallback. Candidate review is read-only by default; already curated titles are preserved, and prior human-review holds are not overwritten.

- `mp titles review --target <slug>`: Read-only title proposals and review flags.
- `mp titles reconcile --target <slug>`: Compare approved local titles with YouTube, skipping in-flight assets and review holds. Read-only unless `--apply` is supplied.
- `mp titles reconcile --target <slug> --apply`: Preflights quota for all confirmed mismatches, then updates title only while preserving the remaining remote snippet fields.
- `--apply`: Saves supported candidates locally. Sparse or weak transcripts are marked for human review and held from publication.
- `--push`: With `--apply`, compares the current YouTube snippet and updates only the title while preserving the rest of the remote snippet. This consumes YouTube quota.

### 5. `mp-scan`

Triggers an immediate ingress scan of Maildir directories across local SSD and Google Drive.
Enqueues newly discovered video files into Solid Queue.

### 6. `mp-sync`

Synchronizes series targets, categories, and YouTube playlist IDs from canonical definitions.
Defaults to `just3ws.github.io/_data/media_intake_targets.yml` with optional URL support.
Each target may set `default_audio_language` (a BCP-47 tag such as `en-US`) to
apply the spoken-language metadata to new uploads and subsequent YouTube updates.

### 7. `mp-backup`

Creates and manages timestamped database snapshots.

- (default): Creates a compressed snapshot in `storage/backups/` (`.sql.gz` for
  PostgreSQL or `.sqlite3.gz` for legacy SQLite databases).
- `--list`, `-l`: Lists existing snapshots with sizes and dates.
- `--database NAME`, `-d NAME`: Selects the environment label (defaults to `RAILS_ENV`, or development); when it matches the current Rails environment, the active connection supplies the PostgreSQL database name.
- Retention: Automatically retains the 10 most recent snapshots per environment and format and prunes older ones.

### 8. `mp-mcp`

Model Context Protocol stdio server for LLM integration.
Enables AI agents to query status, inspect assets, and trigger operations over JSON-RPC.

### 9. `mp-swiftbar`

Outputs formatted text for the macOS SwiftBar menu bar plugin.
Provides a single-line emoji pulse and an interactive dropdown menu with links and actions.

### 10. `mp-verify`

Comprehensive local verification gate:

1. Checks configured database connectivity (and SQLite integrity when applicable).
2. Asserts target configurations exist.
3. Runs Brakeman static security analysis.
4. Verifies MCP server stdio contract.
5. Verifies zero em dashes across code, docs, and configurations.
6. Executes full RSpec test suite.
7. Verifies Panoramic sequence scheduling.
8. Validates RBS signatures and exercises publication runtime type contracts.

`mp typecheck` runs the last check independently, without a database or external
credentials. It checks the focused publication interfaces, not the entire Rails
application statically.

### 11. `mp-panoramic`

Reads durable Panoramic journey and checkpoint evidence. These inspection commands do not enqueue work or start workers.

- `mp panoramic runs [limit]`: Lists recent workflow executions with journey, run, correlation, flow version, and cohort identity.
- `mp panoramic journey <journey-uuid>`: Reconstructs one work-item history across executions and ordered checkpoints, including route decisions, carried entry/gate context, stable gate IDs, emitting code locations, and observed latency.
- `mp panoramic compare <baseline-run-uuid> <candidate-run-uuid>`: Diffs aligned checkpoints and downstream stage evidence for two runs.
- `mp panoramic calibrate <workflow-id> [--flow <flow-id>] [--class operational|control] [--since <ISO8601>]`: Reports sample counts, route outcomes, and latency distributions. Operational is the default cohort; inspect control samples separately.
- `mp panoramic evaluate-slos`: Persists the current policy-window evaluation. This command writes evaluation records. The default policy is calibration-only and has no numeric targets or Alert rules.

Journey, run, and correlation IDs answer different questions: a journey follows the work item, a run identifies one execution, and a correlation ID follows asynchronous messages. Flow IDs are immutable contract versions. Do not use these high-cardinality identifiers as metric or Alert labels.

Each journey observation includes its carried workflow context. Gateway checkpoints include the flow node `gate_id`; entry and exit markers show their call site, while error markers show the application frame where the exception originated.

### 12. `mp-playlists`

Audits playlist descriptions visible to the authenticated YouTube account and synchronizes the configured descriptions in `config/youtube_playlist_descriptions.yml`.

- `mp playlists`: Read-only dry run; lists configured changes and reports any visible playlists without descriptions.
- `mp playlists --apply`: Updates configured descriptions and verifies each API response. Playlist title, visibility, and membership remain unchanged.
- `--config PATH`: Reads a different playlist-description YAML file.

Add a new playlist ID and its reviewed description to the YAML before applying. The YouTube API update cost is 50 quota units per changed playlist.

### 13. `mp-languages`

Audits or backfills each target-linked video's configured `defaultAudioLanguage` value.

- `mp languages`: Read-only remote audit and quota estimate.
- `mp languages --apply`: Updates only mismatches, skips canceled assets, records `youtube_language_synced` events, and stops before the quota reserve for one normal publication.
- `--limit N`: Caps the number of video updates in one invocation.
- `--reserve-units N`: Overrides the default publication reserve.

Each video update costs 50 quota units. The operation is resumable: rerunning it skips videos already set to the target language.

### 14. `mp-quota`

Calculates planned YouTube API quota from the canonical costs in `config/pipeline_stages.yml` and compares it with the local daily ledger. YouTube's 10,000 other-endpoint units and 100 daily video-insert calls are tracked as separate buckets; resumable chunks do not count as additional insert calls.

- `mp quota`: Read-only daily bucket usage, remaining capacity, reset time, and standard publication reserve.
- `mp quota --video-updates 223`: Estimates a language or title backfill.
- `--uploads N`, `--captions N`, `--playlist-inserts N`, `--playlist-lookups N`, `--playlist-updates N`, `--video-updates N`: Add operation counts to a plan.
- `--reserve-publishes N`: Keep quota aside for upcoming normal publications (default: one).
- `--json`: Emit the plan as JSON for reports or planning tools.
- `mp quota --reconcile-ledger`: Rebuild today's local ledger from a request log that covers the quota reset. Refuses to write when coverage is incomplete.

The estimate uses the local pipeline ledger. YouTube Studio and other API clients can spend quota outside that ledger; treat the result as a planning estimate, not an authoritative YouTube balance. Ledger reconciliation is an explicit write and only covers API usage recorded in this machine's request log.

### 15. `mp-query` (alias: `mp-queue`)

Queries live queue counts, Solid Queue worker heartbeats and lane subscriptions, failed asset recovery strategies, and blocked asset holds.

- `mp query` (or `mp queue`): Displays the complete operational report.
- `--summary`, `-s`: Prints only the queue breakdown summary line.
- `--failed`, `-f`: Displays only failed assets, their error context, and detected recovery strategy (`:resume_upload`, `:dispatch_publish`, `:rehydrate`).
- `--blocked`, `-b`: Displays only blocked assets categorized by hold reason (`:title_review`, `:duplicate_conflict`, `:quota`).
- `--workers`, `-w`: Displays active Solid Queue worker processes, queue subscriptions, and heartbeat liveness.
- `--json`, `-j`: Emits the complete diagnostic report as JSON.

### 16. `mp-retry`

Intelligently retries or resumes failed, interrupted, or blocked media assets using `PipelineOperationsService`.

- `mp retry <ID_OR_FILENAME>`: Automatically selects and executes the optimal recovery strategy (`:resume_upload` to resume from `youtube_upload_session_url` without re-transcribing, `:dispatch_publish` to dispatch `PublishMediaAssetJob` when verified `ztranscribe` transcripts exist, or `:rehydrate` to queue on-demand hydration when raw intake failed).
- `--force`, `-f`: Forces retry past editorial title review holds or legacy content-identity review holds.
- `--from-scratch`: Discards intermediate enrichment state and forces full re-hydration from the source file.
- `--all-failed`, `-a`: Batch retries all failed assets using their optimal per-asset strategy.
- `--json`, `-j`: Outputs the recovery result as JSON.

### 17. `mp-resume`

Unpauses all configured Solid Queue pipeline lanes (`media_hydrate`, `media_processing`, `media_publish`) and enqueues `PublishDispatchJob`.

- `mp resume`: Resumes lanes and triggers publication dispatch.
- `--json`, `-j`: Emits the resumed queue status as JSON.

### 18. `mp-report`

Generates and inspects automated 24-hour daily activity reports (`06:00 CT` to `06:00 CT`) tracking YouTube deliveries, quota consumption, cooldown timestamps, and queue snapshots.

- `mp report`: Displays today's activity report.
- `--date YYYY-MM-DD`, `-d`: Displays the report for a specific date.
- `--timeline [DAYS]`, `-t`: Shows a multi-day historical timeline table (default: 7 days).
- `--generate [DATE]`, `-g`: Recomputes and persists the report in PostgreSQL and `~/.local/state/just3ws/daily_reports/`.
- `--backfill [DAYS]`, `-b`: Backfills historical daily reports.
- `--json`, `-j`: Emits report data as JSON.

### 19. `mp-sentiment` (alias: `mp-classify`)

Inspects the two-pronged cognitive analyzer (`SentimentInsightClassifierService`) for affective tone (mindfulness review) and pinnable takeaway insights.

- `mp sentiment`: Summary overview across transcribed assets.
- `--flagged`, `-f`: Lists assets flagged for mindfulness review (frustration, agitation, or high cognitive friction).
- `--insights`, `-i`: Lists assets with extracted pinnable insights and social hooks.
- `mp sentiment <ID_OR_FILENAME>`: Deep-dive inspection of an asset's tone scores, delivery tempo (WPM), friction excerpts, and ready-to-pin YouTube comment.
- `--backfill`, `-b`: Backfills cognitive analysis across transcribed assets.
- `--json`, `-j`: Outputs analysis in JSON format.

### 20. `mp-youtube`

Audits outbound YouTube Data API v3 request logs (`~/.local/state/just3ws/youtube_requests.jsonl`), latency distributions, and quota consumption patterns.

- `mp youtube`: Displays 7-day summary, quota breakdown, and recent requests.
- `--stats [DAYS]`, `-s`: Detailed statistical breakdown and bottleneck analysis.
- `--recent [LIMIT]`, `-r`: Tabular log of recent outbound API calls.
- `--errors`, `-e`: Filters to failed or HTTP 403 quota-blocked requests.
- `--operation OP`, `-o`: Filters by specific operation (`upload_video`, `upload_caption`, `add_playlist_item`, `update_video`, `get_video`).
- `--tail`, `-f`: Streams live outbound YouTube API requests.
- `--json`, `-j`: Outputs telemetry as JSON.

### 21. `mp-inventory`

Audits the catalog manifest across database and storage tiers, cross-references external video folders, and promotes staged recordings.

- `mp inventory manifest [--tsv|--csv|--json] [--status STATUS] [--target SLUG]`: Exports or displays the full system catalog.
- `mp inventory check <SOURCE_DIR> [--unseen-only] [--tsv|--csv|--json]`: Compares a directory of recordings against the pipeline catalog (`unseen`, `in_pipeline`, `processed`, `collision`, `errored`).
- `mp inventory stage [FILENAME|--all]`: Promotes verified recordings from `staged/` into `hydrating/` via `StagingPromotionService`.
- `mp inventory retry <FILENAME_OR_ID>`: Queues a failed or blocked asset for on-demand hydration.

### 22. `mp-metadata`

Inspects, edits, and propagates local sidecar metadata (`title`, `description`, `tags`, `privacy`, `evergreen`) to YouTube without re-uploading video bytes.

- `mp metadata show <ID_OR_FILENAME>`: Displays current metadata and sidecar path.
- `mp metadata edit <ID_OR_FILENAME>`: Opens metadata in `$EDITOR`, validates constraints, and saves locally (with `--push` to update YouTube immediately).
- `mp metadata push <ID_OR_FILENAME>`: Pushes local metadata to YouTube via `videos.update`.
- `mp metadata pull <ID_OR_FILENAME>`: Refreshes local metadata from the remote YouTube snippet.
