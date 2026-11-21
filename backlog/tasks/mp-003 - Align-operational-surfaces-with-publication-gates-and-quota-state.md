---
id: MP-003
title: Align operational surfaces with publication gates and quota state
status: Done
assignee: []
created_date: '2026-11-18T01:34:00Z'
updated_date: '2026-11-21T00:49:00Z'
labels: []
dependencies: []
ordinal: 3000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
An operator audit found inconsistent guidance and missing status fields across pipeline surfaces. Operators need the same gate and wait information in each interface so recovery decisions preserve required review.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 GraphQL exposes the quota-wait count already available in pipeline status.
- [x] #2 Operational documentation and skill guidance accurately describe current review gates, database backend, quota reserve, and bounded audits.
- [x] #3 Focused contract checks pass and live queue resume and service health are recorded without bypassing holds.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [x] #2 Test suite passes with output captured in task notes or commit message
- [x] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
L1 bounded surface alignment. Graph navigation identified PipelineStatusService as the shared REST/SSE/GraphQL payload. Add the missing nullable GraphQL quota_wait field following enriched/publishing conventions and verify zero/nonzero counts through request specs. Correct operations --force wording and refresh operator/auditor skill guidance to PostgreSQL, separate endpoint/video-insert ledgers, bounded validation and privacy-safe inspection. Resume via mp resume (already complete), inspect live HTTP surfaces, and preserve every review/identity gate. No personal editorial material enters this repository.

Also align status JSON/OpenAPI recent-event enums and the served public OpenAPI copy; contract-check all lifecycle states and canonical/served agreement. Development reload live GraphQL quotaWait succeeds. Normal resume completed; abandoned execution recovery uses existing service and retains all holds.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Discovery: enrich lane intentionally uses media_processing; extra media_enrich worker subscription is compatibility. Current publish reserve is 501 endpoint units with video insert tracked separately. Doctor reports zero errors, one retained content-identity hold.

Completed checks: full bundle exec rspec 519 passing; bin/mp-typecheck 36 passing; bin/mp-lint all gates passing including Brakeman zero warnings. Live GraphQL quotaWait succeeds and core HTTP surfaces return 200. Enrich queue naming is intentional. CLI count scope remains narrower and is documented explicitly.

All implementation, validation and live checks are complete. Local commit attempt passed the pre-commit static gate but signing failed: 1Password could not connect to its socket. No unsigned bypass attempted; scoped changes remain staged. DoD commit item remains unchecked until signing is available.

2026-11-20 backlog audit: verified committed in 130ccd4 and pushed on codex/ui-activity-first (8456ef1). GraphQL quota_wait is live in app/graphql/types/queue_metrics_type.rb, full RSpec passes (771 examples, 0 failures), bin/mp-lint passes with 0 Brakeman warnings, and git status is clean for touched files.
<!-- SECTION:NOTES:END -->

## Comments

<!-- COMMENTS:BEGIN -->
author: Operator audit
created: 2026-11-20T11:53:00Z

---

2026-11-20 operational audit: service doctor reports 0 errors and 1 operator-review warning; workers and core services are healthy. Current queue counts are 0 staged/pending/processing/enriched/publishing, 13 blocked (10 editorial review, 3 title review), 1 failed (#457), and 384 processed. The blockage report has 14 active reasons, including #457's missing audio stream, missing transcription, and independent editorial review. No bypass or retry was performed. REST, GraphQL, and the initial SSE snapshot agree on their shared queue states; REST/SSE also expose duplicate (13) and canceled (11) counts not represented in GraphQL, a scope difference to keep explicit. The 3 failures in the 3-day report window versus 1 currently failed asset appears to compare period events with current state and needs a semantics check before calling it a defect. The duplicate/blockage tooling is in pushed commit df5fc74. MP-003's DoD still lists commit/clean touched work as incomplete; this audit did not change that.

---
<!-- COMMENTS:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Expose quota waits consistently to GraphQL clients, correct stale lifecycle enums and served OpenAPI documentation, and refresh operational recovery/audit guidance. Tests cover quota waits, state enums, and served/canonical agreement. Full tests, RBS contracts, lint/security, and live HTTP/GraphQL checks pass. Mandatory publication and identity review gates remain intact; narrower CLI count scope is documented.
<!-- SECTION:FINAL_SUMMARY:END -->
