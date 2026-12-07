---
name: episode-synthesis-bundle
description: Synthesizes a multi-asset episode bundle (primary video, supplemental clips, and pre/post-show or callout stills) from staged/<slug>.bundle/ into a single 16:9 master, metadata sidecar, and WebVTT captions for media-pipeline. Use when assembling a Ramblin' & Amblin' or historical-show bundle, creating bundle.yml, or when staged/ contains .bundle/ directories.
---

# Episode Synthesis Bundle

Assembles per-episode multi-asset bundles (`staged/<bundle-slug>.bundle/`) into a cohesive `16:9` MP4 master, `.yml` metadata sidecar, and `.vtt` caption file, then promotes the rendered output to `pending/` for standard `media-pipeline` ingestion and YouTube publication.

## Quick Start

1. Confirm all source assets in `~/ai/media-pipeline/just3ws-mike/<target>/staged/<bundle-slug>.bundle/` are synced and resident (non-zero bytes, not dataless).
2. Create or verify `bundle.yml` inside the `.bundle/` folder.
3. Transcribe `primary` (and any speech-bearing `supplemental_videos`) with `ztranscribe` to extract word/segment timestamps.
4. Map stills and supplemental clips to spoken cues (or explicit `cue_seconds`).
5. Render the `16:9` master with `ffmpeg`, generate `<bundle-slug>.yml` + `<bundle-slug>.vtt`, and promote to `<target>/pending/`.

For exact `ffmpeg` filter graphs, cue-mapping templates, and verification commands, see [PLAYBOOK.md](PLAYBOOK.md).

## Bundle Directory & `bundle.yml` Contract

Each synthesis unit lives in its own isolated directory inside `staged/` so multiple bundles can coexist without `ScanIntakeQueuesJob` ingesting any piece flat:

```text
~/ai/media-pipeline/just3ws-mike/<target>/staged/<bundle-slug>.bundle/
  bundle.yml
  <primary>.mp4
  <supplemental>.mp4
  pre-show-*.jpg
  post-show-*.jpg
  wheres-mike-*.png
```

Required and optional fields in `bundle.yml`:

```yaml
version: 1
mode: synthesis # synthesis | hold
target: ramblin-amblin
title: "<Episode Title>"
recorded_at: "YYYY-MM-DD"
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
  playlist_url: "https://www.youtube.com/playlist?list=..."
notes: |
  Optional operator context for description and cue placement.
```

## Non-Negotiable Guardrails

- **Wait for full sync**: Never synthesize while files are still uploading or dataless in Google Drive / Apple FileProvider. Verify `File.size > 0` and coordinate reads if cloud-backed.
- **No accidental flat ingest**: Keep raw bundle components inside `<bundle-slug>.bundle/` in `staged/`. Only promote the final rendered `<bundle-slug>.mp4`, `<bundle-slug>.yml`, and `<bundle-slug>.vtt` to `pending/`.
- **Preserve source bundle**: After promoting the synthesized master to `pending/`, move `<bundle-slug>.bundle/` to `~/ai/media-pipeline/just3ws-mike/_external_archive/bundles/` (never delete source masters before publication settles).
- **YouTube description hygiene**: Never include `\u2014` (em dashes) or raw `<` / `>` characters in generated titles or descriptions.
