---
id: MP-015
title: Make Panoramic View self-describing and implementation-faithful
status: In Progress
assignee: []
created_date: '2026-12-17T00:14:41Z'
updated_date: '2026-12-21T14:26:27Z'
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
## Goal
Make Panoramic View's claims traceable from business intention to deployed code and observed outcome, with metrics and uncertainty defined precisely enough that Product, Support, and Engineering can reason from the same evidence.

## DAG and execution order
1. **MP-015.05 (in progress): governed object inventory and public walkthrough.** Finish the registry and read-only interface, preserve runtime telemetry boundaries, validate exact source references, and make the public/live materials consistent with what is implemented. This establishes durable definitions and source objects.
2. **MP-015.06 (depends on .05): business outcome identity and metric contract.** Separate definition IDs from occurrence IDs; propagate parent intent across async handoffs, subprocesses, retries, and terminal events; define outcome and cost metrics with numerator, denominator, cohort, window, units, provenance, and unknown/zero behavior. This is the shared high-value unit of work for the remaining gaps.
3. **MP-015.07 (depends on .06): ownership and evidence drift.** Make Owner/Steward/Custodian assignment states explicit; bind source links to immutable revisions; distinguish reviewed, published, deployed, and observed revisions; surface missing or stale references without erasing history.
4. **Reconcile MP-015 parent and MP-015.04 proof contracts.** Keep model-level guarantees, executable tests, runtime observations, and external-effect confirmation as separate evidence classes. Rerun focused contract and docs verification after .06 and .07.
5. **Release closure.** Refresh generated artifacts, verify each acceptance criterion against command or runtime evidence, update the Panoramic demo guide with the final evidence contract, and commit the scoped work with the configured signature.

## Boundaries and decision rules
- Keep raw runs, observations, traces, error occurrences, and high-frequency measurements in Panoramic runtime stores; inventory stable definitions and bounded summaries only.
- Never treat enqueue, an intermediate child completion, or a passing solver result as proof of the external business outcome.
- Preserve unavailable data and unassigned roles as explicit states; do not infer owner, deployment revision, or success.
- Use stable business IDs in protected evidence, not metric labels; metric dimensions must stay bounded.
- Keep each child task's plan aligned to its acceptance criteria before implementation and record actual verification evidence before closing it.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-21: Follow-up gaps from the site redesign are now sequenced as MP-015.06 (business outcome identity and metric definitions) and MP-015.07 (ownership and source evidence drift), both dependent on the in-progress MP-015.05 governance catalog. Existing MP-015.01 through .04 already provide common run lookup, durable errors, cross-cutting boundary map, and executable proof contracts.
<!-- SECTION:NOTES:END -->
