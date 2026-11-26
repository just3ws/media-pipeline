# Publishing and Editorial Queue Control Plan

- **Status:** Proposed, documentation only
- **Specification:** [Publishing and Editorial Queue Control Specification](../specs/publishing-editorial-queue-control-specification.md)
- **Date:** 2026-11-25

## Objective

Give the operator a dependable morning view of the last 24 hours and a live, manually controllable timeline for future video publications and editorial metadata updates. Keep the existing publication guards, quota controls, and remote-state reconciliation authoritative.

## Current system seams

- `DailyActivityReportJob` runs at 6:00 a.m. and delegates to `DailyActivityReportService`. Reports already persist queue counts, published assets, failures, quota activity, blockers, and Markdown/CSV exports. The daily report window is based on the morning cycle; the new report contract should expose an exact rolling-24-hour window and capture a forward queue snapshot.
- `ReportsController` provides historical report browsing, detail, and export. This is a good read-only home for the morning report.
- `PublishDispatchJob` runs every two minutes and asks `RoundRobinPublishSelectorService` for the next enriched asset. This is selection from current asset state, not a durable ordered queue.
- `YoutubeClient#update_video` performs remote metadata updates, and `bin/mp-metadata` supports immediate per-asset changes/push. There is no shared persistent editorial-update queue.
- The asset detail and operations surfaces already expose guard and operational actions. Queue item detail should link back to these sources rather than duplicate domain decisions.

## Proposed product structure

```mermaid
flowchart TB
  subgraph Read[Read and understand]
    R[Morning report snapshot]
    T[Live publishing timeline]
    D[Queue item detail and guard rationale]
  end
  subgraph Control[Operator control]
    P[Reorder queued items]
    V[Add video publication]
    M[Add or revise metadata update]
    C[Cancel queued operation]
  end
  subgraph Execution[Guarded execution]
    E[Re-evaluate guards and quota]
    W[PublishMediaAssetJob or metadata update job]
    Y[Remote confirmation and local reconciliation]
  end
  R --> T
  T --> D
  T --> P
  T --> V
  T --> M
  T --> C
  P --> E
  V --> E
  M --> E
  C --> T
  E --> W --> Y --> R
```

## Delivery phases

### Phase 0: Product and operational contract

1. Review and ratify the specification’s queue states, single-order semantics, cancellation boundary, report window, and metadata field scope.
2. Confirm whether the existing morning report should remain at 6:00 a.m. America/Chicago and whether in-app delivery is sufficient for the first release.
3. Inventory all dispatch entry points, including CLI and operations actions, and identify any direct metadata push path that must be redirected through the queue.
4. Define stable guard keys and user-facing explanation text by reusing existing guard service results where possible.

**Exit:** no route can publish or update a video outside the agreed queue/guard/quota contract, or documented exceptions remain explicit.

### Phase 1: Queue domain and audit foundation

1. Add the durable queue-item and append-only queue-event schema, indexes, state validation, idempotency, and optimistic concurrency.
2. Implement `PublishingQueueService` for enqueue, coalesce, move, cancel, and history.
3. Implement `PublishingQueueEvaluator` to report eligibility and structured blockers without mutating review decisions.
4. Seed eligible enriched assets into the queue with deterministic initial order derived from the current target ring and FIFO ordering. Keep held assets visible only if explicitly enqueued; they must retain their blocking state.
5. Add read-only list/detail query surfaces and reconcile counts against current asset state.

**Exit:** queue state survives restarts; duplicate active work is prevented; enqueue/move/cancel events are auditable; no remote operations are dispatched by this phase.

### Phase 2: Unified dispatch cutover

1. Make the queue dispatcher the single publication lane and keep the current one-item WIP limit.
2. Atomically claim the first eligible row; re-evaluate target policy, asset guards, scheduled time, and quota immediately before job dispatch.
3. Route publication rows to existing `PublishMediaAssetJob` and bind completion/failure back to the same queue item.
4. Disable or adapt the independent round-robin dispatch path so it cannot race queue-backed work. Preserve its target ordering as seed priority/fairness diagnostics only.
5. Handle retry, cooldown, failed job, and uncertain remote outcomes without duplicate upload.

**Exit:** one authoritative queue controls video publication, and a focused operational rehearsal proves no duplicate dispatch during worker restart/retry.

### Phase 3: Editorial update lane

1. Define a versioned metadata desired-state schema and field-level validation.
2. Add enqueue/edit/coalesce behavior with visible before/after diffs and stale-payload detection.
3. Implement a metadata update job using `YoutubeClient#update_video`, current quota configuration, idempotency, and safe remote reconciliation.
4. Redirect or deprecate direct `bin/mp-metadata --push` execution so the CLI creates/dispatches a queue item through the same service. Preserve an explicit emergency path only if operations require it, with audit and the same guards.
5. Ensure AI disclosure and privacy updates are explicit desired fields, never inferred solely from playlist defaults after upload.

**Exit:** title corrections and other editorial updates can be queued, ordered beside uploads, and confirmed without immediate hidden API calls.

