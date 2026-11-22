---
name: the-sound-above-producer
description: Prepares, templates, verifies, and closes out weekly episodes of The Sound Above oral-history rewatch series from canonical episode YAML dossiers, diarized transcripts, era-specific Wayback Machine captures, Textream scripts, 3-Pane Broadcast Workbenches, and media-pipeline publication metadata. Use when preparing a new Sound Above episode (e.g., Episode 2), generating episode surfaces/bookmarks, polishing Textream spoken scripts, or closing out a recorded episode in media-pipeline.
---

# The Sound Above Producer

Standardizes weekly production of **The Sound Above** (`@just3ws-mike`, playlist `PLVcmLmfz2uyA`) around a single data-driven source of truth (`_data/episodes/episode-NN.yml` in `just3ws.github.io`) so every episode follows the proven Episode 1 blueprint with minimal friction.

## Non-Negotiable Principles

1. **Canonical Interview Convergence:** All video rewatches and chapter jumps converge on the hosted interview page (`/interviews/<slug>/`) with its chapters and diarized transcript. Never add detached raw YouTube iframes or duplicate `youtube.com/watch` bookmarks for Episodes 1-35.
2. **Primary-Source & Era-Specific Archival Grounding:** Pin every external historical link to an exact HTTP 200 Wayback Machine capture (`https://web.archive.org/web/<YYYYMMDDHHMMSS>/...`), never wildcard `*` URLs. Cross-check Whisper transcripts against primary 2007-2015 sources (e.g., `chicagoalt.net`, git logs, Manifesto ledger) to catch phonetic name mishearings before recording.
3. **Mike's Authentic Spoken Voice (Textream):**
   - Strictly first-person singular (`I` / `my`) for Mike's own actions; reserve `we`/`our` for genuine plurals.
   - Smooth out sibilant clusters (`s`/`z`/`sh`/`ts`/`sts`/`sks` and `s`-`th` collisions) while keeping proper nouns exact.
   - Format every scripted act with double-newline (`\n\n`) 2-3 sentence breath blocks and `showParagraphDividers = 1`.
   - Zero em dashes (`\u2014`) anywhere.
4. **Broadcast Arc:** `01. Starting Soon` (voiceover hook + series premise) -> `02. Monologue` (greeting + context) -> `03. Reaction` / `04. Split Screen` (open-ended unscripted rewatch driven by the 3-Pane Workbench via `BroadcastChannel('just3ws-interview-sync')`) -> `02. Monologue` (synthesis) -> `08. Outro` (credits + next episode tease).

## Weekly 5-Stage Production Workflow

1. **Stage 1: Deep Dossier & Transcript Forensics** -> Audit `_data/transcripts/<slug>.yml`, recover era-specific IA/WBM captures, cross-check git/Manifesto receipts, and populate `_data/episodes/episode-NN.yml`.
2. **Stage 2: Spoken Script & Textream Prep** -> Draft 6 acts (`Acts 1-3` intro, `Act 4` unscripted rewatch cues, `Acts 5-6` synthesis & outro), apply voice/sibilant polish, and compile `obs/teleprompter/episode-NN.textream`.
3. **Stage 3: Rendered Surfaces & Bookmarks** -> Render public Episode page + 3-Pane Live Broadcast Workbench (`/series/the-sound-above/episode-NN/workbench/`), update `assets/data/site-search-index.json` (`Cmd+Shift+K`), rebuild Jekyll, run `bundle exec rake localhost:sync`, and run `ruby bin/episode_bookmarks.rb --install`.
4. **Stage 4: Studio Pre-Flight & Recording** -> Verify OBS `910x1080` Split Screen, Logitech C920 Background Replacement (not Portrait), `The Sound Above - Staging` profile, Textream pinned to `XV275K P3` (`fixedDisplay`), and `overlay-state.json` cued to Episode NN.
5. **Stage 5: Post-Recording Closeout (`media-pipeline`)** -> Move `.mov` master into `~/ai/media-pipeline/just3ws-mike/the-sound-above/pending/`, run `bin/mp scan`, extract verified chapter timestamps from `MediaAsset#transcript_vtt`, curate YouTube title/description/tags/social copy via `media-metadata-curator` rules, and leave editorial approval for Mike in `https://media-pipeline.localhost/media_assets/<id>`.

For the full Episode YAML schema, template roadmap, and Wayback CDX verification commands, see [REFERENCE.md](REFERENCE.md).
