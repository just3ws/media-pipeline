---
name: media-pipeline-operator
description: Operate and recover the local media intake and YouTube publication pipeline, inspect queue and worker health, and manage quota waits while preserving publication review and identity holds.
---

# Media Pipeline Operator

The `media-pipeline-operator` oversees day-to-day ingest, background processing, quota management, and publication dispatch for the standalone Rails 8 `media-pipeline` microservice.

## Operational Cockpit & URLs

- **Local Web Cockpit**: `https://media-pipeline.localhost/`
- **Media Asset Catalog**: `https://media-pipeline.localhost/media_assets`
- **Mission Control Jobs**: `https://media-pipeline.localhost/jobs`
- **GraphiQL IDE**: `https://media-pipeline.localhost/graphiql`
- **Database Profiling**: `https://media-pipeline.localhost/pghero`
- **Health Check**: `https://media-pipeline.localhost/up`
- **Live SSE Telemetry**: `https://media-pipeline.localhost/live/stream`

## Command-Line Operations Suite

All operator tools follow the `mp` namespaced command suite:

```bash
# Check high-level pipeline status (Terminal or TSV)
mp-status
mp-status --tsv
mp-status --json

# Trigger queue scan across local SSD and Google Drive
mp-scan

# Sync media targets from canonical media_intake_targets.yml
mp-sync

# Query queue breakdown, failed root causes, and blocked holds
mp query
mp query --summary
mp query --failed
mp query --blocked
mp query --workers
mp query --json

# Intelligently retry or resume assets
mp retry <ASSET_ID>
mp retry <ASSET_ID> --force # May override title/identity holds; never mandatory publication review
mp retry --all-failed

# Resume paused Solid Queue lanes and dispatch publications
mp resume

# Inspect daily activity reports and rate limit timeline
mp report
mp report -t 7

# Verify complete subsystem health and API authentication
mp-verify
mp service doctor

# Trigger automated database and Maildir state backup
mp-backup
```

## Queue State Machine & Maildir Layout

Queues exist across both local NVMe SSD (`~/ai/media-pipeline/whoistechcmty/<target>/`) and Google Drive cloud storage (`My Drive/ai/media-pipeline/whoistechcmty/<target>/`):

1. `staged/`: Initial drop folder from phone or recording device (explicit operator hold).
2. `hydrating/`: Promoted recording undergoing coordinated File Provider materialization and `ffprobe` validation.
3. `pending/`: Stable intake awaiting processing. Direct pending intake still passes coordinated hydration, size/container verification, and content-identity checks.
4. `processing/`: Actively running audio DSP and `ztranscribe` Metal GPU speech-to-text.
5. `enriched/`: Transcribed and classified masters awaiting YouTube quota and publication dispatch.
6. `processed/YYYY-MM/`: Bit-for-bit mirrored master stored in cloud archive; local NVMe SSD bytes are released.
7. `blocked/`: Title review, mandatory editorial publication review, or legacy content-identity holds.
8. `failed/`: Errored jobs with backtraces captured in `MediaAsset#error_context`.

## Daily YouTube Quota Cooldown Handling

- The YouTube Data API v3 daily upload quota resets at **2:00 AM CT (00:00 PT)**.
- Endpoint units and video insert calls have separate daily ledgers. Read the active configuration and status rather than assuming a historical upload-unit cost.
- `PipelineConfigService.publish_unit_cost` currently reserves **501 endpoint units**: captions 400, playlist insert 50, lookup 1, and possible title correction 50. A new upload also needs one remaining video insert call; an existing video/upload session does not require a new insert allowance.
- Cooldown, insufficient endpoint units, or exhausted insert calls defer publication in `enriched`; REST/SSE and the cockpit identify these videos as `quota_wait`.
- Local `ztranscribe` enrichment continues independently during quota cooldowns.
- `PublishDispatchJob` and `ScanIntakeQueuesJob` automatically resume publication from the `enriched` buffer upon quota reset.

## Recovery and inspection boundaries

Start with `mp service doctor`, `mp query --workers`, and the specific failed/blocked asset. `mp resume` resumes configured hydrate, enrich, and publish lanes and enqueues dispatch; it does not approve content. The enrich lane intentionally retains the `media_processing` queue name; the additional `media_enrich` worker subscription is compatibility coverage.

