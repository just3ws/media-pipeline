---
id: MP-004
title: Build the AI 8-Ball archive-to-video pipeline
status: In Progress
assignee:
  - Codex
created_date: '2026-11-18T13:21:00Z'
updated_date: '2026-11-20T11:53:00Z'
due_date: '2027-01-29'
labels: []
milestone: m-0
dependencies: []
documentation:
  - >-
    backlog/docs/specs/ai-8-ball-public-archive-to-paired-video-series/doc-001 -
    AI-8-Ball-Public-Archive-to-Paired-Video-Series.md
priority: high
type: feature
ordinal: 4000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Years of public interviews and articles contain more connected stories than can be reviewed for every release by hand. Build a repeatable toolchain that lets a human or AI agent investigate the public archive, propose an underexplored angle with evidence, and prepare a clearly AI-labeled paired article and short- or medium-length video episode package, with optional derivative Shorts. The editorial target is one paired episode about every 24 hours, independent of the existing Ramblin' & Amblin' field-notes cadence. Preserve the existing just3ws TMI/PHI and publication contracts and flow through media-pipeline's mandatory review and shared quota/dispatch gates; holds may delay release.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A scheduled or manually triggered draw uses only an explicit allowlist of published public sources and produces a reproducible candidate with citations, uncertainty, and source IDs.
- [ ] #2 A human or compatible AI can create and inspect queries, follow evidence, compare prior coverage, and revise candidates through shared versioned contracts and a mobile-readable workbench.
- [ ] #3 The episode package distinguishes source fact, paraphrase, speaker statement, and interpretation, and carries privacy, consent, rights, AI disclosure, and human review state.
- [ ] #4 A selected candidate can produce one source-linked just3ws series article and one short- or medium-length episode video with verifiable reciprocal links and a playlist entry; optional Shorts link to the episode video.
- [ ] #5 No package reaches public release if a PHI, consent, rights, TMI review, claim verification, reciprocal-link, editorial-review, or quota gate is unresolved.
- [ ] #6 A supervised end-to-end pilot exercises five approximately 24-hour paired-episode cycles, records any publication holds or shared dispatch/quota delays, and documents failure handling and the next review cadence.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
## Sequenced delivery plan
1. Verify the existing public-only research, package review, render, Drive handoff, media-pipeline intake, article pair, and release paths with focused contracts and the shipped pilot evidence. Keep ordinary recordings and review holds unchanged.
2. Implement a target-scoped, idempotent daily episode-cycle coordinator with a persisted cycle key, single active claim, bounded attempts, quiet holds, no catch-up burst, and redacted lifecycle evidence. Keep recurring scheduling disabled during implementation.
3. Complete the unattended hash-bound source/package/artifact/media gates and local render path, including narration, captions, watermark/disclosure, and independent evidence checks; unresolved or ambiguous states hold without prompting.
4. Implement a resumable paired-release transaction that stages/publishes the article and video only through existing public-site/media-pipeline routes, verifies reciprocal links/playlist/disclosures/remote state, and rolls back partial release to draft + private video.
5. Add target-only recurring schedule after transaction recovery and idempotency contracts pass. Run controlled cycle tests and a supervised five-cycle pilot, recording holds, cadence, compute, failures, quota/dispatch effects, and recovery.
6. Run focused and full requested verification, update each eligible MP-004 subtask with evidence, and leave the recurring schedule disabled if any release or rollback gate remains unproven.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-19 discovery: package/research/render/handoff services exist independently; no episode cycle coordinator/job or Ramblin recurring entry exists. Local /opt/homebrew/opt/espeak-ng/bin/espeak-ng and ffmpeg-full are installed, so prior no-TTS note is stale. Shipped episode pair evidence exists; YouTube synthetic-media status field was not returned on reread after update and must not be claimed verified. Ordinary queue remains untouched (14 blocked, one unrelated audio-extraction failure). Starting with a private, content-free daily cycle ledger; keep schedule disabled until resumable pair rollback exists.

2026-11-19 implementation: added EpisodeDailyCycleStore and focused specs. It serializes concurrent claims, enforces one current local-date cycle plus a 23-hour minimum, rejects late scheduled catch-up, persists checkpoint transitions, resumes stale cycles from the last checkpoint up to three attempts, and accepts only bounded IDs/hashes/reason codes (no source text). Focused RSpec: 8 passed; RuboCop passes. This is storage/orchestration foundation only; no episode cycle job, recurring schedule, article-release transaction, or rollback is active yet.
<!-- SECTION:NOTES:END -->

## Comments

<!-- COMMENTS:BEGIN -->
author: Operator audit
created: 2026-11-20T11:53:00Z

---

2026-11-20 audit: the paired-series goal is not complete. Parent acceptance remains 0/6; MP-004.08 (headless daily schedule) is To Do with 0/9 criteria, and its dependency chain through MP-004.01–.07 is still In Progress. The backlog plan explicitly keeps scheduling disabled until the idempotent coordinator, hash-bound gates, paired-release rollback, and supervised five-cycle pilot are proven. Two paired public episodes are recorded in the repository focus block, but that evidence does not establish a working recurring schedule or satisfy the pilot. The local worktree contains substantial uncommitted MP-004 work; review and validate by slice, then commit before checking related DoD items. Do not enable scheduling based on the existence of published pilot episodes alone.

---
<!-- COMMENTS:END -->
