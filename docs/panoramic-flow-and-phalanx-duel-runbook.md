# Panoramic process map and Phalanx Duel runbook

This document is the operational companion to [`Panoramic View`](panoramic-view.md).
The executable inventory is `PanoramicFlowPillar::FLOW_CATALOG` in
`app/services/panoramic_flow_pillar.rb`; the versioned media and transcription
checkpoint graphs are in `config/panoramic_flows/`. The catalog describes
declared architecture. A run and its normalized observations are the evidence
that a process actually executed.

## Process beginning, coordination, and terminal outcomes

```mermaid
flowchart LR
  A[HTTP / GraphQL / MCP / CLI / schedule / subprocess / file drop] --> B[Boundary + actor + intent + trigger]
  B --> C[PanoramicRun journey / correlation / causation]
  C --> D[Ingress observation + code location + trace context]
  D --> E[Jobs / services / state transitions / external effectors]
  E --> F{Policy and health gates}
  F -->|continue| G[Handoff / egress observation]
  G --> H[Next layer, queue, or external sink]
  F -->|hold / defer| I[Held run + reason + recovery boundary]
  E -->|exception / rejected effect| J[Error observation + PipelineErrorOccurrence]
  H --> K[Terminal completed / canceled / duplicate / interrupted]
  I --> K
  J --> L[Terminal failed]
```

The controller, GraphQL mutation base, MCP server, jobs, subprocess wrapper,
and command or recurring-job entry points supply surface context. The run
identity binds asynchronous handoffs. `PanoramicTrailService` writes the start
boundary, checkpoints, paired egress/error boundaries, terminal status, and
normalized observations. Instrumentation persistence is atomic; a failed start
or checkpoint raises `EvidencePersistenceError` instead of silently treating
the path as proven. `PipelineErrorOccurrence` retains a privacy-safe durable
error reference.

Every wrapped HTTP, GraphQL, MCP, and job interaction also writes append-only
`PanoramicBoundaryEvent` ingress and terminal rows. A successful wrapper writes
an egress row; an exception writes an error row with the exception class only.
The pair UUID links the start to its terminal row, and a terminal row links to
the Panoramic run when one exists. If the terminal write fails after ingress,
the matrix reports an unclosed interaction. This evidence records that the
surface handler returned; it does not substitute for a verified external
effect or a successful run terminal.

HTTP wrappers classify status codes below 400 as handler egress and 4xx/5xx as
handler error. Subprocess wrappers use their supplied success predicate, so a
non-exception failed result appears as an error boundary. Handler completion and
process completion are separate facts.

`PanoramicRun.flow_id` identifies the versioned workflow contract (for example
`media-publication.v3`). `surface_flow_id` identifies the discrete coordinating
flow from the 18-flow pillar catalog. `PanoramicObservation.surface_flow_id`
and `surface` record the flow and transport that emitted each individual
boundary. This distinction lets a single asset journey show staging, hydration,
enrichment, dispatch, and publication evidence without conflating those units
with the overarching media contract.

## Declared flow inventory

The table lists the declared initiating surfaces, key process sequence, normal
exit, and off-ramp/error locations. The `/panoramic` evidence matrix additionally
shows the URI-level ingress, egress, hold, and error contract for every flow.
The live matrix is the operational source for counts and evidence states.

