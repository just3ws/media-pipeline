---
id: MP-016
title: Create grounded visual review and Angine de Poitrine releases
status: In Progress
assignee:
  - just3ws
created_date: '2026-12-17T02:42:19Z'
updated_date: '2026-12-17T02:42:31Z'
labels: []
dependencies: []
documentation:
  - docs/specs/angine-de-poitrine-multicam-supercut-plan.md
  - docs/clip-montages.md
priority: high
type: feature
ordinal: 28000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Sparse or silent footage can remain trapped because there is no visual evidence path into metadata review, while the November 30 Angine recordings now include new material and known sync uncertainty. The requested outcome is a working, reviewable path from visual inspection through accurate metadata to approved publication, plus refreshed everyday clips and a corrected Angine playlist/V3 plan.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Sparse-transcript videos receive privacy-bounded visual frame analysis and useful title and description candidates.
- [ ] #2 Visual analysis never clears title or editorial review gates on its own.
- [ ] #3 Stuck media jobs recover through verified interruption-recovery paths without accidental publication.
- [ ] #4 Eligible held assets receive creator-authorized Mike says so review and publish directly to YouTube after quota and safety checks.
- [ ] #5 The Angine playlist includes verified eligible owner recordings and excludes unrelated or third-party uploads.
- [ ] #6 The Angine V3 plan covers missing originals, new recordings, source ownership, synchronization review, and drift validation.
- [ ] #7 At least one Angine episode and one additional episode or short are generated through the media pipeline with factual metadata and review evidence.
- [ ] #8 Everyday clip discovery uses a reproducible 8-ball selection and favors beauty in ordinary moments without forced character or slogan framing.
- [ ] #9 Focused tests and project verification pass and the implementation and operations are documented.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
# Execution DAG

## Sequence
1. **MP-016.1 Visual evidence and clip discovery**: complete Codex frame analysis for sparse transcripts, deterministic everyday 8-ball clip lenses, tests, and diagrams. Output: a reusable visual evidence sidecar and grounded clip proposals.
2. **MP-016.2 Stuck asset recovery and authorized review** (depends on MP-016.1): recover pruned jobs, inspect fresh metadata and frames, apply scoped Mike says so approvals only to eligible requested assets, then publish when quota allows. Output: verified repaired and published queue items with recorded decisions.
3. **MP-016.3 Angine playlist audit and V3 alignment plan**: verify owned uploads and playlist membership, audit source availability and sync evidence, update the playlist with eligible items, and write an executable V3 plan. Output: reconciled playlist and alignment manifest/plan.
4. **MP-016.4 Angine and system episodes** (depends on MP-016.3): create at least one Angine episode and one additional episode or short through the existing pipeline, review artifacts and metadata, and publish via the authorized Mike says so path when quota permits.

## Cross-cutting checkpoints
- Keep all visual frames temporary; persist only validated, source-hash-bound observations and metadata candidates.
- Visual evidence may improve metadata but never clears review gates automatically.
- Validate playlist candidates against owner identity, event relevance, current public visibility, and existing membership before mutation.
- Re-review alignment against current playable sources; record confidence and drift, and exclude unavailable or unpermitted angles from public edits.
- Check YouTube quota before any write and verify remote state after writes.
- Run focused RSpec, lint, diagram freshness, and relevant pipeline health checks; document any work blocked by quota or source permissions.

## Current status
Visual-analysis implementation and focused tests are already in progress in the working tree; finish and verify that slice first, then follow the DAG above.
<!-- SECTION:PLAN:END -->
