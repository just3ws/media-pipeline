---
title: Operator-Controlled Workflow Gates
slug: operator-controlled-workflow-gates
status: proposal
last_updated: "2026-11-06"
classification: internal_platform_documentation
---

# Operator-Controlled Workflow Gates

## Goal

Let media continue through quota-free preparation and transcription, then hold
at an operator-selected quality gate. The operator can inspect transcripts,
summaries, titles, and mindfulness findings before releasing work downstream.
Publication remains paced by YouTube quota and configured throughput limits.

The gate is a friction point in the conveyor: it lets upstream work finish and
collects completed assets until the operator releases the queue. It does not
cancel in-flight work or turn the entire pipeline off.

For end-to-end runtime evidence across these gates and component seams, see
[Panoramic View Tracer Harness](panoramic-view-tracer-harness.md). That plan
defines explicit entry, exit, and error tracker points and a repeatable,
test-playlist tracer round.

## Current behavior

The current workflow has a pre-processing `staged` hold, followed by automatic
intake, hydration, enrichment, and publication dispatch. `enriched` already
means prepared and awaiting publication, but the dispatcher automatically
selects eligible assets whenever its quota and publish slot allow. There is no
durable operator control to hold that boundary while preparation continues.

The current dispatcher uses one global queue across every target. It selects
the first `MediaAsset.publish_ready` record, ordered by `recorded_at`, then
`created_at`. It does not accept a batch or an asset allowlist. The selector
checks lifecycle status, not human approval: `generated` title state remains
eligible, while `review_required` is held. Approving one title-review group
does not scope dispatch to that group.

Publication completion and canonical transcript registration are separate.
The publish job can mark an asset `processed` after recording
`canonical_transcription_enqueue_failed`. The current event stores the child
exit result but not a sanitized failure category, so operators must not infer
a specific cause from the exit code alone.

`staged` should retain its existing meaning: an operator hold before
processing. A later quality hold belongs after useful processing feedback is
available.

## Proposed operating model

```mermaid
flowchart LR
  Intake["Intake and staged release"] --> Hydrate["Hydrate and verify"]
  Hydrate --> Process["Enrich, transcribe, classify"]
  Process --> ReviewGate{"Review gate"}
  ReviewGate -->|paused: hold enriched work| Held["Transcript and insight review"]
  Held -->|release queue| PublishGate{"Quota and rate gate"}
  ReviewGate -->|open| PublishGate
  PublishGate -->|capacity and quota available| Publish["Publish, caption, archive, sync"]
  Publish --> Done["Complete"]
```

The first implementation should put a durable, operator-controlled gate at the
existing `enriched` to publish-dispatch seam. It should allow every upstream
step to finish and preserve `enriched` as the visible waiting state. Do not add
a second asset status when the existing lifecycle state already identifies the
queue at this boundary.

Design the gate contract so later checkpoints can be added after hydration or
enrichment without duplicating policy in each caller. Add those checkpoints
only when their release semantics and held-state representation are clear.

### Pause and release semantics

- Pausing a gate prevents new downstream jobs from being dispatched.
- Work already running finishes and settles at the gate; pause never silently
  cancels an upload, transcription, or file operation.
- A release operation must show the exact ordered asset IDs and count it will
  release. User-directed batch release requires an explicit asset scope or an
  explicit confirmation to drain the complete global queue. Title generation
  state and human approval state must be shown separately.
- A title approval applies to its asset ID only. It must not implicitly
  authorize older or unrelated enriched assets in the global queue.
- Upstream work continues while the gate has capacity. A configurable
  high-water mark applies backpressure before local storage or queues become
  unsafe.
- Releasing a gate wakes the dispatcher and drains eligible work FIFO, subject
  to worker concurrency, disk headroom, quota reserve, and publish-rate limits.
- A restart preserves gate state. Repeated pause/release requests are
  idempotent and do not duplicate jobs.
- Emergency stop/cancel remains a distinct, explicit operation with separate
  recovery semantics.

The gate control and YouTube quota control are separate decisions. A gate can
hold publication even when quota is available; an open gate still cannot
dispatch a publish job without quota reservation and an available publish
slot. Pre-publication review and transcription consume no YouTube upload quota.

