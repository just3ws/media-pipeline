---
id: MP-002
title: Document Rails runtime map alongside scanner-limited Groma
status: Done
assignee: []
created_date: '2026-11-14T22:48:00Z'
updated_date: '2026-11-16T02:29:00Z'
labels:
  - architecture
  - groma
dependencies: []
references:
  - config/routes.rb
  - config/queue.yml
  - config/recurring.yml
  - app/jobs/scan_intake_queues_job.rb
  - app/jobs/hydrate_media_asset_job.rb
  - app/jobs/enrich_media_asset_job.rb
  - app/jobs/publish_dispatch_job.rb
  - app/jobs/publish_media_asset_job.rb
  - docs/architecture.md
  - docs/workflow-map.md
  - groma/project.md
  - docs/architecture/system-map.md
modified_files:
  - docs/architecture/system-map.md
  - groma/project.md
  - docs/architecture.md
  - graphify-out/.graphify_labels.json
  - graphify-out/.graphify_labels.json.sig
  - graphify-out/GRAPH_REPORT.md
  - graphify-out/graph.html
  - graphify-out/graph.json
  - graphify-out/manifest.json
priority: medium
ordinal: 2000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Create a source-grounded architecture map for the Rails runtime and explicitly document where Graphify and Groma provide different coverage. Groma currently has no official Ruby scanner, so do not invent Ruby component ownership in its map.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 A maintained C4/runtime map documents system, application/data boundaries, key runtime routes, queue/schedule wiring, and external integrations with source references.
- [x] #2 Graphify and Groma coverage and limitations are stated accurately; no unsupported scanner or inferred collaboration is introduced.
- [x] #3 Groma scan and lint complete cleanly for its supported JavaScript scope, and the architecture docs agree with current routes, queue config, recurring schedules, and service/job code.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [x] #2 All related changes committed — git status clean for files touched by this task
- [x] #3 Documentation-only changes are checked with Groma and project static/documentation lint; no runtime behavior changed.
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
Compare existing architecture and workflow docs with config/routes.rb, config/queue.yml, config/recurring.yml, Rails job handoffs, integrations, and current runtime boundaries. Add a compact source-linked C4/runtime map in docs/architecture/system-map.md, link it from docs/architecture.md, and update groma/project.md via the Groma CLI to explain that its current official scanner covers browser JavaScript only. Refresh Graphify's supported Ruby AST index only if changed source is detected; treat dynamic Rails wiring as documented runtime evidence, not AST inference.
<!-- SECTION:PLAN:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Added docs/architecture/system-map.md as the source-grounded C4/runtime map and linked it from docs/architecture.md. Updated Groma project guidance to accurately scope its JavaScript-only map; official Groma scanner support currently excludes Ruby. Compared the map against Rails routes, Solid Queue lanes and schedules, job handoffs, media/transcription/model/embedding integrations, PostgreSQL/pgvector, publication, manual Patreon drafts, and telemetry. Graphify output regenerated to include the new architecture document: 2,371 nodes, 3,077 edges, 66 thin communities; graph diagnosis found no dangling endpoints or collapsed edges. Graphify still finds no directed path from ScanIntakeQueuesJob to YouTube Data API, confirming that config-driven job execution needs the curated runtime map. Groma scan refreshed 4 JavaScript components with one source-syntax scope notice; Groma lint found no duplicate findings. bin/mp-lint passed; all 60 local source links resolve. Pre-push passed 511 RSpec examples and 36 RBS examples; no runtime behavior changed.
<!-- SECTION:FINAL_SUMMARY:END -->
