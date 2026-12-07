# Synthesis Bundle Experiment Plan

**Status**: Proposed (Hold execution until staged assets finish syncing)
**Date**: 2026-12-02
**Scope**: Multi-asset *Ramblin' & Amblin'* and historical-show synthesis from `staged/<bundle-slug>.bundle/`

---

## 1. Goal

Allow an operator to drop a primary *Ramblin' & Amblin'* recording together with supplemental video clips, pre/post-show still photos, and `"Where's Mike?"` audience-video screenshots into `staged/` as a self-contained **per-episode bundle**, without `ScanIntakeQueuesJob` ingesting any piece flat or prematurely.

Supporting multiple concurrent bundles means every synthesis unit lives in its own named directory:

```text
~/ai/media-pipeline/just3ws-mike/<target_slug>/staged/
  <bundle-slug-1>.bundle/
    bundle.yml
    <primary-video>.mp4
    <supplemental-video>.mp4
    ...images...
  <bundle-slug-2>.bundle/
    bundle.yml
    ...
```

---

## 2. `bundle.yml` Manifest Contract (Clue for Synthesis)

Presence of `<bundle-slug>.bundle/bundle.yml` inside `staged/` is the explicit signal that this folder is a **synthesis candidate** rather than a flat single-file upload.

```yaml
version: 1
mode: synthesis # synthesis | hold
target: ramblin-amblin
title: "Angine de Poitrine with zouz at The Salt Shed | Ramblin' & Amblin'"
recorded_at: "2026-12-02"
primary: VID_20261202_064400.mp4
supplemental_videos:
  - file: 73a99847-f06d-45ad-a428-073f594f2b08.mp4
    role: post_show
    placement: append # append | cutaway | pip
stills:
  - glob: "pre-show-*.jpg"
    role: pre_show
  - glob: "post-show-*.jpg"
    role: post_show
  - glob: "wheres-mike-*.png"
    role: wheres_mike
links:
  playlist_url: "https://www.youtube.com/playlist?list=PLaoHNywA8owE"
notes: |
  Pre/post-show photos and "Where's Mike?" frame grabs from audience recordings.
```

### Why `.bundle/` + `bundle.yml`

1. **Zero accidental flat ingest**: `ScanIntakeQueuesJob` only promotes top-level files from `pending/`. Everything inside `staged/*.bundle/` stays safely held until synthesis completes.
2. **Per-episode isolation**: Multiple `.bundle/` folders can coexist in `staged/` (e.g., one for the Salt Shed show, another for a larger historical show with dozens of stills/clips) without filename collisions.
3. **Residency safety**: Before reading any file in a `.bundle/` directory, check Apple FileProvider residency (`mp recover` / coordinated copy) so cloud-backed assets are fully synced before `ztranscribe` or `ffmpeg` runs.

---

## 3. Execution Workflow (Deferred Until Sync Complete)

Once all assets for a bundle have finished syncing to Google Drive / local cache:

1. **Preflight residency & inventory**:
   - Confirm every file referenced by `bundle.yml` is resident and non-zero bytes.
2. **Transcript-guided cue mapping**:
   - Run `ztranscribe` on `primary` (and any `supplemental_videos` with speech) to obtain word/segment timestamps.
   - Map `pre_show`, `wheres_mike`, and `post_show` stills/clips to spoken cues (or explicit `cue_seconds` overrides in `bundle.yml`).
3. **Render cohesive `16:9` master**:
   - Normalize orientation/frame rate and composite stills (with subtle Ken Burns / blurred pillarbox where vertical or 4:3) + supplemental clips via `ffmpeg` into `<bundle-slug>.mp4`.
   - Write `<bundle-slug>.yml` sidecar (including `playlist_url` and show context) and `<bundle-slug>.vtt`.
4. **Promote**:
   - Move `<bundle-slug>.mp4`, `.yml`, and `.vtt` into `<target_slug>/pending/` for standard pipeline hydration, enrichment, and YouTube upload.
   - Archive the source `.bundle/` folder (e.g. to `_external_archive/bundles/<bundle-slug>.bundle/` or `processed/`).

---

## 4. Future Cockpit / Pipeline Integration (After Experiment Validates)

If this manual/agent experiment succeeds and is repeated on larger historical shows:

- **`PipelineStatusService`**: Surface `staged/*.bundle/` directories in the Cockpit `1. Staged` column with a `SYNTHESIS BUNDLE` badge (listing asset count + `mode` from `bundle.yml`).
- **CLI (`bin/mp bundle ...`)**: Add `bin/mp bundle list` and `bin/mp bundle inspect <slug>` only after at least two bundles have validated the `bundle.yml` schema (Ponytail Rung 4).
