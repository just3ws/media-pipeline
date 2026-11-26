# Publishing and Editorial Queue Control Specification

- **Status:** Proposed
- **Scope:** Product and interaction contract only. No implementation or operational state changes are included.
- **Owner:** Media Pipeline operator
- **Date:** 2026-11-25

## 1. Problem

The pipeline has a scheduled daily activity report and a round-robin publisher, but no single operator-facing sequence that represents both video publication and remote editorial updates. The existing report is useful for health and history; it is not an editable queue. Publication candidates are selected from `enriched` assets by target, while metadata changes can be pushed directly through individual tools. This makes it difficult to answer, at a glance:

- What is waiting, what is currently running, and why?
- What was published or updated in the last 24 hours?
- What is planned next, in what order, and what is likely to delay it?
- Which title, description, language, privacy, or disclosure changes are pending remotely?
- How can the operator safely change priority, add work, or cancel work?

## 2. Goals

1. Produce a readable morning report with a rolling 24-hour activity window and a clear forward queue.
2. Provide one ordered timeline for video publishes and editorial updates.
3. Let the operator reorder queued work, add eligible work, revise a pending metadata update, and cancel queued work.
4. Explain every hold with the named guard, the observed evidence, and the action that can resolve it.
5. Preserve quota-aware dispatch, existing publication safety checks, idempotency, and a durable audit history.
6. Make manual queue order authoritative while allowing the system to explain what that means for fairness and timing.

## 3. Non-goals

- Replacing YouTube Studio or the existing media asset record as the canonical source for remote video state.
- Bypassing consent, rights, identity, exact-hash, AI disclosure, title, or other configured publication guards.
- Automatically changing remote privacy, AI disclosure, or other metadata without a visible queued operation and confirmation.
- Promising exact publication times. YouTube quota, rate limits, worker health, and upstream processing affect completion times.
- Replacing the existing operations cockpit, Mission Control, or detailed historical reports.
- Automatically promoting rotated Ramblin' & Amblin' episodes to evergreen. That remains an explicit editorial decision.

## 4. Product contract

### 4.1 Queue item types

The queue is a single ordered sequence containing typed work items:

| Type | Meaning | Example |
|---|---|---|
| `publish_video` | Upload an eligible local asset and apply its configured target defaults | Publish an enriched Phalanx Duel short |
| `update_video_metadata` | Apply a reviewed desired-state diff to an existing YouTube video | Correct a title, set English (United States), or apply AI-use disclosure |

The UI may group rows into completed, active, ready, waiting, and canceled sections, but the active forward work has one deterministic order. A user may move queued rows across targets and operation types. The queue must not imply that a row is publishable merely because it appears in it.

### 4.2 Item states

| State | Meaning |
|---|---|
| `queued` | Explicitly ordered and awaiting dispatch or further evaluation |
| `ready` | Required guards pass and the item may dispatch when it reaches the head and capacity is available |
| `waiting_guard` | A named guard prevents dispatch; no automatic retry until relevant evidence or policy changes |
| `waiting_quota` | Eligible, but current quota or cooldown prevents dispatch |
| `in_progress` | A worker owns the operation; reorder/cancel is restricted by its execution boundary |
| `reconciliation_required` | Remote outcome is uncertain; verify remote state before retrying |
| `completed` | Remote operation was confirmed and local state reconciled |
| `canceled` | Operator removed the queued operation before its irreversible boundary |
| `failed` | Operation failed with a classified error and retry guidance |

`waiting_guard` must include one or more structured blockers, not a generic editorial hold. Each blocker includes a stable guard key, plain-language explanation, evidence reference, whether it is blocking, and the next supported action. Example: `title_review.required`: “Title review is required because the asset has no usable transcript and the title is still the capture default.”

### 4.3 Queue ordering and scheduling

