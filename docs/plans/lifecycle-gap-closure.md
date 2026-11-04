# Lifecycle Gap Closure

Execute and commit each goal separately after validation. Progress and
verification results are recorded below.

1. Durable baseline: review and commit the active source-preservation,
   cancellation, duplicate detection, residency and backfill implementation.
   Preserve unrelated graphify changes. Run repository checks before commit.
2. Worker shutdown recovery: exercise a dedicated test worker under the real
   Solid Queue supervisor with TERM/INT, bounded shutdown and restart; preserve
   upload session state on forced termination. Add explicit recovery controls
   for interrupted/unclaimed media work rather than inferring operator cancel.
3. Active cancellation: persist an operator request independently of job state;
   honor it at safe checkpoints. If upload outcome is already remote or
   ambiguous, hold for reconciliation and retain identifiers rather than erase
   the remote side effect. Restore only through an explicit action.
4. Drive identity: use a disposable fixture and File Provider identity lookup
   before/after an archive move. Record provider identity separately from local
   inode and content digest. Report unsupported access honestly. Use supported
   eviction only after ensuring source is synced and not active.
5. Panoramic completeness: verify terminal-outcome branch reachability,
   version-aware comparison, and calibration denominators for canceled,
   interrupted and duplicate runs. Preserve historical flow definitions.
6. Final delivery: complete. Purpose spec, workflow/BPMN, operator docs and
   runbook are updated. Commit hooks passed on every implementation slice,
   including the full RSpec suite. Development and test migrations are applied.
   The service is healthy on the new code; final queue readback found zero
   claimed media jobs. Its enriched backlog remains quota-gated and title holds
   remain operator review work.

## Delivered work

1. Durable baseline is committed as `ab29cac` and active checkpoint cancellation
   as `7e7c6eb`.
2. Interrupted work recovery is committed as `c89dbe4`. A retained upload
   session resumes through the same session; uncertain remote outcomes without
   a session are held for operator reconciliation. A real Solid Queue test
   supervisor passed TERM and INT shutdown, and a disposable launchd job passed
   stop, cleanup and restart checks for both signals.
   `mp service restart` now sends SIGTERM and waits for a new PID with HTTP 200;
   it no longer force-kills the service when graceful shutdown takes too long.
3. Active cancellation uses dedicated request fields and safe checkpoints.
   Remote upload outcomes resolve to a terminal canceled state without
   publishing again or deleting the Drive source. Recovery, scans, dispatch,
   quota unblocking and generic retries honor cancellation holds.
4. A disposable fixture in the actual Drive-backed source/archive siblings
   retained the same File Provider domain-scoped item identifier across a move.
   Asset reporting now separates SHA-256 content identity from local residency
   and local device/inode. Cross-volume renames still fail closed.
5. Panoramic v2 is the default for new runs and existing target contracts were
   migrated; historical runs retain their stored contract. The v2 graph,
   comparison labels, terminal status display and denominators are covered by
   specs. Workflow map, BPMN, purpose spec and operator docs state the lifecycle
   invariants.

## Active cancellation implementation

Requests are stored in dedicated columns rather than metadata sidecars, which
workers may replace. Hydration and enrichment honor requests at boundaries and
publication checks both before starting upload and after a response is persisted.
Job claims reload under the asset lock so an idle cancellation cannot be
overwritten by a stale worker claim. If a remote ID or upload session exists,
the asset is held for reconciliation, preserving both. No remote deletion or
automatic replacement upload is authorized by cancellation.
