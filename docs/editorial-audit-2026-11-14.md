# Editorial and companion-publication audit: November 14, 2026

The audit checked 361 linked catalog records against the YouTube API. Of those,
338 resolve to the configured owner's channel, 17 are external references, and
six IDs were unavailable to the authenticated account. External references and
unavailable IDs were excluded from changes.

## Applied changes

Fourteen owned recordings received reviewed metadata or visibility changes.
The final independent read verified the expected local and remote title,
description, and privacy for all fourteen.

- Ten titles were corrected or made more specific using existing topic evidence.
- Thirteen descriptions gained the current support link while preserving useful
  archive provenance and transcript links.
- The old channel update's incorrect SCMC expansion was corrected to Software
  Craftsmanship McHenry County.
- The dependency-validation field note, asset 276, was made public and evergreen.
  Its active playlist membership was independently verified.
- An obsolete channel update and an internal smoke test were made private.
  Both were independently verified absent from the public site's asset index.
- An existing private field note received a descriptive title and synopsis;
  its private visibility was preserved.

Rich YouTube archive descriptions were preserved rather than overwritten with
shorter local summaries. Some catalog drift is intentional or reflects older
local records; the audit did not treat every difference as permission to replace
remote metadata. Existing editorial and content-identity holds were preserved.

Two metadata updates appeared delayed in subsequent YouTube reads despite
successful update responses. Later independent reads confirmed both; no
additional write was needed to resolve the discrepancy.

## Patreon finding

`PostPublishDispatcher` calls `PatreonCompanionPostService.stage_post!` only
for configured structured series. The service writes local Markdown and JSON
drafts and does not create a remote Patreon post or mirror member-oriented
copy to the public site. Ramblin' & Amblin' receives a monthly public-video
activity digest instead of per-recording drafts.
The initial audit counted 31 assets with generation events and 43 local JSON
draft files; neither number establishes remote publication.

Patreon's [public API reference](https://docs.patreon.com/) documents post reads
but no general post-creation endpoint. No connected Patreon publishing tool was
available. The supported publication handoff remains the
[Patreon editor](https://support.patreon.com/hc/en-us/articles/115004048046-Posting-to-your-Patreon).

The implementation now:

- Labels drafts `awaiting_manual_publish` with `publication_method: manual`.
- Uses typed staged, failed, and skipped results rather than ambiguous hook hashes.
- Leaves audience selection to the creator instead of asserting an unverified tier.
- Adds an audience recommendation as editorial guidance, while keeping actual
  tier selection manual.
- Grounds copy in the asset's description and lessons instead of appending
  unsupported hardware, runtime, storage, and platform claims.
- Keeps Patreon companion drafts local so member-oriented copy cannot enter a
  public-site mirror.
- Directs curriculum and episode support links to `patreon.com/just3ws`.

A refreshed companion draft for the evergreen dependency-validation recording
was staged locally. No remote Patreon publication is claimed. Existing drafts
were not bulk republished or rewritten, and historical site mirrors were not
certified by this audit.

## Follow-up policy and correction (2026-11-15)

Companion drafts are now limited to The Sound Above, Errata, Marginalia,
Phalanx Duel, and Studio Workbench. Panoramic View Tracer remains excluded.
Ramblin' & Amblin' is digest-only: a monthly local draft reports public videos
published during the prior complete Chicago calendar month and links to the
YouTube feed items. It uses publication timestamps when present and falls back
to `completed` lifecycle events for older assets without one. The digest is
idempotent by month and recommends public or free audience review. A quiet
month produces no draft. All drafts remain manual and local; no member-tier
claims or remote Patreon publication are made.

The evergreen [Start Here draft](patreon-start-here-draft.md) introduces the
projects and archive, then routes readers to a few public context pages and
playlists. Recommended placement is a public Home shelf and top-level creator
page link. Publish it once; use only occasional, curated roundups afterward.

Asset 405's operator-confirmed “Folkbrook” typo was corrected to “Oak Brook”
in its local description, transcript text, and WebVTT. A version snapshot and
an audit event record fields, occurrence counts, and before/after hashes without
copying transcript content into the event. The sidecar was refreshed and the
private asset's site sync path ran. YouTube metadata sync was deferred because
the quota ledger showed no remaining daily units. Caption sync remains local:
the existing YouTube adapter inserts tracks and does not safely update an
existing caption track.

## Evidence and validation

Detailed snapshots, the fourteen-item change plan, and the independent
verification report remain local under `/private/tmp/media-pipeline-*2026-11-14.json`.
They were not added to the repository.

The full suite passed with 466 examples. The focused RBS runtime contract suite
passed with 36 examples. `bin/mp-lint` passed with zero Brakeman warnings.

Both previously failed publications recovered during the session. A later
snapshot showed 363 processed assets, eleven enriched assets, six blocked assets,
and no failed or actively publishing assets. This is a point-in-time observation,
not a promise that all remaining buffered work has completed.

The final operational check found the remaining publication retry deferred by
Google Drive's paused state. File Provider explicitly refused materialization
while syncing was paused. The workers were fresh and a retry was scheduled;
no queue-lock reset or Google Drive resume was performed.
