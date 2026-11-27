---
id: MP-008
title: >-
  Audit full @just3ws-mike YouTube playlist taxonomy and plan channel-wide
  cleanup
status: To Do
assignee: []
created_date: '2026-11-26T15:34:43Z'
labels:
  - playlists
  - operations
dependencies: []
priority: high
ordinal: 16000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
After the 02:00 CT YouTube API quota reset, capture a low-cost read-only snapshot of all playlists, playlist memberships, and video privacy flags on @just3ws-mike. Classify every playlist into three tiers: (1) Public Front-Door Series, (2) Historical Archive (UGtastic, SCNA, RailsConf, GOTO, SCMC), and (3) Private/Unlisted Reference and Watchlists (including PLIblaQfg874U, PLYCKmHMYvC7s, and PLgmTADx... watchlists). Reconcile against config/media_targets/ (including syncing the-sound-above default_privacy: public) and config/youtube_playlist_descriptions.yml, then produce a unified quota-safe cleanup and privacy reconciliation plan using mp playlists (commit e859d34) and mp metadata pull.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Read-only full-channel playlist and membership snapshot captured after 02:00 CT (<50 API units) via `YoutubeDatalakeSyncJob` (`02:15 CT`) or `bin/mp datalake sync`
- [ ] #2 Every playlist classified into Public Front-Door Series, Historical Archive, or Private/Unlisted Reference and Watchlists via `bin/mp datalake taxonomy`
- [x] #3 Local target sync applied for `the-sound-above` `default_privacy: public` (`bin/mp sync` verified); verify description drift against `youtube_playlist_descriptions.yml` after first remote sync
- [ ] #4 Unified cleanup and privacy reconciliation plan ready for operator approval before any `--apply` writes (see `docs/specs/overnight-publishing-and-cleanup-plan.md`)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
