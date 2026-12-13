---
id: MP-014
title: >-
  Auto-recover orphaned publishing assets on startup and gate Gemfile.lock
  checksums in pre-push
status: To Do
assignee: []
created_date: '2026-12-13T14:43:45Z'
labels:
  - reliability
  - ci
  - media-pipeline
dependencies: []
priority: high
ordinal: 22000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Make restart recovery and CI lockfile hygiene automatic: (1) reset orphaned status=publishing assets with no active Solid Queue job back to enriched; (2) verify Gemfile.lock has no empty CHECKSUMS entries in .githooks/pre-push; (3) schedule YoutubeGhostPruneJob nightly after YoutubeEmbeddableBackfillJob.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 PublishDispatchJob or startup hook resets orphaned publishing assets with no active PublishMediaAssetJob
- [ ] #2 .githooks/pre-push fails fast if Gemfile.lock contains empty CHECKSUMS entries
- [ ] #3 YoutubeGhostPruneJob scheduled nightly after YoutubeEmbeddableBackfillJob
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