- Store a canonical integer position with a uniqueness/serialization strategy so simultaneous reorder operations cannot produce duplicate or ambiguous order.
- Optional `scheduled_at` is a not-before time. Items without one are eligible as soon as they reach the head and pass guards/capacity checks.
- Position determines priority; `scheduled_at` determines earliest dispatch. A future item at the head should not block eligible work behind it unless the operator explicitly pins it as a blocking sequence item. Default behavior should skip future rows and clearly show that decision.
- Manual order supersedes the current round-robin selection for queued items. Fairness becomes an advisory signal, not an invisible reorder. The UI may flag a long-waiting target but must not silently change operator order.
- No queue mutation may retroactively change already completed operations or reorder an item currently in the irreversible remote request phase.

### 4.4 Guards and operator control

The queue is a control surface, not a guard bypass. A blocked row remains visible with precise reasoning and available remediation. Reordering a held item changes its position only; it does not clear the hold. Existing target policy and asset-level policy remain authoritative. Any explicit override remains a separately named, auditable action with its current evidence requirements.

### 4.5 Editorial changes

An editorial item stores a versioned desired-state payload and a before/after diff. Supported fields should include title, description, tags, language, privacy, and YouTube synthetic-media disclosure, subject to the current API/client capabilities. Local edits do not become remote updates until a queued operation is confirmed and dispatched. If the local asset changes after enqueue, show a stale-payload warning and require refresh/review before dispatch.

Pending metadata edits for the same asset should be coalesced into one desired state when not yet in progress. Preserve each edit in the audit history. If a metadata update is already running, a new edit becomes a subsequent queue item.

### 4.6 Quota and availability

- Estimate endpoint cost at enqueue and refresh the estimate at dispatch from the configured quota-cost source.
- Show remaining units, upload-call budget where applicable, cooldown/reset time, and the queue items affected.
- Quota is checked both when adding/reordering and immediately before dispatch. A stale estimate never authorizes a call.
- A quota hold does not consume queue position or mark the asset failed. The report and queue provide a best-effort ETA only when rate and reset information support one; otherwise show “unknown”.
- The queue must not turn a quota wait into a rapid retry loop.

## 5. Morning report

### 5.1 Delivery and window

Generate the report every morning at 6:00 a.m. America/Chicago, using the existing `DailyActivityReportJob` schedule. The operator view shows the exact start and end timestamps and a rolling 24-hour window ending at report generation. The current morning-cycle report window is 6:00 a.m. to 6:00 a.m.; retain that cadence while making the exact window prominent. A late or missed run should produce a catch-up report and label its actual generation time.

The report is a snapshot. Its queue section records queue state as of `generated_at`; the linked queue workspace always shows current live state.

### 5.2 Required sections

1. **At a glance:** published, metadata updates completed, active, ready, held, quota-waiting, failed, and canceled counts.
2. **Completed in the last 24 hours:** timestamp, target, asset/video, operation, resulting title or changed fields, and remote confirmation status.
3. **Forward timeline:** ordered queue items with target, operation, planned/earliest time, state, exact blocker or quota reason, and estimated quota cost.
4. **Needs attention:** named guards, failed items, uncertain remote outcomes, stale desired-state payloads, and missing local/remote reconciliation.
5. **Capacity and health:** quota remaining/reset, dispatcher and worker health, last successful operation, and any known service warning.
6. **Operator controls:** links to open the live queue, inspect an item, and export the report as Markdown or CSV. Mutations happen in the live queue, not the immutable report snapshot.

Every row links to the asset and queue item. “Published” means a confirmed remote video insertion; “metadata updated” means a successful remote update response followed by local reconciliation. Do not count an upload attempt as publication.

## 6. Screen structure and sequence

### Screen 1: Morning publishing report

**Purpose:** Read the system’s state without taking an action.

**Layout, top to bottom:**

1. Header with report date, exact 24-hour window, generated-at time, and freshness badge.
2. Summary counts for completed, queued, active, waiting, and failed work.
3. “Went out” list for video publications and metadata updates, newest first or chronological toggle.
4. “Coming up” compact ordered timeline with next eligible item, upcoming items, and held rows inline.
5. “Needs attention” panel with named guard explanations and direct links.
6. Quota/worker health strip and export actions.

**Primary actions:** Open live queue; inspect a report row; download Markdown/CSV. This screen is read-only.

