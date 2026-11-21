---
name: media-pipeline-auditor
description: Audit PostgreSQL media catalog and YouTube metadata drift, operational surface contracts, recording metadata coverage, and telemetry without confusing inspection with recovery or publication.
---

# Media Pipeline Auditor

Compare the active PostgreSQL catalog, pipeline surfaces, and requested remote evidence. State which checks read local state, consume API quota, or persist verification results. An audit request does not itself authorize metadata repairs, visibility changes, retries, or publication.

## Start with bounded local evidence

Use `mp service doctor`, `mp query --summary`, `mp query --workers`, and `/api/status`. Compare cockpit, REST, SSE, and GraphQL counts when auditing interfaces. REST/SSE share `PipelineStatusService.payload`; `mp query` currently omits hydration/quota waits and does not combine enriching/uploaded aliases. Do not label these different summaries equivalent without checking their scope.

Check JSON/OpenAPI status enums against `MediaAsset.aasm.states`, and regenerate GraphQL documentation from `MediaPipelineSchema.to_definition` after field changes. A response with HTTP 200 is not proof of schema agreement or functioning controls. Record source inspection and live verification separately.

## Remote metadata reconciliation

`mp reconcile videos` reports local reconciliation; `mp reconcile videos --youtube` also reads YouTube videos and configured playlists and consumes quota. The report does not apply repairs. Establish whether the user requested a full inventory or a specific sample before running remote checks; the command currently has no target/limit flags, so do not invent them.

For a selected asset, **Validate Sync** or `SyncValidatorService.validate_asset(asset)` compares title, description, and privacy and persists `sync_state`/`sync_details`. It consumes a YouTube read and is not a read-only database operation. Scope these checks to explicit asset IDs, avoid an unbounded `MediaAsset.find_each` loop, and report check failures separately from confirmed remote absence or drift. Apply corrections only within the user's requested scope.

Quota eligibility includes cooldown, endpoint-unit reserve, and separately counted video insert calls. `PipelineConfigService.publish_unit_cost` currently reserves 501 endpoint units; a new upload additionally needs one insert allowance. Read configured values and remaining quotas rather than using the former combined upload-unit model.

## Recording metadata and privacy

Default to counts of assets with recording timestamps or location metadata and note missing/uncertain provenance. Date recorded, date uploaded, and event date are distinct. Inspect precise coordinates only when the requested investigation needs them; do not print coordinate tables or copy source paths, transcript excerpts, account identifiers, or upload-session URLs into portable editorial artifacts. Retained GPS in source media is separate from upload copy.

## Duplicate-candidate review

Build duplicate evidence in increasing order of cost, and stop when the evidence answers the audit question:

Use the read-only `mp duplicates` command to produce repeatable evidence. `--level catalog` is the default; `stored`, `filesystem`, and `media` add increasingly expensive evidence. A versioned 0-100 score weights each clue and labels bands; it is a deterministic confidence rating, not a calibrated probability. High confidence (80+) gates live media reads and full hashes unless `--force-hash` is explicitly supplied. `--level hash` requires exactly two explicit asset IDs plus `--max-bytes`, and refuses nonresident sources rather than hydrating them.

Use `mp blockages --json` to audit active guards and disposition. Distinguish automatic waits with a known trigger (for example quota reset) from human review and technical repair. The report and daily summary must not expose transcript excerpts, GPS data, or file paths. The UI supports a rationale-recorded per-asset override for `missing_transcription`, or the paired `missing_audio_stream` and `missing_transcription` guards when no other hard guard is active. Independent editorial/rights, title, identity, cancellation, and upload-session reconciliation holds remain non-bypassable and block the override.

1. **Catalog:** group normalized filenames (strip camera-copy suffixes), then compare recorded byte sizes, targets, catalog dates, lifecycle states, existing duplicate links, and remote video IDs. Same name and size indicate a candidate only.
2. **Filesystem:** compare file existence, logical size, modification time, allocated blocks, and online-only/resident state. Use `mp recover source <ASSET_ID> --json` before reading a candidate; a File Provider placeholder can appear to exist without resident bytes.
3. **Media metadata:** for resident candidates, compare `ffprobe` format, duration, bitrate, streams, codecs, dimensions, frame/sample rates, channel layout, and non-location creation times. If installed, run `exiftool` only with an explicit safe whitelist such as `-FileType -FileSize# -ImageWidth -ImageHeight -VideoFrameRate -CompressorID -AudioFormat -AudioSampleRate -AudioChannels -CreateDate -MediaCreateDate -TrackCreateDate -Make -Model -Software`. Never dump all tags or expose GPS/location, serial numbers, owner names, or other sensitive tags. Exact metadata agreement increases confidence but is not byte-identity proof.
4. **Full hash:** if material ambiguity remains and the decision needs byte-level certainty, compare SHA-256 of both exact files. Report I/O, online-only hydration, and disk cost first. Do not start a multi-gigabyte transfer without explicit operator authorization. Do not invoke retry for inspection because it can enqueue processing/publication.

Keep the processed/published canonical asset and its remote video unchanged. Record the evidence and confidence: metadata-based decisions must say `byte_hash_verified: false`; hash-confirmed decisions record the digest algorithm and confirmation. Retain source files unless deletion is separately requested, and report metadata-based and hash-confirmed duplicate counts separately.

## Current diagnostics

- PgHero is available at `https://media-pipeline.localhost/pghero` for database inspection.
- Bullet writes to Rails logging/console in development; `Bullet.bullet_logger` is disabled. Use `bin/mp-analyze bullet <focused-spec>` for the opt-in failing test lane rather than assuming `log/bullet.log` is current.
- `bin/mp-analyze static` checks static surfaces; `bin/mp-analyze contracts` checks publication contracts. Run the checks appropriate to changes made.
- Inspect available local traces and Rails logs in bounded time windows. OpenObserve was removed by the operator. Ahoy page events are distinct from publication lifecycle events and span evidence.

Report observed state, concrete discrepancies, completed checks, and unverified surfaces. Keep operator review holds separate from technical failures. See [operations](../../../docs/operations.md) and [editorial policy](../../../docs/editorial-policy.md) before recommending recovery.
