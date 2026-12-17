# Clip Mining and Multi-Clip Montage Shorts

`mp clip-montage` lets you mine quotable moments from catalog recordings and assemble external tutorial clips from sibling repositories such as `phalanx-duel` into vertical `1080x1920` Shorts and montages. Scheduled discovery uses only currently public sources. Private or rotated recordings can be searched and previewed locally, but they cannot be reused in a public clip until their source publication is restored.

Every build leaves original source files untouched, strips container metadata (`-map_metadata -1`), applies **Strategy C (`broadcast_level`)** EBU R128 audio conditioning by default (`highpass`, `adeclick`, `dynaudnorm`, `loudnorm`), burns in safe-zone ASS captions (`MarginV=380`), and extracts three QC keyframes (`kf_start.jpg`, `kf_mid.jpg`, `kf_end.jpg`) into a private local preview directory.

## 1. Search Transcripts for Gold (Catalog + 15-Year UGtastic/Coderwall Archive)

Search across all `MediaAsset` VTT transcripts (including vaulted/private and unpublished recordings, excluding `canceled` and `duplicate` assets), or search the `just3ws.github.io/_data/transcripts/` archive (200+ UGtastic interviews, Coderwall sessions, and conference talks):

```bash
bin/mp clip-montage search "small ordinary detail" --target ramblin-amblin
bin/mp clip-montage search "Software Craftsmanship" --archive
bin/mp clip-montage search "Koans|pairing" --all --limit 10
```

Catalog hits print `asset_id`, status/privacy, duration, and exact `MM:SS -> MM:SS` VTT timestamps. Archive hits resolve speaker names and roles from `speaker_map` alongside the turn index and matching excerpt.

## 2. Author a Montage Manifest (YAML or JSON)

### Framing Modes (`framing: auto | pillarbox | crop`)

- `auto` (default): probes each clip's display aspect ratio (accounting for phone rotation). Vertical `9:16` clips fill the frame; landscape `16:9` clips (UGtastic two-person interviews, Coderwall demos, Phalanx Duel screen captures) automatically render with a **blurred 9:16 background + sharp full-width 16:9 foreground**, leaving clean space above for speaker/title badges and below for burned-in captions.
- `pillarbox` / `crop`: force blurred-pillarbox or center-crop per manifest or per clip.

### Still-photo motion and recursive frames

`photo_overlays` can place still photos over the assembled video while its audio continues. The default treatment fills the vertical frame with a blurred enlargement and a sharp, fitted original. `motion: kaleidoscope` folds a still into mirrored quadrants with two nested copies, creating a recursive camera-within-camera frame. Kaleidoscope entries can set `brightness` (`-0.3..0.5`), `contrast` (`0.5..2.0`), `saturation` (`0..2.5`), and `phase_degrees` (`-180..180`). Color phase and brightness pulse at the configured `pulse_bpm`, lifting dark show photos while making their color drift with the music. `motion: gilliam_cutout` requires `crop: [x, y, width, height]`; it makes a circular alpha cutout and animates it with phase-shifted bounce, rotation, and seeded frame jitter, so duplicate entries can make a portrait interact with itself. Use only photos with suitable reuse rights, and verify source files are hydrated before rendering.

Set `audio_waveforms: true` to render one live waveform lane per clip source. The sources keep a shared timeline; stereo channels stack within each colored lane, and each lane enters and leaves with its source audio. The lines are generated from the clip audio after trimming and before the final mix, so they expose the actual sound activity rather than a decorative proxy. Set `waveform_y` to move lanes vertically when they would overlap captions; the default is `1510` and valid values are clamped to `700..1500`.

### Guest Attribution and Consent Provenance

For interview or multi-speaker clips, add `speaker:` and optional `archive_source:` on each clip. The builder renders a clean attribution badge and marks `guest_review_required: true` in `manifest_result.json` so guest-consent and editorial holds remain explicit.

### Example A: Mining and Chaining Catalog Clips (`asset_id`)

```yaml
title: "The Small Habit That Makes a Morning Easier"
output_slug: "small-habit-easier-morning"
target_slug: "ramblin-amblin"
audio_preset: "broadcast_level"   # broadcast_level (Strategy C), gentle_smooth (Strategy B), or none
crf: 22
auto_captions: true               # slices and time-shifts source VTT cues automatically
clips:
  - asset_id: 277
    start: "00:00"
    end: "01:08.9"
  - asset_id: 277
    start: "01:11.4"
    end: "01:23.5"
overlays:
  - style: "terminal"             # header, terminal, or badge
    start: "00:49.7"
    end: "01:08.6"
    text: "> thinking: \"Would an idiot do this?\"\n> answer: YES -> aborting command."
```

