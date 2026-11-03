# Lifecycle Gap Closure

Execute and commit each goal separately after validation.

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
6. Final delivery: update purpose spec, workflow/BPMN, operator docs and runbook;
   run full checks, activate with no claimed media work, verify live readback,
   commit remaining verified changes, and write a local handoff.

## Active cancellation implementation

Requests are stored in dedicated columns rather than metadata sidecars, which
workers may replace. Hydration and enrichment honor requests at boundaries and
publication checks both before starting upload and after a response is persisted.
Job claims reload under the asset lock so an idle cancellation cannot be
overwritten by a stale worker claim. If a remote ID or upload session exists,
the asset is held for reconciliation, preserving both. No remote deletion or
automatic replacement upload is authorized by cancellation.
