# Operator Cancellation and POSIX Signal Recovery Plan

Current status (2026-11-03): activated. Full suite: 329 examples, zero failures.
Resident fingerprint backfill and archive path repair are complete for available
sources. Online-only and unavailable source coverage remains explicitly reported.
Earlier delivery-status paragraphs below record intermediate states.

## Purpose

Let an operator explicitly exclude an invalid or throwaway recording while
preserving its provenance, and ensure worker shutdown signals do not turn
interrupted work into a false cancellation or corrupt lifecycle state. Preserve
the Drive master identity as files move through the pipeline.

## Ordered implementation

### 1. Preserve source identity and clarify residency

- Specify one canonical Drive master per asset. Queue transitions move that
  File Provider item; publication archives that same item without copying the
  staged working copy back to Drive.
- Keep local working-copy residency separate from Drive lifecycle state.
  Report whether a source is online-only, materialized, or in lane staging.
- Verify the supported same-volume File Provider move behavior on an actual
  Drive-backed fixture. Fail closed on destination collision or unsupported
  move; never fall back to copy-and-delete silently.
- Update the purpose specification, workflow map, BPMN archive step, operator
  runbook, and Panoramic checkpoints/evidence for move identity and residency.

### 2. Add explicit, reversible operator cancellation

- Add `canceled` as a terminal business disposition, distinct from `blocked`,
  `failed`, and `processed`.
- Add a model transition and audited `asset_canceled` / `asset_restored` events
  with bounded reason codes and operator source. Retain asset and event history.
- Add explicit cancel and restore controls to the asset detail surface. Require
  an affirmative operator action; do not infer cancellation from short
  transcripts, title failure, missing source, or file names.
- Exclude canceled assets from intake scans, hydration, enrichment, publish
  dispatch, quota recovery, retry, and queue counts. Keep the Drive file in
  place; file deletion is a separate action outside cancellation.
- Update model/controller/job specs, status filters, CLI/API surfaces where
  appropriate, workflow map, BPMN, purpose spec, and operator documentation.

### 3. Define POSIX signal handling and recovery

- Trace the launchd worker and Solid Queue signal behavior. Document the
  current behavior before changing handlers.
- Treat `SIGTERM` as graceful service shutdown and `SIGINT` as an interrupt
  request. Do not install broad traps in individual Rails jobs or rescue
  `SignalException` as an ordinary application error.
- Let Solid Queue stop claiming work and finish or release in-flight
  executions according to its supported shutdown contract. Ensure media lane
  locks and temporary working copies are released in `ensure` paths.
- On interrupted hydration/enrichment/publication, leave the asset in a
  recoverable state. Preserve resumable YouTube session and ambiguity rules;
  never label signal interruption as operator cancellation.
- Add subprocess/service-level tests that send TERM/INT to a controlled worker,
  verify bounded shutdown, lock cleanup, recoverable asset state, and no
  duplicate publication.

### 4. Make Panoramic View represent dispositions accurately

- Version the media workflow contract when adding cancellation and signal
  interruption branches; do not rewrite evidence under the existing contract.
- Add bounded outcomes/reasons for `operator_canceled` and
  `worker_interrupted`, with stable checkpoint IDs and last confirmed stage.
- Show cancellation as an intentional terminal disposition and interruption
  as a recoverable exit/retry. Keep both distinct from failed processing and
  missing checkpoint evidence.
- Update workflow registry, BPMN export, run detail, comparison/calibration
  semantics, Panoramic documentation, and meaningful contract tests.

### 5. Apply cancellation to the confirmed throwaway recordings

- After the cancel feature is available, explicitly cancel assets 318, 323,
  and 344 with reason `operator_invalid_recording`.
- Verify each leaves active queues, remains visible as canceled in history,
  and has no deletion or publication side effect.

## Acceptance checks

- Drive item identity is preserved by archival move; collision and unsupported
  move paths retain recoverable source state.
- A canceled asset cannot be dispatched by any queue, retry, or quota sweep;
  restoration is explicit and audited.
- SIGTERM/SIGINT never create an `operator_canceled` event. Interrupted work
  releases transient resources and can resume without duplicate upload.
- Panoramic View shows cancellation and interruption as separate observed
  outcomes with checkpoint, reason, workflow version, journey, and run identity.
- Purpose spec, workflow diagrams, BPMN, operator guidance, and relevant
  command/API documentation agree with implementation.

## Delivery status

Storage wording now matches the existing rename-based archive implementation.
Model cancellation/restoration, asset controls and queued-job exclusion guards
are implemented but not activated. Panoramic contract versioning, worker signal
recovery, active-work safe cancellation, and cancellation of 318/323/344 remain
pending. Validation is blocked by the pre-existing local Gemfile.lock rewrite:
Bundler cannot boot Rails with the current lockfile and installed platform.
Do not restart the running application against this dependency state.

## Implementation evidence (2026-11-03)

- A disposable fixture on the actual Drive File Provider mount moved across
  sibling source/archive directories with unchanged device/inode and no source
  remaining. This verifies local rename, not remote Drive item-ID readback.
- Source detail and recent status API items expose source identity (local
  device/inode), path, logical bytes, allocated bytes, and residency separately.
  Device/inode are local identity evidence, not a remote Drive ID.
