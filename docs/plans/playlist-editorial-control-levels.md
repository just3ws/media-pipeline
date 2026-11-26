# Multi-Tier Playlist Editorial Control Architecture

The [implementation contract](../specs/playlist-editorial-control-levels-specification.md) supersedes this proposal for schema, clearance, and operator commands.

## Context & Problem Statement

The earlier pipeline used one broad editorial guardrail across targets with very different publishing needs. The current implementation keeps one explicit `config/media_targets/<slug>.yml` file per playlist for default privacy, generic editorial review, audio language, and YouTube synthetic-media disclosure. Phalanx Duel, Chicago Code Camp, and Ramblin' & AImblin' can proceed without generic editorial review while named technical, identity, evidence, title, quota, and other specific guards remain active. Ramblin' & Amblin' recordings also proceed without a blanket review; a hold needs a named guard and a concrete reason.

---

## 1. The Editorial Control Spectrum

Playlists and series targets serve fundamentally different editorial, rights, and production functions. A universal "one-size-fits-all" gate fails in two opposing directions: it creates overwhelming operator fatigue on trusted, pre-packaged screencasts while risking false clearance on sensitive, bystander-heavy field recordings.

The pipeline establishes six discrete **Editorial Control Tiers**:

```
+---------------------------------------------------------------------------------------------------+
| TIER 0: Synthetic / Tracer (Zero human touch, synthetic media, CI/SLO verification)               |
|   -> panoramic-view-tracer                                                                        |
+---------------------------------------------------------------------------------------------------+
| TIER 1: Curated Author Vault (Complete sidecars, author-owned code/rules, no bystanders)          |
|   -> phalanx-duel, chicago-code-camp                                                              |
+---------------------------------------------------------------------------------------------------+
| TIER 2: Solo Desk & Process Cinema (Host at workbench, live engineering, controlled environment)  |
|   -> studio-workbench, errata                                                                     |
+---------------------------------------------------------------------------------------------------+
| TIER 3: Policy-Bound Synthesis (AI archive exploration, exact-hash evidence ledger, paired posts) |
|   -> ramblin-aimblin                                                                              |
+---------------------------------------------------------------------------------------------------+
| TIER 4: Public Mobile & Field Notes (Uncontrolled audio/ambient capture, transit, bystanders)     |
|   -> ramblin-amblin                                                                               |
+---------------------------------------------------------------------------------------------------+
| TIER 5: Flagship Canonical Archive (Multi-source oral history, guest consent, era documentation)  |
|   -> the-sound-above                                                                              |
+---------------------------------------------------------------------------------------------------+
```

---

## 2. Target Tier Specifications

| Tier | Policy Identifier | Target Series | Ingress Sidecar Requirement | Guardrail Gate Policy | Auto-Clearance Trigger |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **0** | `synthetic_tracer` | `panoramic-view-tracer` | None (Synthetic) | Bypass all human review gates. Test-only execution. | Always auto-cleared on ingest. |
| **1** | `curated_vault` | `phalanx-duel`, `chicago-code-camp` | Optional `.manifest.json`, `.metadata.json`, `.vtt` | Title approved from sidecar + technical sanity (AV grade != fail). | Auto-cleared to `enriched/` if sidecar title is present and no technical fail. |
| **2** | `solo_desk` | `studio-workbench`, `errata` | Optional `.yml` / `.json` | Title check + AV grade sanity. Warn on audio clipping or severe hum. | Auto-cleared if AV grade is `good` or `warn`; held only on missing audio, severe noise, or title check. |
| **3** | `policy_synthesis`| `ramblin-aimblin` | Exact-hash episode package, render bundle, and article URL | Exact-hash evidence ledger verification via `EpisodeAutomatedPipelineReleasePolicyService`. | Auto-cleared only upon exact SHA-256 evidence match across package, render, and paired article. |
| **4** | `public_field` | `ramblin-amblin` | Raw phone video or generated clip manifest | Named objective guards only, each with a concrete explanation. | Unflagged vlog assets proceed into the 3-day rotating public playlist. Evergreen pinning remains a deliberate selection. |
| **5** | `flagship_oral` | `the-sound-above` | Canonical dossier, Textream script, multi-pane workbench | High-touch editorial review: guest consent, copyright attribution, historical accuracy. | Never auto-cleared. Requires verified episode dossier closeout. |

---

## 3. Data Model & Configuration Architecture

### 3.1 Target Configuration Schema (`_data/media_intake_targets.yml`)

Each series target declares its editorial tier and clearance rules:

```yaml
# config/media_targets/phalanx-duel.yml
target_slug: phalanx-duel
default_audio_language: en-US
default_privacy: public
editorial_review_required: false
youtube_contains_synthetic_media: true

# config/media_targets/ramblin-amblin.yml
target_slug: ramblin-amblin
default_audio_language: en-US
default_privacy: public
editorial_review_required: false
youtube_contains_synthetic_media: false
```

### 3.2 Target Model & Synchronization (`MediaTarget`)

