---
id: MP-005
title: 'Resolve Chicago Code Camp asset #457 no-audio failure'
status: To Do
assignee: []
created_date: '2026-11-20T11:53:00Z'
labels:
  - audit
  - blockage
  - media-asset
dependencies: []
references:
  - https://media-pipeline.localhost/media_assets/457
priority: medium
type: bug
ordinal: 13000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Asset #457 (Chicago Code Camp walkthrough) is failed because FFmpeg audio extraction cannot find an audio stream. Its blockage record also includes missing transcription and an independent editorial review hold. The technical failure is therefore not currently the only publication gate. Determine whether the source file is expected to have audio; then either repair the source/extraction path or, after editorial review is cleared, use the supported paired no-audio/transcription bypass only if appropriate. Keep unrelated assets with the same guards blocked.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Inspect the source and confirm whether an audio stream is absent or extraction is failing despite an audio stream.
- [ ] #2 Document whether the resolution is source repair, extraction repair, or an explicit per-asset no-audio/transcription bypass after editorial review is cleared.
- [ ] #3 Verify asset #457 reaches the intended safe state without changing other assets blocked by missing audio or transcription.
- [ ] #4 Update the blockage report or operator guidance with the confirmed cause and remediation.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
