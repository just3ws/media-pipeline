---
id: MP-010
title: >-
  Add bulk review, inline quick-approve, and ghost-prune panel on media_assets
  UI
status: To Do
assignee: []
created_date: '2026-12-13T14:07:03Z'
labels:
  - ui
  - media-pipeline
dependencies: []
priority: high
ordinal: 18000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reduce operator friction on media_assets#index and cockpit by adding inline quick-approve/privacy controls for blocked assets and surfacing a YouTube ghost-prune batch button backed by YoutubeGhostPruneService.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Blocked filter view on media_assets#index supports inline title approval and privacy selection
- [ ] #2 Cockpit or YouTube tab lists unlinked 0s uploaded ghosts with a dry-run/prune action
- [ ] #3 Request specs and ERB Lint pass with 0 offenses
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
