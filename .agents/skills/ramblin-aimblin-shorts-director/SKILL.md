---
name: ramblin-aimblin-shorts-director
description: Direct, audit, and optimize Ramblin' & AImblin' vertical YouTube Shorts using agy CLI structured runs, retention-first hooks, neural local TTS, safe-zone burned-in captions, and the 7-hour staging cadence.
---

# Ramblin' & AImblin' Shorts Director

Use this skill when auditing, tuning, or extending the **Ramblin' & AImblin'** vertical Shorts generation pipeline, running `agy`-backed editorial analysis, or calibrating the 7-hour staging cadence.

## Core Creative Standards (YouTube Shorts)

0. **Visual North Star (Ditko / Hybrid Montage + AdP Supercut):** Channel Steve Ditko's cosmic montages, Jack Kirby's photo-collages, Jim Steranko's graphic panels, and Dave McKean's mixed-media pastiche, paired with the `episode-synthesis-bundle` playbook (blurred pillarbox cutaways, 6-variant Ken Burns pan-and-zoom motion, and archive video supercuts). Go beyond a single medium: collide real archival artifacts (code, vintage PD/CC0 photography, diagrams, archive clips) with stark ink borders, Ben-Day halftone dot fields, dimensional rays, and asymmetrical fractured panel portals.
1. **0-to-2-Second Pattern Interrupt:** Every Short opens on `beat-hook` with a concrete tension, odd detail, or contradiction from the public archive (under 25 words). Never open with legal throat-clearing; AI disclosure belongs in the persistent watermark, lower-third, and description.
2. **One Thought, Fully Landed:** Give every Short one plain-language throughline and a complete arc: hook → setup → evidence → meaning → conclusion. Each beat advances that thought. A surprising connection belongs only when it makes the throughline clearer; cut a detour that needs a second explanation. The ending answers, sharpens, or honestly limits the hook before any callback.
3. **Spoken Rhythm and Emotion:** Keep `script_treatments` to 20-45 words per beat so cuts land every 6-10 seconds. Leave room for a reaction, breath, or pause; use sentence rhythm and punctuation rather than spoken stage directions. Zoe is curious and playfully incisive; Mike is grounded, warm, and specific. Close on `beat-closing` with a conclusion and a callback that points to the companion article.
4. **Visual Legibility & Safe Zones:** Shorts UI covers the bottom ~25% and right ~15% of a `1080x1920` frame. Keep burned-in ASS captions in the middle-lower safe zone (`MarginV=430`, `MarginR=140`), use the compact top-left watermark (`660x96`), and vary beat visuals (hook cover card, code-card motif for `github_file`, `what_would_verify` callout, progress bar, and closing card). Photo puppets, multiplied heads, squash-and-stretch, and impossible entrances are welcome when they clarify the thought. Keep faces and captions clear; put the weirdness in the image rhythm, not in an incoherent script.
5. **2-Voice Dialogue (Zoe + Mike's Authorized Voice) & Pronunciation Lexicon:** Alternate **Zoe (`macos:Zoe (Premium)`)** as the AI co-host and **Mike (`mike:chatterbox` via local `mlx-audio` Chatterbox Turbo conditioned on `h2n-calm-reflective-ref.wav`, with `macos:Daniel (English (UK))` fallback)** across beats for lively back-and-forth energy, normalized to `-14 LUFS` (`loudnorm=I=-14:TP=-1.5:LRA=11`). Apply `config/episode_pronunciations.yml` (aligned with `ztranscribe` vocabulary: `just3ws`, `SCMC`, `Ogilvie`, `UGtastic`, `zdots`, `PVL`) ONLY to TTS speech input, never mutating displayed captions. Attribute every voice used in `narration-manifest.json`, the integrated `beat-closing` credits panel (zero 4-second silent tail on Shorts), `manifest.json`, and Google Drive `assets/episodes/<slug>.assets.json`. Keep `espeak-ng` (`en-us`) as fallback. Never clone another real person's voice without explicit authorization.

## Using `agy` Safely in the Pipeline

`EpisodeAgyProvider` invokes `agy` non-interactively with strict JSON Schema enforcement and sandboxing. Codex is also available with `EPISODE_LLM_BACKEND=codex`; it uses `codex exec`, an isolated temporary working directory, a read-only sandbox, and a strict output schema:

```bash
EPISODE_LLM_BACKEND=agy \
EPISODE_AGY_MODEL=gemini-3-pro \
EPISODE_AGY_EFFORT=medium \
bundle exec rails runner "EpisodeDailyCycleJob.perform_now"
```

Non-negotiable boundary:

- Every public source passage MUST clear `EpisodeModelInputGate.with_model_input` and `EpisodeArtifactScreenService.screen` before `EpisodeAgyProvider.ask` is invoked.
- Every `agy` response MUST pass `EpisodeArtifactScreenService.screen` and contract validation before storage.
- Never pass `.env`, `.zdots.secrets`, private notes, or unreviewed local files into `agy`.
- Codex requires its CLI installed and authenticated for the service user. Configure `CODEX_BIN`, `EPISODE_CODEX_MODEL`, and optionally `EPISODE_CODEX_TIMEOUT` when needed.

## Running a Prompt & Retention Audit with `agy`

To analyze recent staged or published Shorts and propose prompt improvements:

1. Gather non-sensitive metrics (cycle hold reason codes from `storage/episode-daily-cycles/*.json`, YouTube retention/swipe-away stats, and current prompt versions in `EpisodeResearchProvider` and `EpisodeWritingProvider`).
2. Run a sandboxed `agy -p` analysis prompt asking for concrete prompt diffs targeting the highest-drop-off beat or most frequent hold reason.
3. Update prompts, bump `PROMPT_VERSION`, and verify with:

```bash
bundle exec rspec spec/services/episode_*_spec.rb spec/jobs/episode_daily_cycle_job_spec.rb
bin/mp-lint
```

## Public Domain / CC0 Collage Vault

Use `bin/mp-episode-pd-vault` to curate verified `CC0-1.0`, `PD-USGov`, `PD-Old`, and `PD-Mark` images and audio beds into `storage/episode-pd-assets/` (mode `0600`, exact SHA-256 manifest):

```bash
bin/mp-episode-pd-vault list
bin/mp-episode-pd-vault fetch \
  --url "https://ids.si.edu/ids/deliveryService?id=..." \
  --id smithsonian-blueprint-01 --kind image --license CC0-1.0 \
  --source-url "https://www.si.edu/object/..." \
  --title "Vintage Blueprint" --tags blueprint,systems,architecture
```

When verified PD assets exist in the vault, `EpisodeRenderBundleService` automatically composites tag-matched PD images behind translucent Shorts cards (duotone grade + Ken Burns motion) and mixes verified CC0 audio beds under narration, recording every used asset's `asset_id`, `sha256`, `license`, and `source_url` in `manifest.json`.

On every Drive handoff, `EpisodeDriveAssetArchiveService` automatically mirrors used PD assets (content-addressed and deduplicated) plus per-episode provenance ledgers into Google Drive at `My Drive/ai/media-pipeline/just3ws-mike/ramblin-aimblin/assets/`:

- `assets/files/<asset_id>-<sha12><ext>`: immutable deduplicated backup of every used PD/CC0 image or audio file.
- `assets/library.json`: master index mapping each archived asset to its license, source URL, SHA-256, and `used_in_episodes`.
- `assets/episodes/<article_slug>.assets.json`: per-episode provenance ledger of all cited public sources and used PD/CC0 assets.

## 13-Hour Prime Staging Cadence

- `config/recurring.yml` schedules `EpisodeDailyCycleJob` (`ramblin_aimblin_episode_cycle`) `every 13 hours`. Because `gcd(13, 24) = 1`, runs naturally shift across all global timezones (~1.8/day), balancing fast feedback batches against YouTube's high-frequency repetitive-content throttle.
- `EpisodeDailyCycleStore` enforces slot keys (`YYYY-MM-DDTHH` in `America/Chicago`) and a 12.5-hour `MINIMUM_INTERVAL` to prevent catch-up bursts.
- Successful runs stage private bundles (`privacy: "private"`) to Google Drive `pending/` and archive used PD/CC0 assets + full provenance to `assets/`. Do not enable unattended public paired release until `MP-004.08` rollback and pilot criteria are verified.
