---
id: MP-015
title: Make Panoramic View self-describing and implementation-faithful
status: In Progress
assignee: []
created_date: '2026-12-17T00:14:41Z'
updated_date: '2026-12-17T00:27:44Z'
labels: []
dependencies: []
documentation:
  - docs/audit/08-panoramic-view-cartography.md
  - docs/panoramic-view.md
  - docs/proofs/panoramic_view.smt2
modified_files:
  - app/services/panoramic_trail_service.rb
  - app/services/panoramic_run_query_service.rb
  - app/services/panoramic_flow_pillar.rb
  - app/models/pipeline_error_occurrence.rb
  - db/migrate
  - lib/panoramic_view
  - docs/audit/08-panoramic-view-cartography.md
  - docs/proofs
priority: high
type: feature
ordinal: 23000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Operators need Panoramic View to explain how media-pipeline actually behaves, including async handoffs, subprocesses, failures, and unsupported paths. The current integration has broad instrumentation, but its coverage census counts declarations rather than proving execution, standalone subprocess runs are hard to inspect, error occurrences are not durable append-only evidence, and several formal proofs prove their assumptions rather than code-backed invariants.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Panoramic run and observation queries expose asset-backed and standalone runs through one consistent detail path.
- [ ] #2 Error occurrences preserve append-only history and enforce valid relationships to referenced runs and errors.
- [ ] #3 Boundary metadata is safe to persist and incomplete or failed evidence collection is visible to operators.
- [ ] #4 Coverage reporting distinguishes declared surface mappings from observed instrumentation evidence.
- [ ] #5 Formal proof obligations derive from executable contracts or generated models and avoid assumptions that directly encode the claimed result.
- [ ] #6 Panoramic documentation and operator views describe implemented behavior and known evidence limits.
- [ ] #7 Focused specs cover the repaired boundaries and proof generation.
- [ ] #8 Panoramic View presents the cross-cutting process beginning across HTTP, jobs, GraphQL, MCP, CLI, scheduled, and subprocess surfaces, with ingress, egress, hold, and error points for each layer.
- [ ] #9 The displayed map distinguishes declared paths from observed evidence at key codepoints and explains whether successful completion was observed, failed, held, or unavailable.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
DAG execution order, with each task consuming the shared Panoramic evidence contract from prior work:
1. MP-015.01 (In Progress): Make PanoramicRun/PanoramicObservation the common query path so asset-backed and standalone process evidence can be read together.
2. MP-015.02 depends on .01: Make error occurrence history append-only, enforce run relationships, and ensure boundary metadata is safe to persist.
3. MP-015.03 depends on .02: Show the cross-cutting process beginning and every key layer's declared/observed ingress, egress, hold, and error codepoints; distinguish absent evidence from zero activity and expose evidence collection loss.
4. MP-015.04 depends on .03: Tie proofs and documentation to executable/generated contracts; document every integration surface, path, success condition, off-ramp, and evidence limitation for the Phalanx Duel follow-on.
At each slice, add focused specs and docs. Run focused tests, proof verification, docs drift verification, and lint. Preserve unrelated worktree changes and do not claim success without observed successful evidence.
<!-- SECTION:PLAN:END -->