## Domain ownership and shared seams

- **Media Pipeline** owns asset preparation, review readiness, publication
  dispatch, gate state, and YouTube quota/rate policy.
- **ztranscribe** owns its durable source ledger, transcript, and transcription
  job state. Media Pipeline references that canonical record and surfaces its
  status; it does not copy or recreate transcription state to implement a
  publication hold.
- Publication status must not stand in for canonical transcript status. The
  cockpit and reports must show publication completion and transcript
  registration independently, including enqueue failure.
- One application service should own gate transitions and dispatch decisions.
  The cockpit, CLI, and MCP tools call that service instead of implementing
  their own state changes.
- Gate transitions emit durable audit events and structured telemetry with the
  gate, action, actor, queue counts, and outcome. Logs must not include
  transcript bodies, source filenames, cookie values, or credentials.
- External command failures preserve a sanitized category and exit status for
  diagnosis. Do not persist raw stderr when it may contain source metadata,
  URLs, credentials, or private content.
- Queue submission uses stable fingerprints and idempotent release so a retry
  or concurrent CLI/MCP request cannot dispatch the same asset twice.

## Operator surfaces

### Pipeline board

- Lay out stages from left to right in one horizontally scrollable canvas.
- Keep swimlanes side by side at fixed widths; prevent them from wrapping into
  stacked rows. Keep lane headers visible while scrolling.
- Show per-stage ready, running, held, failed, and oldest-item counts, with
  throughput and estimated wait where the data supports it.
- Render each gate as a visible boundary with its pause state, held count,
  reason, and last change time.
- Provide `Pause after this stage` and `Release held queue` actions at the
  boundary. Clearly distinguish gate holds from `staged`, `blocked`, and
  `failed` assets.
- Link review-ready assets to their media page and their canonical ztranscribe
  entry so transcript, summary, and mindfulness findings can be inspected
  before publication.

### CLI and MCP

Provide matching operations backed by the same application service:

- CLI: inspect gate status, pause a named gate, and release a paused gate.
- MCP: read gate/queue status and invoke the same pause/release operations.
- Responses include the gate name, state, held count, affected boundary, and
  whether a request changed state. They never return transcript content as a
  side effect of gate control.
- All mutations are auditable and safe to repeat. MCP and CLI use the same
  authorization and validation rules as the cockpit.

## Delivery sequence

1. **Specify transitions:** map existing asset states, Solid Queue jobs,
   dispatch rules, and restart recovery. Define gate scope, FIFO ordering,
   backpressure thresholds, and quota reserve with tests before changing state
   behavior.
2. **Add the publication gate:** persist an open/paused control at the
   `enriched` to dispatch boundary. Default it to open so existing behavior is
   preserved. Make dispatch honor it and provide a single release path.
3. **Expose operations:** add status, pause, and release through the shared
   application service, then wire CLI and MCP to it. Record audit events and
   queue metrics.
4. **Build the board:** render the left-to-right, horizontally scrollable
   stage view with side-by-side swimlanes, visible gates, queue counts, and
   pre-publication review links.
5. **Prove recovery and safety:** test restart with a paused gate, repeated
   release, concurrent requests, FIFO draining, quota exhaustion, storage
   backpressure, and in-flight work finishing. Deploy with the gate open,
   verify health, then exercise a small queue before using it broadly.
6. **Extend checkpoints:** add upstream pause points only after the first gate
   demonstrates reliable held-state accounting and release behavior.

## Acceptance criteria

- Closing the publication gate allows preparation and transcription to finish
  while no new publish jobs are dispatched and no upload quota is consumed.
- The operator can inspect transcript and classification results while assets
  wait at the gate.
- Releasing the gate drains held assets in order, within concurrency and quota
  limits, without duplicate jobs.
- Gate state survives service restart, and its status agrees across cockpit,
  CLI, and MCP.
- The board remains left-to-right and horizontally scrollable at narrow
  viewport widths; swimlanes do not wrap.
- Existing `staged`, `blocked`, `failed`, and `enriched` meanings remain
  distinct and visible.
