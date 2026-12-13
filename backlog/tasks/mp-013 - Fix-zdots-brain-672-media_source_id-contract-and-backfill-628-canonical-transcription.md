---
id: MP-013
title: >-
  Fix zdots-brain:672 media_source_id contract and backfill #628 canonical
  transcription
status: To Do
assignee: []
created_date: '2026-12-13T14:07:03Z'
labels:
  - ztranscribe
  - zdots
  - cross-repo
dependencies: []
priority: high
ordinal: 21000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Resolve Zdots::Contracts::IngestMediaPayload#job_payload media_source_id positive Integer error in zdots-brain:672 and re-enqueue Asset #628 (eGXG7Qu4G1E) into ztranscribe and just3ws.github.io.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 zdots-brain ingest-media succeeds for Asset #628 (eGXG7Qu4G1E)
- [ ] #2 CanonicalTranscriptionEnqueueService.enqueue(MediaAsset.find(628)) returns :submitted or :already_registered
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
