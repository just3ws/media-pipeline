---
id: MP-011
title: Track or delete aborted resumable upload drafts in YoutubeClient#upload_video
status: To Do
assignee: []
created_date: '2026-12-13T14:07:03Z'
labels:
  - youtube
  - reliability
dependencies: []
priority: high
ordinal: 19000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Prevent future Pending / Processing will begin shortly ghost drafts on YouTube when PublishMediaAssetJob retries an interrupted resumable upload.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Failed or expired resumable upload sessions either resume or delete the aborted draft video_id before re-initiating
- [ ] #2 Unit tests cover retry cleanup without leaking quota
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