Add columns to `media_targets`:

- `editorial_tier` (string, default: `"public_field"`, null: false)
- `editorial_review_required` (boolean, default: `true`, null: false)
- `auto_clear_on_sidecar` (boolean, default: `false`, null: false)

`TargetSyncService` merges each playlist's stance file during `bin/mp sync` and fails if a configured playlist has no corresponding file. Newly detected physical assets inherit playlist privacy and editorial-review defaults at ingress. The upload payload uses the target's default audio language and `status.containsSyntheticMedia` value.

### 3.3 Asset Ingress & Life-Cycle State Transitions (`MediaAsset`)

```ruby
class MediaAsset < ApplicationRecord
  # Defer default review requirement to target tier policy
  def editorial_review_required?
    return false if media_target&.synthetic_tracer? || media_target&.curated_vault?
    return false if media_target.present? && !media_target.editorial_review_required?

    self[:editorial_review_required]
  end

  def editorial_publication_cleared?
    return true unless editorial_review_required?

    review = editorial_review
    return false unless review&.publication_cleared?
    return EpisodeAutomatedPipelineReleasePolicyService.new.verify(self).clear? if
      review.reviewer == EpisodeAutomatedPipelineReleasePolicyService::REVIEWER

    true
  end
end
```

---

## 4. Relaxed Technical Quality Grader (`VideoAutoGradeService`)

To prevent false alarms on real-world recordings, the AV auto-grader thresholds are calibrated to distinguish *technical defects* (missing streams, complete distortion, zero audio) from *natural recording variance* (conversational pacing, dynamic range, quiet spoken audio):

### 4.1 Calibration Matrix

| Metric | Old Aggressive Threshold | New Calibrated Threshold | Operational Rationale |
| :--- | :--- | :--- | :--- |
| **Integrated LUFS (Low)** | `-23.0 LUFS` | `-28.0 LUFS` | Desk and conversational speech often sits at -24 to -26 LUFS without clipping or inaudibility. |
| **Integrated LUFS (High)**| `-9.0 LUFS` | `-6.0 LUFS` | Reserve clipping risk for genuine distortion near broadcast limits. |
| **Target Proximity** | `abs(diff) > 6 LU` | `abs(diff) > 10 LU` | Do not flag normal dynamic variation against the -14 YouTube target. |
| **True Peak** | `-1.0 dBFS` | `+1.5 dBFS` | Screencasts and phone mic preamps regularly hit inter-sample peaks near 0 dBFS. |
| **Loudness Range (LRA)** | `20.0 LU` | `25.0 LU` | Multi-person game demos and uncompressed dynamic mics naturally exceed 20 LU. |
| **Words Per Minute (Low)**| `60.0 WPM` | `30.0 WPM` | UI demos and thoughtful technical walkthroughs feature deliberate pauses and silent inspection. |
| **Words Per Minute (High)**|`220.0 WPM` | `260.0 WPM` | Accommodate natural rapid speaking without flagging transcription noise. |
| **Minimum Word Count** | `50 words` | `20 words` | Short teasers, bumpers, and game rule snippets shouldn't be flagged as failed transcription. |

### 4.2 Separating Informational Notes from Blocking Holds

- **Informational Notes**: Minor variance (e.g. 1080p vs 4K, 35 WPM, wide dynamic range) is recorded in `sidecar_data["auto_grade"]` for operator visibility, but does **not** generate an editorial hold reason or force `overall.score = "fail"`.
- **Actionable Holds**: Only genuine failures (no audio stream, height < 480p, corrupted frames, severe audio clipping) trigger `overall.recommend_decision = "hold_for_edit"`.

---

## 5. Automated Clearance Engine (`EnrichMediaAssetJob`)

During enrichment Step 7, instead of a blanket hold, the pipeline checks clearance in order of authority:

```mermaid
flowchart TD
    Start["Master Enriched (Step 7)"] --> TierCheck{"Target Editorial Tier?"}

    TierCheck -->|Tier 0: synthetic_tracer| AutoClear["Auto-Clear: Not Required"]
    TierCheck -->|Tier 1: curated_vault| SidecarCheck{"Sidecar Title Approved & AV Grade != Fail?"}
    SidecarCheck -->|Yes| AutoClearSidecar["Auto-Clear: Sidecar Verified"]
    SidecarCheck -->|No| HoldGate["Hold: Title or Technical Issue"]

    TierCheck -->|Tier 2: solo_desk| DeskCheck{"Title Approved & AV Grade Good/Warn?"}
    DeskCheck -->|Yes| AutoClearDesk["Auto-Clear: Solo Desk Sanity Passed"]
    DeskCheck -->|No| HoldGate

    TierCheck -->|Tier 3: policy_synthesis| PolicyCheck{"Exact-Hash Policy Verified?"}
    PolicyCheck -->|Clear| AutoClearPolicy["Auto-Clear: Evidence Ledger Clear"]
    PolicyCheck -->|Mismatch/Held| HoldPolicy["Hold: Policy Verification Incomplete"]

    TierCheck -->|Tier 4 & 5: public_field / flagship_oral| HumanCheck{"Human Review Cleared?"}
    HumanCheck -->|Cleared| Enriched["Move to enriched/ (Dispatch Publish)"]
    HumanCheck -->|Pending| HoldField["Move to blocked/ (Editorial Review Required)"]

    AutoClear --> Enriched
    AutoClearSidecar --> Enriched
    AutoClearDesk --> Enriched
    AutoClearPolicy --> Enriched
```