### Phase 4: Morning report and history

1. Extend the report snapshot with confirmed queue completions by operation type and the ordered forward queue as of generation.
2. Make the window exact and visible; support missed-run catch-up without duplicate canonical reports.
3. Add links from report rows to queue item and media asset.
4. Retain current Markdown/CSV exports and add the queue timeline to both.
5. Add report freshness, queue snapshot time, quota reset, and service health summary.

**Exit:** morning report can answer what completed, what is next, what is blocked, and why, using only local data unless a separate remote check is explicitly requested.

### Phase 5: Operator UI

1. Add report entry point to the dashboard/navigation.
2. Build read-only report sections first, then the live ordered timeline.
3. Add item detail with guard evidence and metadata diff.
4. Add keyboard-accessible move up/down, add video, add metadata update, edit pending update, and cancel flows.
5. Add concurrency conflict and in-progress boundary messages.
6. Add responsive layout and status semantics that do not rely on color alone.

**Exit:** operator can complete the morning review and queue-control flows on desktop and mobile, with every mutation reflected in the audit history.

### Phase 6: Verification, rollout, and cleanup

1. Validate ordering/state transitions, duplicate prevention, guard preservation, quota admission, idempotency, remote timeout reconciliation, and report window boundaries.
2. Run a dry-run against the current catalog and compare the proposed seeded sequence with today’s round-robin candidate order.
3. Roll out read-only timeline first; compare its counts with current queue/status surfaces.
4. Enable queue-backed publication for a small target set, then migrate all targets after confirming no duplicate dispatch or ordering drift.
5. Enable metadata updates after publish lane stabilization.
6. Remove obsolete independent dispatch/push routes only after all callers use the queue service.

## Screen-by-screen build sequence

| Order | Screen | First release behavior | Depends on |
|---:|---|---|---|
| 1 | Morning report | Read-only 24-hour summary and queue snapshot | Report contract and queue read model |
| 2 | Live timeline | Ordered list, state/filter display, no mutations | Queue schema and evaluator |
| 3 | Item detail | Guard explanation, metadata diff, audit history | Structured blockers/events |
| 4 | Reorder controls | Move up/down, confirmation, undo, conflict handling | Transactional position service |
| 5 | Add video | Eligibility review, position choice, enqueue | Publish queue service |
| 6 | Add/edit metadata | Field diff, validation, quota estimate, coalesce | Metadata desired-state lane |
| 7 | Cancel/reconcile | Safe cancel before boundary; remote read after uncertainty | Worker lifecycle integration |
| 8 | History/export polish | Completed operations alongside reports, Markdown/CSV | Completion events and report integration |

## Key technical decisions

- **One ordered queue, typed work:** publish and metadata operations compete in the same visible order, while each uses its own job and completion rules.
- **Manual sequence is authoritative:** preserve initial round-robin ordering for migration, but do not silently reshuffle after operator changes.
- **Guards are explainable and non-bypassable:** queue operations can reveal or resolve a guard through its domain flow; position and enqueue actions never constitute approval.
- **Report is a snapshot; queue is live:** do not mutate an old report when the operator changes current order.
- **Remote outcome uncertainty is a first-class state:** read remote state before retrying a request that may have succeeded.
- **Cancel means cancel the operation:** never delete or privatize a video as a side effect of removing it from the queue.
- **Local-first rendering:** report generation and timeline refresh use local records; external API reads are separate, quota-visible reconciliation actions.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| Existing dispatcher races the new queue | Single concurrency key and explicit cutover; do not run both selectors as dispatch authorities |
| Reorder causes duplicate or lost positions | Transactional reorder with queue lock, optimistic version, and audit event |
| User thinks adding a held item clears its hold | Show blockers before confirmation and preserve `waiting_guard` state |
| Quota cost is stale | Recheck live quota immediately before remote call; display estimates as estimates |
| Timeout causes duplicate upload/update | `reconciliation_required`, idempotency, and remote-state check before retry |
| Local metadata changes after enqueue | Hash/version payload; warn and require refresh/review |
| One delayed item blocks unrelated work | Default to skip future `scheduled_at` items; make pinned blocking sequence explicit |
| Report shows stale queue as current | Prominent snapshot timestamp and link to live queue |

## Deferred decisions

- Email, push, or calendar delivery for the morning report.
- Exact-time scheduling versus not-before scheduling.
- Whether mobile drag-and-drop is needed beyond accessible move controls.
- Long-term archive/retention policy for completed queue records.
- Whether an optional target fairness warning should be shown inline or only in queue diagnostics.

## Definition of ready for implementation

- [ ] Product contract and screen sequence reviewed.
- [ ] Queue item states and cancel/reconciliation boundaries agreed.
- [ ] Existing dispatch and metadata mutation entry points inventoried.
- [ ] Target-specific guard explanation mapping is complete.
- [ ] Migration seed order is demonstrated in dry-run.
- [ ] Report’s rolling 24-hour window and snapshot semantics are accepted.
- [ ] Rollout and rollback strategy prevents two simultaneous dispatch authorities.