| Flow | Entry surfaces | Key codepoint sequence | Success / egress | Hold and error points |
|---|---|---|---|---|
| `staging-promotion.v1` | `OperationsController` promotion routes; `mp-drive`; staged maildir | inspect staged item, deduplicate, move to hydrating, enqueue hydration | Solid Queue hydration handoff | retain staged item, 422 response |
| `intake-scan.v1` | `ScanIntakeQueuesJob`; HTTP scan; `triggerScan`; MCP scan; `mp-scan`; recurring scan | quota unblock, corrupt scan, WIP/disk checks, stability probe, enqueue hydration | hydration job | corrupt quarantine, pending queue, pipeline error ledger |
| `media-hydration.v1` | `HydrateMediaAssetJob` | coordinated copy, ffprobe, SHA-256 identity, queue transition, enqueue enrichment | enrichment job and pending queue | failed queue, duplicate queue, pipeline error ledger |
| `media-enrichment.v1` | `EnrichMediaAssetJob`, `ProcessMediaAssetJob`; `mp-classify`, `mp-sentiment` | stage media, extract metadata/audio, fast STT, grade, index, apply policy gates | enriched queue and dispatch job | editorial blocked queue, failed queue, exhausted retries |
| `publish-dispatch.v1` | recurring `PublishDispatchJob`; operator publish route; `mp-quota` | unblock quota, reconcile orphaned publish, WIP check, round-robin selection, quota preflight | enqueue publication job | quota ledger, failed asset state |
| `youtube-publication.v1` | `PublishMediaAssetJob` | publication guard, quota gate, audio conditioning, resumable upload, captions/playlists, archive, site sync, post-publish hooks | YouTube video, processed queue, site metadata | blocked queue, quota ledger, retry exhaustion, failed queue |
| `editorial-governance.v1` | media asset review/edit routes; GraphQL `updateMediaAsset`; `mp-review`, `mp-titles`, `mp-metadata` | validate checks, persist review/override, release blocked item, propagate metadata | enriched queue, dispatch, YouTube metadata update | blocked queue and recorded review reason |
| `lifecycle-control.v1` | cancel/restore/reprocess/recover routes; GraphQL `retryAsset`; MCP retry; `mp-retry`, `mp-recover`, `mp-reconcile` | lock asset, mutate lifecycle, move queue, dispatch recovery | canceled/duplicate terminal or recovery job | blocked queue and pipeline error ledger |
| `ztranscribe.v1` | child subprocess from enrichment or canonical enqueue | route input, Metal Whisper, confidence gate, clean boundaries, optional distillation/index | fast or canonical subprocess completion | STT error and Context Engine ingest error; child run remains separate |
| `cockpit-transcription.v1` | transcription create/update/preflight routes; `TranscribeMediaJob` | validate source, stage scratch, run engine, persist artifacts | completed transcription job | failed transcription job, pipeline error ledger |
| `episode-synthesis.v1` | recurring episode cycle; episode source/workbench routes; `mp-episode-*` | public source draw, privacy scan, research, package review, narration, render, stage | staged bundle and completed cycle | held cycle and error ledger |
| `clip-montage.v1` | recurring extraction; `mp-clip-montage` | discover public VTTs, select manifest, render vertical short, stage/promote | staged short and completed manifest | held manifest and error ledger |
| `youtube-datalake-sync.v1` | recurring sync; operations sync route; `mp-datalake`, `mp-youtube` | quota reserve, fetch owned playlists/videos, upsert, snapshot | `youtube_videos` and snapshots | quota ledger and error ledger |
| `drift-reconciliation.v1` | metadata jobs; target sync routes; GraphQL `syncTargets`; `mp-sync`, `mp-playlists`, recovery CLIs | load canonical targets, diff catalog/remote, reconcile metadata/site | media target, YouTube, and site updates | quota ledger and error ledger |
| `ephemerality-sweep.v1` | recurring sweep; admin sweep route | evaluate horizon, transition privacy, deduplicate playlist items | YouTube privacy and playlist updates | quota ledger and error ledger |
| `drive-workspace-sync.v1` | recurring sync; `mp-sync-drive` | reconcile queue placement, render companion cards/cockpit, evict settled blocks | Drive workspace index | blocked queue and error ledger |
| `activity-reporting.v1` | recurring report; report routes; `mp-report`, `mp-export` | aggregate time window, persist report, stage Patreon digest | report row and digest | held digest and error ledger |
| `platform-hygiene.v1` | recurring SLO/maintenance jobs; error/admin routes; `mp-backup`, `mp-errors`, `mp-service` | evaluate SLO or maintenance action, persist hygiene state | SLO evaluation or resolved error | pipeline error occurrence ledger |

### Surface census and evidence state semantics

`PanoramicFlowPillar.census` compares discovered Rails jobs, mutating routes,
GraphQL mutations, and MCP write tools to declared mappings. CLI commands,
recurring schedules, subprocess invocations, and file-drop boundaries are
listed in each flow contract and shown in the matrix; their listing alone is
not runtime discovery. An unmapped discovered surface is an implementation gap.

The `/panoramic` matrix uses these distinct states:

| State | Meaning |
|---|---|
| `observed` | One or more durable `PanoramicBoundaryEvent` rows with this role exist for the flow. |
| `observed_zero` | At least one boundary interaction exists for the flow, but none with this role. A zero is actual measured absence in the sample. |
| `mapped_but_unobserved` | The catalog declares the flow, but there is no attributed boundary interaction to measure it. |
| `unavailable` | The evidence query could not run or the observation table is unavailable. Do not infer zero or success. |