### Screen 2: Live publishing and editorial queue

**Purpose:** Reorder and manage future work.

**Layout:**

1. Sticky queue summary: pause state, last refresh, quota budget/reset, one-at-a-time WIP status, and counts by state.
2. Linear “Next up” timeline. Each row shows position, asset title, target, operation type, scheduled/not-before time, status, quota estimate, and blocker summary.
3. Inline row controls: move up, move down, drag handle with keyboard alternative, inspect, edit pending operation, cancel.
4. Filters for all/ready/held/quota wait/active/completed, target, operation, and date range. Filters never alter the underlying order.
5. Add-to-queue actions for eligible assets and metadata updates.

Rows in `in_progress` are visually and accessibly distinct. Reordering around them is allowed only if the worker’s claimed item retains its operation identity and no position race can duplicate or lose work.

### Screen 3: Queue item detail

**Purpose:** Explain exactly what will happen and why it can or cannot happen.

Display:

- Asset title, ID, target, source path/status, YouTube ID and current remote visibility when known.
- Operation summary, requested order/time, queue state, created/updated timestamps.
- For metadata: field-by-field before/after diff, payload version/hash, last local change, and remote sync state.
- Guard panel with stable guard name, plain-language explanation, evidence/date, blocking status, and allowed resolution actions.
- Quota estimate and current affordability/cooldown reason.
- Complete audit history: who/what created, reordered, edited, dispatched, completed, failed, retried, or canceled the item.

### Screen 4: Add or edit work

**Add video flow:**

1. Choose target and eligible asset, or open the form from an asset page.
2. Show asset status, target defaults, and all current guards before enqueue.
3. Choose “Add to end” or insert at a selected position; optionally set not-before time.
4. Review the resulting queue position, estimated quota, and blockers.
5. Confirm. A blocked item may be added for visibility, but it is labeled held and will not dispatch until the named guard is resolved.

**Add editorial update flow:**

1. Select an uploaded asset or video ID.
2. Edit supported fields and preview the complete diff, including language/privacy/disclosure where applicable.
3. Validate API field requirements and local title/review policy.
4. Show quota estimate, current remote/local drift, and whether this change will be coalesced with another queued edit.
5. Confirm enqueue; the operation remains pending until dispatched.

### Screen 5: Reorder, cancel, and conflict confirmation

- Move up/down applies immediately with an undo toast and audit event, or uses a small confirmation only when moving across a scheduled boundary or changing a pinned item.
- Drag-and-drop is optional; all actions must be keyboard accessible and work on a narrow mobile layout.
- Cancel removes the operation from future dispatch and leaves the media asset and remote video unchanged. It never deletes a file or video.
- If the item is in progress, explain the irreversible boundary. Before remote request start, offer cancellation if the worker supports cooperative cancellation. After request start or when outcome is uncertain, cancellation is unavailable; provide “reconcile status” instead.
- On concurrent edits/reorders, reject stale writes with a conflict message and refreshed queue. Never silently overwrite another operator action.

### Screen sequence

```mermaid
flowchart LR
  A[Morning report] --> B[Live queue]
  A --> C[Report item detail]
  B --> D[Queue item detail]
  B --> E[Add video]
  B --> F[Add editorial update]
  D --> B
  E --> B
  F --> B
```

## 7. Core user flows

### 7.1 Morning review and reprioritization

1. Open the current morning report and confirm its time window/freshness.
2. Read completed video and metadata work, then inspect “Coming up”.
3. Open the live queue, which reflects current rather than snapshot state.
4. Move a queued item up/down; see the resulting position and quota/hold status.
5. Confirm the timeline and audit event. Dispatch remains automatic under the existing quota and guard checks.

### 7.2 Resolve a held row

1. Open the row’s detail.
2. Read the named blocking guard and evidence.
3. Follow its supported action, such as supplying a real title or recording an authorized review decision.
4. Re-evaluate the item. If the guard clears, it becomes `ready` when eligible; its manually selected order remains intact.
5. If no supported action exists, the UI says what evidence or policy decision is missing. It must not offer a generic “approve all” control.

### 7.3 Queue a title or metadata correction

