# Playlist Editorial Control Levels Specification

## Document Metadata

- **Status**: Implementation Contract
- **Author**: Platform Architecture
- **Ecosystem**: `media-pipeline` (@just3ws-mike)
- **Compliance**: Zero literal em dashes (`\u2014`), Ponytail Principle (Rungs 1 to 4)

---

## 1. Executive Summary & Purpose

This specification governs how media assets transition across enrichment and publication gates based on the **Editorial Control Tier** and each target's configured publication policy. It eliminates generic editorial holds on the low-risk *Phalanx Duel*, *Chicago Code Camp*, *Ramblin' & AImblin'*, and rotating *Ramblin' & Amblin'* playlists. Concrete title, identity, technical, evidence, guest-consent, cancellation, and quota guards remain named and actionable. High-touch historical oral archives retain mandatory human review.

---

## 2. Six-Tier Editorial Taxonomy

Each series registered in `_data/media_intake_targets.yml` and synchronized into `media_targets` maps to one of six discrete tiers:

| Tier | Tier Key | Exemplar Series | Review Policy | Ingress Requirements | Auto-Clear Contract |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **0** | `synthetic_tracer` | `panoramic-view-tracer` | Pure synthetic media | None | Immediate bypass on ingest; zero human gates. |
| **1** | `curated_vault` | `phalanx-duel`, `chicago-code-camp` | Author-curated screencast | Optional metadata and VTT companions | No generic human-review hold when the target setting is false. Title, identity, technical failure, and quota guards still apply. |
| **2** | `solo_desk` | `studio-workbench`, `errata` | Host at engineering desk | Signed manifest with metadata and VTT companions | Auto-cleared after signature and evidence checks, title approval, and a passing current AV grade. |
| **3** | `policy_synthesis`| `ramblin-aimblin` | Automated AI synthesis | Pinned package, render bundle, paired article URL | No generic human-review hold. Auto-release requires exact evidence verification; failed checks report named reason codes. |
| **4** | `public_field` | `ramblin-amblin` | Owner's personal vlog and field notes | Raw MP4 or generated clip manifest | No generic human-review hold. Hold only on a named guard with a concrete explanation. The 3-day playlist rotation and 2-video carry tail provide the default release lifecycle; evergreen selection is explicit. |
| **5** | `flagship_oral` | `the-sound-above`, `marginalia` | Multi-source oral history and historical archive | Dossier, Textream script, audio recovery | Never auto-cleared. High-touch closeout review required. |

---

## 3. Data Contracts & Schema

### 3.1 Target and asset policy

Each playlist has a required `config/media_targets/<slug>.yml` file defining its initial `default_privacy`, `editorial_review_required`, `default_audio_language`, and `youtube_contains_synthetic_media` stance. `TargetSyncService` overlays these policy values onto playlist metadata during `bin/mp sync` and fails if a configured playlist has no policy file. `ScanIntakeQueuesJob` copies privacy and generic-review defaults onto newly discovered physical assets; existing assets retain their explicit per-asset choices. The upload uses the target's language and synthetic-media disclosure defaults. Exact-hash evidence, title, identity, technical, consent, cancellation, and quota guards remain independent. The synthetic tracer also remains test-only. Tier 3 requires exact-hash release evidence even though generic human review is false.

`youtube_contains_synthetic_media` is the playlist default for the YouTube `status.containsSyntheticMedia` upload property. Phalanx Duel, Chicago Code Camp, and the generated Ramblin' & AImblin' target default to true per operator direction. Ramblin' & Amblin' defaults to false: AI-assisted titles and descriptions do not make authentic recorded video/audio synthetic media.

## 4. Pipeline Execution & State Machine

### 4.1 Ingress detection

The scanner preserves the asset-level policy on existing records. New records inherit the database default. The effective gate is evaluated during enrichment and again during publication.

### 4.2 Clearance at enrichment

- Tier 0 bypasses the ordinary editorial gate only when the target is configured as the test-only tracer.
- Tiers 1 and 2 can auto-clear through `EditorialSidecarReviewService`. After reviewing the recording, a trusted local producer can call `attest(target:, video_path:, title:, review:)` and place the returned token in `editorial_review_attestation` in the stem-based `.manifest.json`. Pass the same approval fields used for a human review, including rationale. The attestation uses the local Rails message verifier and binds the target, title, recording hash, metadata hash, and VTT hash.
- The enrichment hook requires an approved title, the exact signed companions, the same VTT in the catalog, and a current `good` or `warn` AV grade with completed audio measurements. It records a review and evidence event. Before upload, the publication job rechecks the staged master, title, and captions against the review event.
- Tier 3 uses `EpisodeAutomatedPipelineReleasePolicyService`. Exact package, source catalog, render, media, captions, disclosure, and paired-article checks remain mandatory and emit named error codes.
- Tier 4 has no blanket consent/sensitivity gate. A hold must name the guard and explain the evidence that triggered it; unflagged personal vlog recordings proceed to the normal technical and quota gates. The 3-day playlist rotation and 2-video carry tail provide the default release lifecycle; evergreen selection is explicit.
- Tier 5 retains mandatory human closeout review.