Preserve cancellation, duplicate, source-identity, and mandatory editorial-review decisions. Complete publication review on the asset page; neither resume nor force retry substitutes for it. See [operations](../../../docs/operations.md) and [editorial policy](../../../docs/editorial-policy.md).

### Duplicate review: build evidence from cheapest to most expensive

Treat every match as evidence with a confidence level. Do not start by opening or downloading media. Work down this ladder only while uncertainty remains:

Run `mp duplicates --help` for the read-only report tool. Start with `mp duplicates --level catalog --json`; `stored`, `filesystem`, and `media` add progressively more evidence. The report uses a versioned 0-100 weighted rating (high confidence begins at 80); it is a confidence score, not a probability. At high confidence, more expensive reads are skipped. Hash comparison requires exactly two explicit IDs and a byte budget, for example `mp duplicates --ids 293,294 --level hash --max-bytes 2500000000`. `--force-hash` overrides only the score gate; the command still refuses online-only files and never queues processing.

Use `mp blockages [--target SLUG] [--json]` to explain each blocked, failed, and quota-wait asset. It names the active guard, whether the hold clears after a trigger such as quota reset, and the concrete operator remediation. The asset detail page shows the same guards. The per-asset UI supports a rationale-recorded override for `missing_transcription`, or the paired `missing_audio_stream` and `missing_transcription` guards when those are the only active hard blockers; it records a rationale and publishes without audio/transcript/captions as applicable. Independent editorial/rights, title, identity, cancellation, and upload-session reconciliation holds remain non-bypassable and block the override until resolved. Daily reports contain a path-free, excerpt-free blockage analysis.

1. **Catalog only:** group by normalized filename (remove camera-copy suffixes), compare recorded byte size, target, catalog dates, lifecycle state, existing `duplicate_of` link, and whether a remote video ID exists. This is the cheapest pass. A same-name/same-size pair is a candidate, not proof. Prefer an already processed/published asset with a valid remote video as canonical.
2. **Filesystem metadata:** for candidates only, compare existence, actual logical size, modification time, and allocated blocks. Check online-only state before reading. `mp recover source <ASSET_ID> --json` is read-only and reports whether the source is resident; do not infer residency from `File.file?` alone.
3. **Container and media metadata:** when the files are resident, compare `ffprobe` container, duration, byte size, bitrate, stream count/types, codecs, dimensions, frame/sample rates, channel layout, and non-location creation timestamps. If available, use `exiftool` with an explicit whitelist, for example `-FileType -FileSize# -ImageWidth -ImageHeight -VideoFrameRate -CompressorID -AudioFormat -AudioSampleRate -AudioChannels -CreateDate -MediaCreateDate -TrackCreateDate -Make -Model -Software`. Do not request or print GPS/location, serial numbers, owner names, or unrestricted metadata dumps. Identical media metadata is strong corroboration, but does not prove byte identity.
4. **Full content comparison:** only if material ambiguity remains and byte-level certainty matters, compare SHA-256 for both exact files. Before doing so, report estimated bytes to read/download and available disk; online-only files may hydrate through File Provider. Do not trigger a multi-gigabyte transfer without explicit operator authorization. Use coordinated reads and private temporary storage, confirm sizes before/after, and remove temporary copies after comparison.

Stop at the cheapest level that answers the operator's question. If the operator explicitly chooses a metadata-based resolution, preserve the canonical asset and record every matched clue and `byte_hash_verified: false`. If hashes match, record the algorithm and that both exact files were compared. Never delete either file as part of catalog deduplication or alter the canonical remote video.

Do not use `mp retry` as a duplicate-inspection command: retry queues hydration and processing, and may dispatch later work. Do not delete either file as part of catalog deduplication. Record whether the decision is metadata-based or hash-confirmed, link the duplicate to the chosen canonical asset, and verify that the published canonical remains unchanged.

The PostgreSQL catalog is the active database. Use `/api/status` or the cockpit for hydration, quota waits, and grouped processing/publishing counts; the narrower `mp query` summary does not currently include hydration or aggregate the enriching/uploaded aliases. HTTP availability, worker health, quota eligibility, and operator holds are separate findings.

Keep diagnostic output bounded and report counts, IDs, and reasons. Source paths, upload session URLs, exact recording coordinates, transcripts, and LAN diagnostics stay outside portable editorial documents. Resume or retry only the operation the user authorized; verify subsequent activity and stop on repeated failures or a review gate.
