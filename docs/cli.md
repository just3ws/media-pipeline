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
  - mp-episode-package-validate
  - mp-episode-artifact-screen
  - mp-episode-catalog-refresh
  - mp-episode-render
  - mp-episode-render-review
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
mp panoramic catalog
mp panoramic calibrate media-publication --flow media-publication.v3 --class operational
mp backup --list
mp verify
```

## Subcommands

### `mp-episode-package-validate`

Validates one source-grounded episode package supplied on standard input. The command reads no file paths and emits only a JSON validity flag plus stable error codes, so validation output does not repeat source text or private review notes.

```bash
mp-episode-package-validate < episode-package.json
mp-episode-package-validate --release-ready < episode-package.json
```

`--release-ready` requires an approved or staged package, all schema-defined review gates, and an exact match in the local `storage/episode-source-catalog.json`. Catalog membership must match source ID, canonical URL, kind, visibility, rights, and consent; the catalog itself must mark the entry public and approved. Content screening is recorded per source in the episode package and must be current for that package. Missing or invalid catalog data fails closed. This checks the snapshot and declared review state; it does not confirm a URL's current remote visibility, authenticate reviewers, inspect content for sensitive information, or replace the media asset's existing publication review and quota controls. Candidate packages carry the source-linked article and episode script plus automated scan state, separate pending human artifact/privacy/rights/editorial reviews, and provider/model provenance. The package validator checks each embedded article/script body against its SHA-256 and every claim locator against the declared source locator set. Release-ready validation requires clear human verification records for factual claims; interpretation claims must remain labeled as interpretations. A package passing this command is not, by itself, authorized for model input or publication.

### `mp-episode-artifact-screen`

Passes one local text artifact to the configured just3ws public-surface pattern scanner through stdin. The scanner emits finding IDs and risk categories only; neither command writes a report or returns excerpts. A clean scan means no configured patterns matched. It does not clear privacy, TMI, consent, rights, or publication review.

```bash
mp episode-artifact-screen < candidate.txt
```

The Rails process resolves its local `audit_public_surface.rb` scanner at startup; `JUST3WS_PUBLIC_SURFACE_SCANNER` can override that location. Missing or invalid scanner configuration fails closed. Any finding returns exit status 2 and requires local review. This interface is suitable for checking text before a model handoff; media, rendered frames, EXIF/GPS, guest consent, and contextual TMI still require their applicable reviews.

Programmatic provider calls must pass through `EpisodeModelInputGate.with_model_input`. The gate checks an approved public catalog record, clear rights and consent, a human source review bound to the exact content SHA-256, and a fresh no-pattern scan before yielding text to the provider callback. It exposes detector codes only and never reports privacy clearance. A clean pattern scan still requires the content-specific human review. The research provider uses this boundary; the workbench invokes that provider only after each selected source has a current exact-hash human content review.

The initial research services now provide a deterministic `EpisodeSourceDrawService` over approved public catalog entries and an `EpisodeResearchProvider` that screens the question and every selected source before using the loopback-configured local LLM. It screens the resulting draft before returning it, validates `docs/schemas/episode-research-result.v1.schema.json`, and rejects source IDs or locators not present in the selected inputs. Any returned draft still requires human review. Draw IDs bind the corpus snapshot, seed, filters, limit, and selected IDs. Valid draws are appended to the private `storage/episode-source-draws.jsonl` ledger with mode `0600`; the ledger stores only reproducibility metadata and source IDs, never questions or source content. Draws fail closed if the ledger cannot be written. The current catalog has no approved sources, so a live draw correctly returns `no_eligible_sources`. The mobile `/episode_workbench` connects these services to reviewed source content. Retrieved pages are reduced to heading-aware passages; each exposed passage locator includes the exact reviewed content SHA-256. The provider accepts only those exact locators, and the portable package validator rejects claim citations that do not match the source locator set. This yields a stable passage within that reviewed revision, not an assertion that the passage is true. Do not treat declaration fields in local JSON as authenticated human approvals.

The local operator can review public source eligibility at `/episode_sources`. A decision records visibility, rights, consent, a fixed `local_operator` reviewer label, and a structured hold reason. The page is available through the service's loopback binding and follows the existing local operator pattern; it does not authenticate an individual. Every decision changes the catalog snapshot, stale forms fail closed, and refresh cannot overwrite a concurrent review. After a source is explicitly approved for the intended use, the operator can retrieve its canonical just3ws HTML page for content review. Retrieval is host/path allowlisted, bounded, rejects redirects, extracts readable text, and runs the local pattern scanner before text is stored or shown. Scanner findings or failure discard the body and retain only source ID plus detector/error codes. Scanner-clean text is stored locally with mode `0600` and an exact SHA-256. The detail page requires a separate human audience-specific TMI review bound to that hash; a TMI hold removes the text and retains only the hash and redacted decision. `local_operator` remains self-declared, and this step does not authorize model input or publication. The mobile `/episode_workbench` calls the provider only after its reproducible draw resolves to exact-hash reviewed public article, interview, or public-video content. Candidate drafts remain in private local storage for human review; choosing “develop” only selects a candidate for separate fact-checking. Public GitHub repository roots remain metadata-only. Public repositories owned by `just3ws` carry a versioned rights authorization based on Mike Hall’s standing direction; third-party repositories are not auto-approved. An authorized repository can add a commit-pinned file and line-range source that inherits only that repository-rights decision. Confirm the applicable repository license, attribution, and exact passage before use; the passage still requires its own exact-hash content screening and audience review. After a candidate is explicitly selected for separate fact-checking, `EpisodeWritingProvider` gates the reviewed sources again and uses only the configured loopback model to write claim-linked article and script treatments. The package formatter adds citations and disclosure, rescans both final artifacts, and stores a private candidate; claim mapping and clean scans do not verify the prose. Reviewers can verify claims individually and record package privacy, rights, and editorial decisions against the current package hash. Each saved decision changes that hash; a privacy, rights, claim, or editorial hold removes article and script text. Selected candidates can be revised through a paired article/script form; preserve the AI disclosure, claim IDs, URLs, and passage locators. Both new artifacts are screened before storage, successful revisions reset factual and human release reviews, and flagged or stale submitted text is discarded without echo. After the required reviews pass, a separate “Approve for local rendering” action checks the current approved source-catalog snapshot and locks the package version; it does not stage or publish. Release-ready validation requires those reviews and claim verification. `mp episode-render` accepts a versioned local edit plan from stdin, validates every beat against the exact approved package hash, and uses only explicitly supplied media files inside the private render-input directory. It renders landscape anchor or vertical Short MP4s (15–180 seconds), merges hash-bound WebVTT sidecars, creates a thumbnail and phone preview, strips location-bearing metadata, and records output/source hashes in a private manifest. Every render remains `rendered_pending_media_review`; this command has no staging or publication action. A synthetic-narration beat requires an explicit matching disclosure in the approved package. Automated scans do not clear content-level TMI, rights, caption accuracy, or editorial review. Candidate packages are stored under a private mode-0700 directory with mode-0600 atomic records and hash-bound decisions. No Drive staging or publication occurs.

### `mp-episode-catalog-refresh`

Refreshes local candidate metadata from the public just3ws sitemap and GitHub's public repository endpoint. It imports public URLs, repository revision dates, GitHub-assigned topics, and immutable public HEAD commit references; it does not fetch page bodies, transcripts, issues, or source code. GitHub repository roots are typed as repositories, not files. The schema supports verified recording dates, transcript confidence, and evidence locators such as timecodes or commit/file/line ranges; refresh does not invent or populate those values. Site records start as candidates with rights pending; interview and public video consent also starts pending. Public repositories owned by `just3ws` receive rights approval under a narrow versioned owner policy; other repositories are excluded. Refresh preserves compatible source-level reviews for unchanged public records and marks sources missing from the new public indexes as removed. Content screening is not carried in the catalog: screen each selected source as part of its episode package. The local catalog is written with private file permissions.

```bash
mp episode-catalog-refresh
```

The refresh does not approve sources or establish reuse permission. Review and approve a source only after inspecting its content, intended use, consent, rights, and just3ws privacy guidance.

### `mp-episode-render`

Builds a private video review bundle from an approved package and a local render plan. The plan is strict JSON matching `docs/schemas/episode-render-plan.v1.schema.json`; each beat is keyed to the package storyboard and source ID. Local visual/audio inputs and caption files must be inside `storage/episode-render-inputs`, use a mode-`0700` input directory and mode-`0600` files, be regular non-symlink files, and match their SHA-256 values. Source footage and source images require a cleared package source; source footage/recordings require a public video or interview source and preserve the approved storyboard time range. A supplied caption sidecar must identify the exact audio/source media hash it describes.

```bash
mp episode-render --package-id episode-<24-hex> --package-sha256 <64-hex> < render-plan.json
```

The command prints only a status, bundle ID/hash, and stable error codes. The local bundle contains `episode.mp4`, `captions.vtt`, `thumbnail.jpg`, `phone-preview.mp4`, `metadata.json`, `manifest.json`, and `bundle.sha256`; directories use mode `0700` and files use mode `0600`. The manifest preserves storyboard and source locators without local file paths. Caption accuracy and all audio, frames, thumbnail, metadata, and location/privacy details still require final human media review. A clean pattern scan is not clearance. The command never stages or publishes a bundle; the existing media-pipeline editorial, identity, quota, and publication gates remain downstream.

`mp episode-render-review` records the final review against the exact sealed bundle. Review input is a strict JSON object with `decision`, the complete boolean checklist (`claim_context`, `audio_attribution`, `caption_accuracy`, `ai_disclosure`, `tmi_privacy`, `rights_consent`, `storyboard_context`, `frames_thumbnail`, and `metadata_location`), and `hold_code` (`null` for clear). The command requires `--confirm`. A clear record is written only when every checklist item is true and the approved package/catalog are still current. A hold moves the entire bundle to a private hold directory and records only a fixed hold code; it does not delete the media. The reviewer label is local and self-declared, not authenticated.

`mp episode-auto-render-review` applies the versioned unattended media policy only to the Ramblin' & AImblin' series and packages approved by its matching automated package policy. It checks the sealed output hashes, original-graphic/synthetic-narration scope, exact script-bound captions, private metadata and AI disclosure, H.264/AAC technical metadata, and a configured local contextual review of script/captions/metadata. Any unsupported treatment, missing scanner, review uncertainty, or mismatch holds. A clear result is stored as `reviewer_kind: automated` with the policy ID, output hashes, and evidence digest; it never impersonates or substitutes for a human review record. Other series remain on the human-review path.

```bash
mp episode-auto-render-review --bundle-id render-<24-hex> --bundle-sha256 <64-hex>
```

`mp episode-handoff` copies only a current package-approved and automated-media-reviewed bundle into the configured Drive `pending/` directory for the `ramblin-aimblin` target. The handoff includes the video, matching VTT, thumbnail, metadata, source manifest, and a YAML sidecar with the exact package, render, review, and article identities. The video enters normal media-pipeline hydration, content identity, title, quota, and YouTube dispatch. Its matching automated editorial record is created only after the pipeline verifies the local media hash and policy evidence. Every other series keeps its existing editorial-review path.

```bash
mp episode-handoff --bundle-id render-<24-hex> --bundle-sha256 <64-hex> --article-slug hall-pass-to-roam-the-ghost-of-cardboard-cutouts
```

### `mp-episode-pair-check`

Performs a read-only preflight for a paired article, anchor video, Shorts, and playlist. Input follows `docs/schemas/episode-pair-preflight.v1.schema.json` and binds the approved package hash, cleared render-bundle hash, video IDs, and human confirmation that each Short's Related video setting points to the anchor. The package and render review are revalidated; the built article must contain the exact video and playlist links, disclosure, sources, and Short links. After a separate `--confirm`, the command checks quota capacity and reads YouTube video/playlist state. Videos must remain private or unlisted during preflight; descriptions must contain the package disclosure and the anchor description must link to the article. A private, hash-bound result stores stable status and error codes under `storage/episode-pair-preflights`.

This command does not upload, edit privacy, change playlists, stage, publish, or verify the Short Related video setting through the API. The latter is a human attestation. It is a release preflight only; cross-system release and rollback are separate supervised actions.

```sh
mp episode-pair-check --confirm < preflight.json
```

```bash
mp episode-render-review --bundle-id render-<24-hex> --bundle-sha256 <64-hex> --confirm < review.json
```

A `human_media_review_clear` record means the local checklist was affirmatively completed. It is not a publication action; the later Drive/media-pipeline handoff must still revalidate package and bundle hashes and pass the existing editorial, identity, quota, and publication gates.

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

Model Context Protocol stdio server for LLM integration (backed by `MediaPipelineMcpServer` and `PipelineInquiryService`).
Exposes 14 inquiry and operational tools, 8 resources, and 3 prompts over JSON-RPC 2.0 (`2024-11-05`).

### 8a. `mp-inquire` (`mp ask`)

Unified read-only inquiry CLI sharing `PipelineInquiryService` with `mp-mcp`.
Supports human-readable output and `--json` across topics: `overview`, `videos`, `video`, `search`, `youtube`, `queues`, `blockages`, `targets`, `reports`, `health`, `capabilities`, and `context`.

### 8b. `mp-capabilities`

Emits the canonical capabilities and discovery manifest for external systems and agents (`--json`, `--section <name>`, `--check`).
Also served over HTTP at `GET /api/capabilities` and `GET /.well-known/media-pipeline-capabilities.json`.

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

- `mp panoramic catalog`: Validates and exports the versioned governance catalog as JSON. This is a read-only definition inventory; it does not export individual runtime executions or observations.
- `mp panoramic staged`: Verifies observed staged files against configured intake roots and maps them to logical staged boundaries. It is read-only; staged files have no Panoramic journey until promotion.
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

Membership moves for existing videos (operator-only):

- `mp playlists move --from PLAYLIST --to PLAYLIST VIDEO_ID...`: Adds each video to `--to` when absent, then deletes its item from `--from`.
- `mp playlists add --to PLAYLIST VIDEO_ID...` and `mp playlists remove --from PLAYLIST VIDEO_ID...`.
- `--ids-file PATH` reads IDs one per line (`#` comments allowed). `--json` emits the result.
- Dry run by default and makes no API calls. `--apply` changes YouTube. Memberships that are already correct are skipped.
- Before each video, the quota ledger must cover its worst case (add 51, remove 51, move 102 units). Otherwise the command stops cleanly, exits 0, and prints the remaining IDs to rerun after reset. An API error stops with exit 1 and also prints remaining IDs.
- Matching local assets get `youtube_playlist_id` updated. The local series target is not changed: there is no supported retarget seam.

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