Interaction count and `unclosed_interactions` expose missing terminal evidence.
Run count and `runs_without_observations` expose incomplete trails. The error
ledger count is separate from error-boundary event count. A
completed status means the recorded contract reached its completion rule; it
does not establish downstream external truth unless a boundary or reconciliation
check verifies that external effect.

### Evidence and implementation map

| Concern | Primary implementation | Durable evidence / view |
|---|---|---|
| Flow contracts and declared entrypoints | `app/services/panoramic_flow_pillar.rb` | `/panoramic` census and evidence matrix |
| HTTP process entry and completion | `app/controllers/application_controller.rb` | Panoramic run and entry/terminal observations |
| GraphQL process entry | `app/graphql/mutations/base_mutation.rb` | Run and observations with GraphQL surface context |
| MCP process entry | `app/services/media_pipeline_mcp_server.rb` | Run and observations with tool context |
| Job handoff / causation | `app/jobs/application_job.rb` | `panoramic_runs`, `panoramic_observations` |
| Surface ingress and terminal evidence | `app/services/panoramic_flow_pillar.rb` | `panoramic_boundary_events` carries paired ingress/egress/error boundaries and optional run link; `/panoramic/:run_id` and `/panoramic/graph.json` expose linked surface boundaries |
| Boundary and checkpoint persistence | `app/services/panoramic_trail_service.rb` | `panoramic_runs`, `panoramic_observations`, legacy `media_asset_events`; `surface_flow_id` and `surface` locate each observation in the coordinating layer |
| Error occurrence ledger | `app/models/pipeline_error_occurrence.rb`, `app/models/pipeline_error.rb` | `pipeline_error_occurrences`; append-only and parent-delete restricted |
| Query and run details | `app/services/panoramic_run_query_service.rb`, `app/controllers/panoramic_controller.rb` | `/panoramic/:run_id`, JSON representation |
| 3D topology API | `app/services/panoramic_orbit_topology_service.rb` | `/panoramic/graph.json`; flow matrix and run evidence status |
| Formal contracts and docs build | `docs/proofs/`, `docs/diagrams/`, `rake docs:*` | proof report, conformance ledger, generated diagrams |

Do not equate contract declaration, a green census, a successful HTTP response,
or a `completed` database row with end-to-end proof. Verify the actual run,
paired boundaries, terminal observation, external effect, and reconciliation
evidence appropriate to the flow.

## Phalanx Duel release runbook

Apply this map to each Phalanx Duel master and each generated short. Do not
promote a batch based only on filenames, a green census, or a prior asset's
result.

1. Confirm source identity before promotion: expected release/episode number,
   filename, SHA-256, supplied captions, title/description, and target. Resolve
   filename collisions against existing processed assets and preserve originals.
2. Use the staging-promotion and intake flows to promote the approved bundle.
   Capture the run ID, journey ID, ingress UUID, initiating surface, and source
   queue boundary.
3. Follow the same journey through hydration and enrichment. Check the content
   hash, media probe, transcription outputs, AV grade, policy decision, and
   queue handoff. A hold is a terminal review outcome, not an upload failure.
4. Before publication, inspect editorial clearance, public privacy intent,
   companion description/captions, playlist assignment, and the quota preflight.
   Respect quota deferral and preserve the enriched queue state.
5. Follow `PublishMediaAssetJob` through resumable upload, returned YouTube ID,
   playlist/caption sync, Drive archive move and byte parity, site sync, and
   post-publish hooks. Reconcile the YouTube datalake and site catalog before
   calling release successful.
6. If any boundary is absent, open the run detail and inspect declared versus
   observed codepoints, child subprocess runs, error occurrences, gate reason,
   paired ingress/egress IDs, and the last persisted checkpoint. A trail with
   missing observations is incomplete evidence. Retry or recover only through
   the documented lifecycle control path so causation stays linked.
7. Record per-asset outcomes and run IDs in the Phalanx release notes. Keep
   held, deferred, failed, canceled, duplicate, and completed counts separate.

For a release batch, success means every intended item has an identified source,
a complete observed path or explicit hold/defer outcome, verified publication
state where applicable, and reconciled downstream metadata. Aggregate counts
must tie back to individual assets and their Panoramic journeys.
