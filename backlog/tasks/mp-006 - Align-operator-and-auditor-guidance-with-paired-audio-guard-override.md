---
id: MP-006
title: Align operator and auditor guidance with paired audio guard override
status: Done
assignee: []
created_date: '2026-11-20T11:53:00Z'
updated_date: '2026-11-21T00:59:00Z'
labels: []
dependencies: []
references:
  - .agents/skills/media-pipeline-auditor/SKILL.md
  - .agents/skills/media-pipeline-operator/SKILL.md
priority: low
type: docs
ordinal: 14000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The auditor and operator skills still say the only supported override is missing transcription when it is the sole blocker. The current per-asset UI supports a paired missing-audio-stream and missing-transcription bypass when those are the applicable guards; independent editorial, rights, title, identity, cancellation, and reconciliation holds still prevent bypass. Update both guides to match the live contract and state its exclusions.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Update auditor and operator skill guidance to describe the paired missing-audio/transcription override accurately.
- [x] #2 State clearly that independent editorial and other non-bypassable guards remain active and block the override.
- [x] #3 Validate the wording against the UI/service behavior and run the relevant documentation/lint check.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [x] #2 Test suite passes with output captured in task notes or commit message
- [x] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-20: updated .agents/skills/media-pipeline-auditor/SKILL.md and .agents/skills/media-pipeline-operator/SKILL.md to document the per-asset missing_transcription override and paired missing_audio_stream + missing_transcription override verified against app/services/media_publication_guard_service.rb, plus explicit non-bypassable exclusions (editorial/rights, title, identity, cancellation, upload-session reconciliation). bin/mp-lint passed all 11 gates (0 Brakeman warnings, zero em dashes).
<!-- SECTION:NOTES:END -->