- Cancellation and restoration retain files, lifecycle events and previous state.
  Active or already-published assets refuse cancellation to preserve upload
  ambiguity. Canceled assets skip scans, queued jobs and quota recovery.
- Panoramic cancellation/interruption outcomes are separate from failed runs;
  completion-rate and checkpoint-success evaluation exclude these outcomes.
- Solid Queue retains signal ownership; ApplicationJob re-raises SignalException
  and records interrupted job/asset evidence while preserving source/session.
  Controlled SignalException specs pass. Real supervisor signal-delivery and
  forced-kill restart recovery remain unverified and must not be claimed done.
- Runtime activation and cancellation of 318/323/344 remain pending lockfile
  reconciliation. The working lockfile is preserved; isolated committed lock
  validation boots and the focused 13+3 examples pass.

## Duplicate intake and explicit reprocessing (operator addition)

Insert content identity registration after hydration verifies the source and
before enrichment or publication. Persist a streaming SHA-256 digest of the
verified working copy, independent of filename, path, title, lifecycle, and
local residency. Index canonical identities and claim them atomically so
concurrent intake cannot publish the same bytes twice.

A repeated digest produces a distinct duplicate disposition linked to the
canonical asset. Retain the duplicate source and audit event; do not delete,
transcribe, or publish it automatically. Surface the original asset, its
current publication state, and a bounded duplicate-content reason in the
cockpit and Panoramic evidence. Neither duplicates nor cancellations are
processing failures. Same filename, title, size, or duration alone are hints,
never proof that two recordings are identical.

Legacy assets need a controlled fingerprint inventory. Prefer an already
materialized master or trusted provider checksum. Do not download the entire
archive to backfill hashes. Hold suspected legacy duplicates for review when
identity evidence is unavailable; do not claim new digest coverage protects
historical uploads retroactively. Edited/re-encoded videos have different
byte identities; perceptual matching is separate deferred work.

Provide an explicit reprocess action on the canonical asset, preserving
source and publication identity. Request the intended stages and invalidate
only their downstream products. Reprocessing transcription or metadata must
reuse an existing YouTube ID; creating another remote upload is a separate
explicit action with duplicate/publication reconciliation. Record a new run
in the same journey with explicit operator intent. A duplicate row must never
clear the original upload session or implicitly authorize another upload.

Acceptance: identical bytes under a renamed phone filename skip enrichment;
unchanged restaging of a published asset never uploads again; two concurrent
copies resolve to one canonical identity; equal titles with different bytes
remain distinct; explicit reprocess produces a new attributed run without a
new remote upload; legacy coverage gaps remain visible. Update purpose spec,
workflow/BPMN, identity API/CLI surfaces, versioned Panoramic contract,
calibration outcomes, and recovery guidance together with implementation.

## Activation update

The edited lockfile was backed up to the local handoff recovery directory and
the committed dependency lock restored. The SHA-256 canonical identity migration
is applied. Thirty-three focused examples, RuboCop and Rails eager loading pass.
Assets 318, 323 and 344 are canceled with operator audit and Panoramic evidence;
sources retained. Explicit metadata/transcription reprocess actions preserve
YouTube IDs. New digests catch byte-identical restaging, while same-size legacy
assets without fingerprints cause review holds. Existing archives are not
automatically downloaded to backfill hashes. No perceptual match is claimed.

Real OS signal-delivery integration and remote Drive item-ID readback remain
unverified. The controlled job signal test proves exception propagation and
source/session preservation, not the full launchd shutdown path. Active
publication cancellation is rejected until the execution settles.

## Backfill and recovery follow-up

Resident-only fingerprint backfill uses file flags and allocated blocks before
opening media, so online-only files are skipped. Re-running the service is
idempotent. Eight resident masters gained SHA-256 fingerprints. Seventeen stale
archive paths were repaired using a unique filename within the target archive
and exact recorded size; previous paths remain in audit events. Path matching
is recovery evidence, not a content-identity proof.

Post-repair coverage: 8 fingerprinted, 73 online-only, 255 records with no
source path, 4 unresolved paths. No archive download, deletion or remote
publication changes were performed. Missing/remote-only source content cannot
be fingerprinted without recovering a trusted original. Future online-only
assets are checked when they are naturally staged for enrichment/publication.

Both TERM and INT were delivered to isolated child processes exercising
ApplicationJob; cleanup ran and signal exit status was preserved. This extends
the typed-exception check but still does not claim an end-to-end launchd/Solid
Queue forced-shutdown recovery drill. Signal evidence persistence failure no
longer replaces the original signal with a database/application exception.

Three stale running/held Panoramic executions belonging to explicitly canceled
assets were closed with cancellation checkpoints, preserving their original
contract identities. Future cancellation closes any still-open executions in
the same way before recording the operator action run. Status API now exposes
fingerprinted, linked-duplicate, and unverified record counts.

The four unresolved archive source rows are 256, 296, 287, and 267. No source
candidate meeting both unique target-archive filename and recorded-size checks
was adopted for these rows. Their publication records and remote IDs remain
unchanged. Further content backfill requires trusted source recovery.
