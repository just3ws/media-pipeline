# Angine de Poitrine (2026-11-30) Multi-Cam Supercut Plan

**Status**: Planned (Execute after Dec 5 `launchd` sweep completes)
**Target Playlist**: `PLaoHNywA8owE` (*Angine de Poitrine with zouz - 2026-11-30*)
**Companion Episode**: `#594` (`https://youtu.be/C33erPK8u-c`)

---

## 1. Core Architecture

Use *Choose Joy with CJ*'s continuous full-set recording (`9z3roD9s6rc`, `1:13:59`) as the unbroken `t = 0..4439s` master audio timeline, and align all Night 2 (`2026-11-30`) audience videos onto that timeline via `16 kHz` mono PCM FFT audio cross-correlation.

## 2. Pipeline Steps (Post Dec 5 Sweep)

1. **Harvest Night 2 Pool**:
   - Inspect `~/Library/Logs/angine-2026-11-30-sweep.log` after Dec 5 `18:00` CT.
   - Download all `PLaoHNywA8owE` videos + `.info.json` into `~/ai/media-pipeline/just3ws-mike/_external_archive/angine-2026-11-30-supercut/`.
2. **Audio Cross-Correlation Sync**:
   - Extract `16 kHz` mono WAV from `9z3roD9s6rc` (master clock) and each audience clip.
   - Compute exact `offset_seconds` and correlation confidence for every clip; emit a timeline manifest (`supercut.yml`).
3. **Visual Timeline Assembly (`ffmpeg`)**:
   - **Single-cam spans**: Full-frame `1920x1080` video locked to `offset_seconds` with subtle lower-third credit (`Channel / Angle`).
   - **Multi-cam overlaps**: Side-by-side split-screen (`hstack`), picture-in-picture, or 6–8s beat-matched angle cuts.
   - **Audio-only gaps**: Pre-show/light-show stills (`8fce9eca...`, `a5585f1b...`) or `"Where's Mike?"` crowd frames (`f8fc80f8...`, `IMG_20261201_190933794_HDR.jpg`) over the continuous live audio, closing with the departing-crowd clip (`73a99847...`).
4. **Rights & Visibility**:
   - Because the visual angles come from other audience uploaders, keep the finished supercut **private or unlisted** (unless individual uploaders grant public permission).