### Example B: External Tutorial Series Participation (`source_path`, e.g., Phalanx Duel)

External repositories (such as Phalanx Duel tutorial captures) can participate in the exact same rendering and intake workflow by referencing local `source_path` files (with optional `vtt_path` sidecars) and setting `target_slug: "phalanx-duel"`:

```yaml
title: "Phalanx Duel: Turn Resolution in 45 Seconds"
output_slug: "phalanx-duel-turn-resolution-short"
target_slug: "phalanx-duel"
audio_preset: "broadcast_level"
clips:
  - source_path: "~/github.com/just3ws/phalanx-duel/recordings/turn-setup.mp4"
    vtt_path: "~/github.com/just3ws/phalanx-duel/recordings/turn-setup.vtt"
    start: "00:04.0"
    end: "00:22.0"
    label: "Step 1: Combat Declaration"
  - source_path: "~/github.com/just3ws/phalanx-duel/recordings/turn-resolve.mp4"
    vtt_path: "~/github.com/just3ws/phalanx-duel/recordings/turn-resolve.vtt"
    start: "00:10.0"
    end: "00:34.0"
    label: "Step 2: Damage & State Sync"
```

## 3. Build a Local Preview and Review

```bash
bin/mp clip-montage build path/to/montage.yml
```

Outputs are written to `storage/clip_montages/<output_slug>/` (mode `0700`):

- `<output_slug>.mp4` (vertical `1080x1920`, H.264/AAC, `+faststart`, metadata stripped)
- `<output_slug>.ass` and `<output_slug>.vtt` (re-timed captions)
- `kf_start.jpg`, `kf_mid.jpg`, `kf_end.jpg` (visual QC keyframes)
- `manifest_result.json` (SHA-256, duration, EBU R128 loudness metrics, source clip audit)

## 4. Stage into `media-pipeline` for Publication

Only after reviewing the local preview, pass `--stage` (or copy the MP4 manually into `~/ai/media-pipeline/just3ws-mike/<target_slug>/staged/`):

```bash
bin/mp clip-montage build path/to/montage.yml --stage
```

Manual `--stage` leaves the rendered Short in `staged/`. The scheduled extractor promotes a generated clip directly into hydration when its target is configured with `editorial_review_required: false`. It then follows normal identity, title, technical-quality, named release-policy, and shared YouTube quota guards. A guest or archive attribution creates a `guest_review_required` hold; a catalog source that is no longer public creates a `source_not_public` hold.

Automated discovery samples only catalog videos with a remote ID and current `public` visibility. A rotated private source is not reused for a new public clip unless it is made public again through the ordinary target policy.

## 5. Recurring Daily Extraction Schedule

`ClipMontageExtractJob` is scheduled in `config/recurring.yml` (`clip_montage_extract_cycle`, every day at `7am America/Chicago`).

- Drop one or more YAML or JSON manifests into the private local queue directory: `storage/clip_montages/queue/` (sorted alphabetically, e.g. `01-palantir-commute.yml`, `02-phone-audio.yml`).
- Each morning at 7am, the worker renders the next vertical Short with Strategy C audio conditioning. For targets configured for automatic publication, it promotes the rendered recording into hydration; otherwise it leaves the file in `staged/`.
- A private or otherwise ineligible source moves its manifest to `storage/clip_montages/held/` with a JSON reason record. Successful manifests move to `storage/clip_montages/completed/`.
- When the queue is empty, the job discovers and enqueues clips from currently public Ramblin' & Amblin' sources by default. Set `CLIP_MONTAGE_AUTO_DISCOVER=false` to disable scheduled discovery.

## 6. Intelligent AI Discovery (`mp clip-montage discover`)

Like `Ramblin' & AImblin'`, you can draw a seeded sample of VTT transcripts and let the configured episode language-model provider propose grounded multi-clip Short manifests under a strict JSON Schema. The current editorial center is beauty in ordinary life: small choices, waiting, walking, practical care, and the sounds that make a place recognizable. Three everyday lenses are selected reproducibly from the seed and included in each proposal request.

```bash
bin/mp clip-montage discover --target ramblin-amblin --sample 8
bin/mp clip-montage discover --target ramblin-amblin --seed 20261121-morning --enqueue
```

Every proposed clip is deterministically validated against real database `MediaAsset` IDs, durations, and overlapping VTT cues before any YAML manifest is written to `storage/clip_montages/proposals/` (or `queue/` with `--enqueue`). The Codex provider receives only the supplied prompt payload and image inputs; local command, browser, and app tools are disabled. Every draw is logged content-free in `storage/clip_montages/discovery_ledger.jsonl`.