1. Open the uploaded asset and choose “Queue editorial update”.
2. Enter the corrected title and other intended fields.
3. Review local-to-remote diff and any title-review requirement.
4. Confirm enqueue. The morning report includes it in the forward timeline and later in the completed activity window.
5. On success, reconcile remote fields locally and close the queue item. On timeout/ambiguous response, mark `reconciliation_required` and read remote state before retrying.

### 7.4 Cancel work

1. Select cancel on a queued item.
2. Show impact: operation canceled, asset retained, remote video unchanged; for metadata updates, show the unapplied diff.
3. Confirm and write audit event.
4. If dispatch already crossed the irreversible boundary, explain why cancellation cannot be guaranteed and switch to reconciliation.

## 8. Proposed data and service structure

### 8.1 Persistent records

Introduce a `PublishingQueueItem` record (final naming subject to repository conventions) as the mutable work unit. Keep `DailyActivityReport` as an immutable snapshot, and retain `MediaAssetEvent` as event/audit evidence.

Proposed fields:

| Field | Purpose |
|---|---|
| `media_asset_id` | Asset being published or updated |
| `operation` | `publish_video` or `update_video_metadata` |
| `position` | Canonical ordering among active items |
| `scheduled_at` | Optional not-before time |
| `state` | Lifecycle state from section 4.2 |
| `desired_state` JSONB | Versioned target metadata for update operations |
| `desired_state_sha256` | Detect stale/tampered update payload |
| `guard_snapshot` JSONB | Structured evaluated blockers and evidence references |
| `quota_estimate` JSONB | Estimate and estimate timestamp, never dispatch authorization |
| `idempotency_key` | Prevent duplicate remote operation on retry/enqueue race |
| `lock_version` | Optimistic concurrency for reorder/edit |
| `started_at`, `completed_at`, `canceled_at` | Lifecycle timestamps |
| `last_error_code` | Stable, non-sensitive failure classification |
| `created_by`, `last_modified_by` | Operator/system provenance |

Add a separate append-only `PublishingQueueEvent` (or extend a proven existing audit event model if it can represent queue-specific mutations without ambiguity) for enqueue, reorder, payload edit, guard evaluation, dispatch claim, remote result, cancellation, retry, and reconciliation. Event payloads store safe IDs, changed field names, stable codes, and before/after hashes; avoid copying full private descriptions into logs.

Recommended constraints:

- Active publication uniqueness per asset: one nonterminal `publish_video` item per asset.
- Active metadata update coalescing per asset: at most one nonterminal, not-in-progress metadata item per asset; edits update its desired state and append an event.
- Unique idempotency key.
- Position serialization under a queue-level transaction/advisory lock or equivalent; reorder as one transaction.
- State transitions validated in model/service, not writable through generic mass assignment.

### 8.2 Services and jobs

- `PublishingQueueService`: enqueue, coalesce, reorder, cancel, and list operations in transactions.
- `PublishingQueueEvaluator`: resolve current asset/target/guard/quota state into structured row status and explanations. The guard result remains distinct from operator review decisions.
- `PublishingQueueDispatchJob`: claim the first eligible item, re-evaluate immediately, then dispatch to existing `PublishMediaAssetJob` or a metadata-update job.
- `UpdateVideoMetadataJob`: execute the versioned desired-state diff, respect quota, reconcile local state after remote success, and classify ambiguous outcomes.
- `DailyPublishingReportService` or an extension of `DailyActivityReportService`: capture completed queue operations and ordered forward queue snapshot at a defined generation timestamp.
- Existing `RoundRobinPublishSelectorService`: retain as a legacy candidate/fairness evaluator during migration, then stop making independent selections once all eligible dispatch is queue-backed. It must not race the new queue dispatcher.

### 8.3 Controller and route surface

Proposed web routes (names illustrative):