### 4.3 Transition Outcomes

- **Cleared**: Master file moves from `processing/` to `enriched/`; status becomes `:enriched`; `PublishDispatchJob` is triggered.
- **Held**: Master file moves to `blocked/`; status becomes `:blocked`; `error_message` names the triggered guard and its evidence or reason code. Generic editorial holds are not created for configured low-risk targets.

---

## 5. Technical Quality Calibrations (`VideoAutoGradeService`)

The automated quality grader measures video, audio, and transcript health quota-free via local `ffprobe` and `ffmpeg -af loudnorm`:

```ruby
# Calibrated parameters:
MIN_FPS                 = 23.0
MIN_HEIGHT_PX           = 480
PREFERRED_HEIGHT_PX     = 720

TARGET_INTEGRATED_LUFS  = -14.0
INTEGRATED_WARN_LOW     = -28.0    # Relaxed from -23.0 for natural conversational desk audio
INTEGRATED_WARN_HIGH    = -6.0     # Relaxed from -9.0; only flags severe distortion
TRUE_PEAK_WARN_DBFS     = 1.5      # Relaxed from -1.0; accounts for inter-sample spikes
LRA_WARN_HIGH           = 25.0     # Relaxed from 20.0 for dynamic presentation audio

WPM_WARN_LOW            = 30.0     # Relaxed from 60.0 for deliberate UI walkthroughs
WPM_WARN_HIGH           = 260.0    # Relaxed from 220.0 for natural rapid explanations
MIN_TRANSCRIPT_WORDS    = 20       # Relaxed from 50 for concise bumpers and snippets
```

**Rule of Separation**: Quality notes (e.g. dynamic range observations, conversational pacing) are stored for human inspection in `sidecar_data["auto_grade"]` but do **not** trigger an automatic editorial hold unless an objective technical defect (`score == "fail"`) is detected.

---

## 6. Batch Operator CLI Specification (`bin/mp review`)

### 6.1 Command Interface

```bash
bin/mp review list [--target SERIES_SLUG]
bin/mp review inspect ASSET_ID
bin/mp review clear ASSET_ID [ASSET_ID ...]
bin/mp review batch --target SERIES_SLUG
bin/mp review batch --target SERIES_SLUG --apply [--rationale TEXT]
```

Each row reports the hold and current release blocker without including paths or transcript content. `batch` previews by default and applies only when target policy permits release and all named guards pass. `clear` can reuse a passing review or record a human review with `--decision`, `--quality`, `--consent`, `--rights`, `--sensitive-content`, `--metadata-approved`, and `--rationale`. A generated title is usable unless explicitly marked `review_required`; pending titles require separate approval. The CLI preserves independent identity, upload reconciliation, cancellation, and transcription guards.

### 6.2 Recoverable queue moves

The CLI locks and revalidates each asset independently. It verifies the resident video's SHA-256 before moving files, refuses destination conflicts, and moves companions before the master. If a retry finds the master already in `enriched/`, it verifies the destination against the catalog hash before completing the catalog transition. Dispatch is scheduled after commit through the existing quota-aware publish dispatcher.

The operator can explicitly waive the editorial requirement for a held Phalanx Duel or Chicago Code Camp recording with an approved title and catalog hash. Each waiver is recorded against the target, exact recording, and title. Existing editorial decisions take precedence. The waiver makes a recording eligible for normal batch release and leaves its current queue state in place until that release runs.

## 7. Verification & Quality Gates

To confirm stability across all 9 subsystems before operational release:

1. **Linter & Static Analysis**: `bin/mp-lint` (12/12 gates pass, 0 Brakeman warnings, 0 literal em dashes).
2. **Typecheck**: `bin/mp-typecheck` (36/36 signatures valid).
3. **Automated Suite**: `bundle exec rspec` (all target tier specs and auto-grade examples pass).
4. **Drift Audit**: Verify 0 orphan sidecars and 0 queue drift via `bin/mp drive audit`.
