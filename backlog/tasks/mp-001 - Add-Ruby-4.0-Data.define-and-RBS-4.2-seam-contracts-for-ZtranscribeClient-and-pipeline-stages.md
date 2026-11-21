---
id: MP-001
title: >-
  Add Ruby 4.0 Data.define and RBS 4.2 seam contracts for ZtranscribeClient and
  pipeline stages
status: In Progress
assignee: []
created_date: '2026-11-14T22:48:00Z'
updated_date: '2026-11-21T00:49:00Z'
labels:
  - typesafety
  - rbs
  - ztranscribe
dependencies: []
priority: high
ordinal: 1000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Create sig/ RBS 4.2 signatures, immutable Data.define value objects, and a bin/typecheck gate covering ZtranscribeClient, pipeline stage inputs/outputs, and media manifest schemas.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 rbs -I sig validate passes with zero errors
- [ ] #2 bin/typecheck runs contract specs under rbs/test/setup instrumentation
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-20 backlog audit: moved To Do -> In Progress. sig/publication_contracts.rbs and bin/mp-typecheck already exist and pass on pre-push (bundle exec rbs -I sig validate zero errors; 36 contract specs under rbs/test/setup). Remaining scope: RBS 4.2 signatures and Data.define contracts for ZtranscribeClient, pipeline stage inputs/outputs, and media manifest schemas.
<!-- SECTION:NOTES:END -->