### 22. `mp-duplicates`

Builds a deterministic, read-only duplicate-evidence report. It never changes catalog state, deletes media, hydrates sources, or queues pipeline work.

- `mp duplicates [--level catalog|stored|filesystem|media] [--target SLUG] [--json]`: Finds candidate pairs from normalized filenames and stored matching fingerprints, then compares evidence up to the requested tier.
- `mp duplicates --ids ID[,ID]`: Finds candidates for one asset or compares an explicit pair.
- `mp duplicates --ids ID,ID --level hash --max-bytes N`: Compares SHA-256 only for two explicit, local, size-verified files and refuses if the combined byte count exceeds the declared read budget. Online-only sources are never hydrated. `--force-hash` overrides the high-confidence gate but not residency or budget checks.

### `mp blockages`

- `mp blockages`: Read-only, per-asset explanation of blocked/failed items and quota-wait assets, including whether they clear on a known event, concrete remediation, fired publication guards, and any narrowly available override.
- `mp blockages --ids ID[,ID]` / `--target SLUG`: Limit the report to selected assets or one target. `--json` emits machine-readable detail without transcript excerpts, GPS data, or filesystem paths.
- `mp report`: Daily reports include the same categorized blockage analysis. Editorial, title, identity, cancellation, and uncertain-upload holds remain normal review gates.
- Evidence tiers proceed from catalog fields, to already-stored duration/recording-time/safe metadata, to filesystem residency/size/timestamps, to safe `ffprobe` plus whitelisted `exiftool` metadata, to an explicitly budgeted full hash.
- The weighted score is a deterministic evidence rating, not a calibrated probability: normalized name +12, recorded size +18, target +2, catalog timestamps within 10 minutes +3, stored duration within 250 ms +12, stored recorded time within 2 seconds +10, stored format +3, encoder +2, model +2, bitrate within 1% +2, actual file size +15, filesystem modification times within 2 seconds +2, ffprobe stream layout +10, ffprobe duration +8, whitelisted ExifTool match +5. Conflicting size/duration/stream evidence applies documented negative points; final scores clamp to 0-100. Confidence bands are low 0-39, possible 40-64, strong 65-79, and high 80-100.
- At high confidence, media reads and full hashes are skipped unless `--force-hash` is supplied. Score-based same-media confidence is distinct from byte identity: only an equal SHA-256 confirms byte-identical content. The command reports evidence; it does not decide or apply deduplication.

### 23. `mp-metadata`

Inspects, edits, and propagates local sidecar metadata (`title`, `description`, `tags`, `privacy`, `evergreen`) to YouTube without re-uploading video bytes.

- `mp metadata show <ID_OR_FILENAME>`: Displays current metadata and sidecar path.
- `mp metadata edit <ID_OR_FILENAME>`: Opens metadata in `$EDITOR`, validates constraints, and saves locally (with `--push` to update YouTube immediately).
- `mp metadata push <ID_OR_FILENAME>`: Pushes local metadata to YouTube via `videos.update`.
- `mp metadata pull <ID_OR_FILENAME>`: Refreshes local metadata from the remote YouTube snippet.
