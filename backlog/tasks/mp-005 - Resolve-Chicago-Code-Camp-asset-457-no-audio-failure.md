---
id: MP-005
title: 'Resolve Chicago Code Camp asset #457 no-audio failure'
status: In Progress
assignee: []
created_date: '2026-11-20T11:53:00Z'
updated_date: '2026-11-21T21:38:00Z'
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
- [x] #1 Inspect the source and confirm whether an audio stream is absent or extraction is failing despite an audio stream.
- [x] #2 Document whether the resolution is source repair, extraction repair, or an explicit per-asset no-audio/transcription bypass after editorial review is cleared.
- [ ] #3 Verify asset #457 reaches the intended safe state without changing other assets blocked by missing audio or transcription.
- [ ] #4 Update the blockage report or operator guidance with the confirmed cause and remediation.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-21 ffprobe inspection: chicago-code-camp-2012-walkthrough.mp4 (49.0s, 34,441,112 bytes, 1920x1080 30fps H.264) contains strictly 1 stream (index=0 video) and ZERO audio stream. Confirmed silent screen walkthrough (not an extraction fault). Recommended resolution: operator clears editorial review in Cockpit (https://media-pipeline.localhost/media_assets/457) and applies the per-asset paired missing_audio_stream + missing_transcription override if intended to publish silent.
<!-- SECTION:NOTES:END -->
