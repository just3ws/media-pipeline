---
id: MP-012
title: >-
  Add ambient/no-speech bypass flag on media_assets#edit to clear 40-word title
  gate
status: To Do
assignee: []
created_date: '2026-12-13T14:07:03Z'
labels:
  - feature
  - triage
dependencies: []
priority: medium
ordinal: 20000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Allow short ambient field clips (such as Metra Green Window or silent commute clips) to explicitly bypass the 40-word transcript gate once an operator sets a title.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 media_assets#edit exposes an explicit ambient/no-speech flag that satisfies title_review when title is present
- [ ] #2 Request and model specs verify blocked ambient clips release cleanly
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