- `GET /publishing-queue` live sequence and filters.
- `GET /publishing-queue/items/:id` item detail.
- `POST /publishing-queue/items` enqueue publish/update operation.
- `PATCH /publishing-queue/items/:id` edit eligible queued payload or schedule.
- `POST /publishing-queue/items/:id/move` reorder.
- `POST /publishing-queue/items/:id/cancel` cancel.
- `POST /publishing-queue/items/:id/reconcile` read remote state and resolve uncertain outcome.
- `GET /reports/:id` remains the immutable report and receives a link to the live queue.

CLI and web actions should call the same service layer. A later CLI surface may add `bin/mp queue list|inspect|move|enqueue|cancel`, but it is not a prerequisite for the first web release unless operations access requires it.

## 9. Publication and metadata state transitions

```mermaid
stateDiagram-v2
  [*] --> queued
  queued --> ready: guards pass and time eligible
  queued --> waiting_guard: named blocking guard
  queued --> waiting_quota: quota unavailable
  ready --> waiting_guard: guard changed before claim
  ready --> waiting_quota: quota changed before claim
  ready --> in_progress: atomic claim
  waiting_guard --> ready: evidence changes and reevaluation passes
  waiting_quota --> ready: budget/cooldown clears
  in_progress --> completed: remote success and local reconciliation
  in_progress --> failed: definite operation failure
  in_progress --> reconciliation_required: remote outcome uncertain
  queued --> canceled: operator cancels
  ready --> canceled: operator cancels
  waiting_guard --> canceled: operator cancels
  waiting_quota --> canceled: operator cancels
  failed --> queued: explicit retry after classification
  reconciliation_required --> completed: remote state confirms success
  reconciliation_required --> queued: remote state confirms no operation
```

For `publish_video`, completion is remote video ID confirmed and local asset state reconciled. For `update_video_metadata`, completion is remote field update confirmed and local mirror/sidecar reconciliation completed. A timeout after request transmission is never treated as a definite failure until remote state is checked.

## 10. Notifications and accessibility

- Morning report is accessible through the existing report index and a dashboard entry point. Email/push delivery is a later channel decision; the first release should ensure the report is reliably generated and easy to open.
- Status is conveyed with text and icon, never color alone.
- Reordering supports keyboard buttons and announces the new position to assistive technology.
- Layout supports desktop and mobile without hiding the blocker reason or essential action.
- Report export is plain Markdown and CSV, consistent with current report formats.

## 11. Acceptance criteria

1. At 6:00 a.m. America/Chicago, a report is generated with an explicit, exact rolling-24-hour window and a queue snapshot timestamp.
2. The report separately counts confirmed video publications and confirmed metadata updates.
3. The live queue shows one stable ordered sequence of both operation types and current state.
4. Each held item displays a stable guard name, a concrete explanation, evidence reference, and supported next action.
5. The operator can reorder queued rows; refresh preserves the order and the audit log explains the change.
6. The operator can enqueue eligible videos and metadata diffs; local edits alone never trigger remote API calls.
7. The operator can cancel queued operations without deleting assets or changing remote videos.
8. In-progress and ambiguous remote operations cannot be incorrectly canceled/retried; reconciliation is available.
9. Queue changes cannot bypass publication guards, target policy, or quota admission.
10. Concurrent reorder/edit conflicts are detected and shown without lost updates.
11. The daily snapshot remains historically stable after later queue changes.
12. The existing round-robin dispatcher and new queue dispatcher cannot publish the same asset concurrently.

## 12. Open decisions for implementation review

These are intentionally proposed defaults, not blockers to accepting the product direction:

1. **Schedule model:** use manual position plus optional not-before time; do not promise exact publish timestamps.
2. **Morning report delivery:** first provide the reliable in-app report at 6:00 a.m.; add email/push only after confirming delivery preferences.
3. **Metadata scope:** begin with title, description, tags, language, privacy, and synthetic-media disclosure, with API-supported field requirements displayed before enqueue.
4. **Queue migration:** seed queue rows for existing enriched assets deterministically, preserving current target ordering as initial priority; do not auto-enqueue blocked assets as ready.
5. **Round-robin behavior:** preserve fairness as a visible advisory but honor operator order once a queue item exists.
6. **History retention:** keep completed/canceled items and events indefinitely in the database unless existing retention policy requires a defined archive.
