# Overnight Publishing and YouTube Cleanup Plan (Adaptive)

## 1. Purpose

Provide a durable, self-adapting multi-night execution plan that drains the active YouTube publishing backlog first while executing the `MP-008` and `The Sound Above` (`PLVcmLmfz2uyA`) playlist/privacy cleanup safely within the 10,000-unit daily YouTube Data API budget.

Rather than relying on static day-by-day counts that break when new videos arrive, retries occur, or manual YouTube Studio edits (Track A) happen, this plan recomputes each night's remaining work directly from PostgreSQL (`media_assets`, `youtube_videos`, `youtube_playlists`) and the live quota ledger.

## 2. Priority Invariants (Strict Order)

1. **Active Publishing Queue (Priority 1)**: `PublishDispatchJob` owns the daily quota budget (`501` units per captioned video, `19` videos/day max) until `enriched` ready-to-publish count reaches `0`.
2. **Daily Sovereign Datalake Sync (Priority 2)**: `YoutubeDatalakeSyncJob` runs daily at `02:15 CT` (`~25` API units, guarded by `min_reserve: 100`) to capture current remote playlists, ordered memberships, video privacy flags, view counts, and daily snapshots.
3. **Approval-Gated Cleanup and Privacy Reconciliation (Priority 3)**: `MP-008` and `The Sound Above` playlist moves/removals execute only from leftover daily quota (or after the publish queue drains) and only with explicit operator approval (`--apply`).
4. **Metadata and Description Hygiene (Priority 4)**: `bin/mp playlists --apply` description updates and retroactive metadata syncs run after higher priorities leave spare quota.

## 3. Night-Over-Night Adaptation Loop

Every morning after `02:15 CT` (at **0 API units**):

1. Inspect live queue, quota, and multi-day drain projection:

   ```bash
   bin/mp inquire overview
   bin/mp datalake plan
   ```

2. Inspect live remote truth captured by `YoutubeDatalakeSyncJob`:

   ```bash
   bin/mp datalake status
   bin/mp datalake taxonomy
   bin/mp datalake drift
   ```

3. Recompute remaining cleanup work dynamically:
   - Any manual YouTube Studio change (Track A) made the previous day is automatically reflected in `youtube_playlists` and `youtube_videos` after `02:15 CT`, shrinking the remaining Track B work automatically.
   - Any new recording promoted to `enriched` automatically enters Priority 1 (`bin/mp datalake plan`) and pushes bulk cleanup back by the exact unit delta without manual replanning.
4. Allocate only spare quota (`remaining_units - 200` safety buffer) to approved Track B cleanup batches:
   - If `ready_to_publish >= 19`: reserve overnight quota for publishing; use only the ~`456u` morning spare pocket for small single-item moves (`102u` each) or keep as retry margin.
   - If `ready_to_publish < 19`: after overnight publishes finish, spend remaining daily quota (`remaining_units - 200`) on the next uncompleted cleanup wave in order: `P3b` -> `P3a` -> `P3d` -> approved `P3c` -> chunked `P4` removals (`51u` each).

## 4. Idempotency and Resume Guarantees

- **Publishing**: `PublishMediaAssetJob` uses resumable upload session URLs, `captions_uploaded` event guards, and `playlist_contains_video?` checks so interrupted uploads never duplicate remote videos or caption tracks.
- **Ephemerality**: `YoutubeClient#set_video_privacy` short-circuits at `0` write units when remote privacy already matches, and `EphemeralityService.reconcile!` pre-warms video status in 1 batched `get_videos` call (`~2` units/sweep instead of `1,000+`).
- **Quota 403 Protection**: `YoutubeClient#make_request` records cooldown immediately on HTTP 403 quota responses, and `EphemeralitySweepJob` / `YoutubeDatalakeSyncJob` skip when `remaining_units` is exhausted or below reserve.
- **Playlist Cleanup (`mp playlists`)**: Dry-run is default. Every `move` or `remove` inspects current playlist membership before writing, so partial batches can be safely re-run across multiple nights until zero items remain.

## 5. Mandatory Guardrails Before Cleanup Applies