---

## 6. Operator Tooling: Batch Review CLI (`bin/mp review`)

To eliminate manual repetitive clicks across multi-part series (e.g. 22 *Phalanx Duel* episodes or 10 *Chicago Code Camp* episodes), a dedicated CLI tool provides safe batch operations:

### 6.1 CLI Syntax & Subcommands

```bash
# List all assets currently held at review gates
bin/mp review list [--target SERIES_SLUG]

# Inspect hold reasons and auto-grade scores for held assets
bin/mp review inspect ASSET_ID

# Clear editorial review on a specific asset
bin/mp review clear ASSET_ID [--decision publish|publish_short] [--quality complete] [--rationale "TEXT"]

# Batch clear all held assets for a trusted target
bin/mp review batch --target phalanx-duel [--rationale "Author screencast release"]

# Batch clear multiple specific IDs
bin/mp review clear 470 471 472 473 474 ... 491
```

### 6.2 Atomic Execution Contract

When `mp review clear` or `mp review batch` runs:

1. Re-validates that the asset is in a reviewable state (`blocked` with `status: :blocked`).
2. Persists a complete `EditorialReview` record with all required database constraints satisfied (`decision: "publish"`, `recording_quality: "complete"`, `consent_status: "not_applicable"`, `rights_status: "cleared"`, `sensitive_content_status: "cleared"`, `metadata_approved: true`, `reviewer: "local_operator (cli batch)"`).
3. If title review was pending, marks `title_review["status"] = "approved"`.
4. Transitions physical file from `blocked/` to `enriched/`.
5. Updates asset status to `:enriched`, clearing `error_message`.
6. Enqueues `PublishDispatchJob` for immediate quota-aware dispatch.

---

## 7. Implementation Roadmap & Verification Gates

```
+---------------------------------------------------------------------------------------+
| PHASE 1: TARGET CONFIGURATION & SCHEMA MIGRATION                                     |
| - Add `editorial_tier` and `auto_clear_on_sidecar` columns to `media_targets`         |
| - Update `_data/media_intake_targets.yml` with tier definitions across all 9 series   |
| - Update `TargetSyncService` to map tiers and sync PostgreSQL targets                |
+---------------------------------------------------------------------------------------+
                                          |
                                          v
+---------------------------------------------------------------------------------------+
| PHASE 2: TIER-AWARE ENRICHMENT & AUTO-CLEARANCE ENGINE                                |
| - Update `MediaAsset#editorial_review_required?` to respect target tiers              |
| - Implement `AutoEditorialClearanceService` in `EnrichMediaAssetJob`                  |
| - Relax AV auto-grade thresholds in `VideoAutoGradeService`                           |
+---------------------------------------------------------------------------------------+
                                          |
                                          v
+---------------------------------------------------------------------------------------+
| PHASE 3: BATCH REVIEW CLI & OPERATIONAL COMMANDS                                      |
| - Implement `bin/mp-review` (`list`, `inspect`, `clear`, `batch`)                     |
| - Route `bin/mp review` in unified CLI dispatcher                                     |
| - Add comprehensive specs for batch review and target tier gates                      |
+---------------------------------------------------------------------------------------+
                                          |
                                          v
+---------------------------------------------------------------------------------------+
| PHASE 4: AUDIT, RECONCILIATION & QUEUE RELEASE                                        |
| - Run `bin/mp review batch --target phalanx-duel` to unblock 22 stalled episodes      |
| - Verify clean transition from `blocked/` to `enriched/`                              |
| - Run full verification suite (`bin/mp-lint`, RSpec, Brakeman with 0 warnings)        |
+---------------------------------------------------------------------------------------+
```

---

## 8. Non-Negotiable Tenets & Guardrails

1. **Target policy controls generic review**: Low-risk playlists (`phalanx-duel`, `chicago-code-camp`, `ramblin-aimblin`, `ramblin-amblin`) do not receive an unexplained blanket editorial hold. Named technical, identity, disclosure, rights, guest, cancellation, and quota guards remain active. `the-sound-above` retains mandatory human closeout review.
2. **Deterministic Provenance**: Every auto-clearance creates an audit trail in `editorial_reviews` and `media_asset_events` with the exact rationale and reviewer identifier (`automated_quality_grade` or `local_operator (cli batch)`).
3. **No Em Dashes**: Enforce strict zero em-dash compliance (`\u2014`) across all templates, code, logs, and CLI output.
4. **Ponytail Principle**: Simple, procedural conditional checks over complex rule engines or dynamic meta-programming.
