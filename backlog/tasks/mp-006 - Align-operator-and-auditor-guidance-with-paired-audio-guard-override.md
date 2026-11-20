---
id: MP-006
title: Align operator and auditor guidance with paired audio guard override
status: To Do
assignee: []
created_date: '2026-11-20T11:53:00Z'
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
- [ ] #1 Update auditor and operator skill guidance to describe the paired missing-audio/transcription override accurately.
- [ ] #2 State clearly that independent editorial and other non-bypassable guards remain active and block the override.
- [ ] #3 Validate the wording against the UI/service behavior and run the relevant documentation/lint check.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