1. **No `P3c` (`ramblin-amblin`) move without ephemerality decision**: Oct 2026 Ramblin' & Amblin' videos are older than the 3-day rolling horizon. Moving them into `PLNtb969T2-l0` without marking intended public videos `evergreen: true` will cause `EphemeralitySweepJob` to vault them to `PLYCKmHMYvC7s` (`150u` wasted per video). Route retired/private ones straight to `PLYCKmHMYvC7s` or mark public keepers `evergreen: true` first.
2. **Resolve duplicate candidates before moving**: Confirm `#252/#175`, `#253/#178`, and `#255` before applying `P3c`.
3. **Preserve 16 non-public privacy decisions**: Record final visibility (`public`, `unlisted`, `private`, `deleted`) in the cleanup checklist, apply in Studio (0 API units) or approved CLI, and reconcile via `bin/mp datalake sync` + `bin/mp reconcile videos --youtube`.
4. **Superseded episodes (`20` flagged in `bin/mp datalake plan`)**: Review old vs refreshed `phalanx-duel` uploads after Day +3 drains before unlisting or archiving superseded video IDs.

## 6. Bin-Packed Post-Reset Schedule (Updated 2026-11-28 09:18 CT)

- **Night 1 (`2026-11-27`, Complete)**: Published `19` videos (`processed`: `435 -> 454`), synced `41` playlists and `515` videos (`439` owned, `8,617` views) into the datalake, created 3 voice-sovereignty public playlists (`PLFPNqLGfm56U`, `PLbw-k4ilJpyg`, `PLcVMDuns2t1Y`), resumed `#508` and `#515`, and completed `26` manual Studio removals + `4` watchlist visibility updates + `TEST` deletion (`0u`).
- **Night 2 (`2026-11-28`, Complete)**: Published `21` videos (`processed`: `454 -> 475`, `9,736 / 10,000u`, `0` errors; `#508`, `#515`, `#529`-`#547`, pulling `#546` and `#547` forward from Night 3 so all 33 Phalanx Duel tutorials + demo are live and `MP-009` AC #3 is unlocked). `YoutubeDatalakeSyncJob` synced `42` playlists and `460` owned videos (`8,725` views, `+100/24h`) and auto-created `The Sound Above: Companion Conference Talks & Keynotes` (`PLcScjeWvM7NA`). Cleared stale `youtube_upload_session_url` on `#512` (audio conditioning size mismatch) and reset it to `enriched`. Evicted `21` settled Drive files (`49.42 MB`). Cross-verified conference/community playlist distribution and title/description normalization against `just3ws.localhost` (`interviews.yml` + `video_assets.yml`).
- **Night 3 (`2026-11-29`, `02:00 CT`, `~3,086u` planned, `~6,914u` free after full sweep)**:
  1. **`02:00 CT` (Auto, Priority 1: `~1,002u`)**: Publish final `2` enriched videos (`#548` Phalanx Duel Short + `#512` Ramblin' & Amblin'). Publishing queue reaches **`0`** (`MP-009` AC #4 complete, and `#512` auto-evicts `1.15 GB` local SSD).
  2. **`02:15 CT` (Auto, Priority 2: `~25u`)**: `YoutubeDatalakeSyncJob` reconciles final publishing state, leaving **`~8,900u` spare**.
  3. **Morning Cleanup Sweep (`~2,059u`, approval-gated `--apply`, see `docs/specs/public-playlist-cleanup-and-reassignment-plan.md`)**: Run `MP-009` public v1 duplicate removal on `PLHenvAZhJjHo` (`6 x 51u = 306u`), remove misfiled SCNA 2012 duplicate `dDtdxSmfwtE` from SCNA 2013 (`51u`), add `24` `just3ws.localhost`-verified missing conference & community interviews (`1,200u`, plus optional `100u` after verifying `PeyzIoZh6tw` and `D8KqeuEBhvc`), move Camille Fournier GOTO 2014 keynote (`PhYUvtifJXk`) to `The Sound Above: Companion Conference Talks & Keynotes` (`PLcScjeWvM7NA`, `102u`), and run `bin/mp playlists --apply` description hygiene + `#159`/`#160` Phalanx description sync (`~275u`) + final `bin/mp datalake sync` (`~25u`).

## 7. Voice Sovereignty, Off-Platform Talks, and Multi-Channel Aggregation

To guarantee Mike Hall maintains complete continuity and ownership of his public speaking presence across platforms and channels, every external or non-primary video is classified into one of three ownership tiers:

1. **Off-YouTube Platforms (PechaKucha 2013 `#4`, Vimeo/Posterous `#5`, conference portals)**:
   - Maintain a canonical dossier, full transcript, and direct link to the original publication on `just3ws.com`.
   - Where Mike holds source rights/masters, stage and publish a sovereign archive copy on `@just3ws-mike` in `Mike Hall: Off-Platform & Recovered Talks` and `Mike Hall: Talks, Keynotes & Guest Appearances`, linking prominently to the canonical original URL at the top of the video description.
2. **Third-Party YouTube Channels (not owned by Mike)**:
   - Surface the canonical original YouTube video directly in `Mike Hall: Talks, Keynotes & Guest Appearances` (`50u` via `bin/mp playlists add --to <PLAYLIST> <VIDEO_ID> --apply`) so viewers and search engines reach the original publisher while Mike's channel aggregates his full speaking record.
   - Preserve local transcripts and canonical metadata in `just3ws.github.io` so Mike's voice remains indexed even if a third-party channel goes offline.
3. **Other YouTube Channels Owned by Mike (e.g., `@just3ws-archive`)**:
   - Surface every public video directly into `Mike Hall: Archive & Legacy Channels (@just3ws-archive)` on `@just3ws-mike` (`50u`/item, zero re-uploads), preserving original URLs, comments, and view counts while ensuring unified discovery from `@just3ws-mike`.

### Planned Playlists Manifest (`config/youtube_planned_playlists.yml`)

Create all three public playlists idempotently right after `02:00 CT` (`150u` total, fits inside Night 1's spare pocket):

```bash
bin/mp playlists create-planned           # 0-unit dry run
bin/mp playlists create-planned --apply   # 150u after 02:00 CT reset
```

## 8. UGtastic Conference and Community Interview Distribution (Gate Before P4)

Do **not** bulk-remove the `205` historical interviews from `PLVcmLmfz2uyA` (`P4`) until their distribution across the individual UGtastic conference and community playlists is verified against the live `02:15 CT` datalake snapshot (`youtube_playlists`).

### Canonical Interview Buckets in Catalog (0 API units)

- **UGtastic Community Interviews / Archive**: `82` videos
- **GOTO Conferences**: `GOTO 2015` (`23`), `GOTO 2014` (`17`), `GOTO 2012` (`1`)
- **SCNA (Software Craftsmanship North America)**: `SCNA 2012` (`20`), `SCNA 2013` (`11`), `SCNA 2011` (`10`)
- **RailsConf 2014**: `16` videos
- **WindyCityRails 2012**: `14` videos
- **ChicagoWebConf 2012**: `8` videos
- **SCMC (Software Craftsmanship McHenry County)**: `SCMC 2011` (`1`), `SCMC 2012` (`1`)

### Safe Add-Before-Remove Sequence (After `02:15 CT` Datalake Sync)

1. **Diff at 0 API units**: Match each interview's canonical conference/community bucket against `youtube_playlists.video_ids` captured at `02:15 CT` to find:
   - Missing conference/community playlists (create via `config/youtube_planned_playlists.yml` at `50u` each).
   - Interviews missing from their canonical conference/community playlist.
   - Interviews misfiled in the wrong conference/community playlist.
2. **Fix distribution first (`add` / `move`)**: Place every interview into its proper conference or community playlist (`50u` per missing `add`, `102u` per `move`) using spare quota after Priority 1 publishing finishes.
3. **Prune `PLVcmLmfz2uyA` (`P4`) last**: Remove an interview from `PLVcmLmfz2uyA` only after `youtube_playlists` confirms it is safely present in its canonical conference/community playlist (zero orphaned interviews).
