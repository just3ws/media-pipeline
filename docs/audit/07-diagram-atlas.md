# 07. System Diagram Atlas

All architecture, data, state, sequence, runtime, trust-boundary, and CLI decision diagrams are authored as versioned source files in `docs/diagrams/src/` and compiled to standalone SVGs in `docs/diagrams/rendered/`.

## Diagram Inventory

| # | Diagram | Tool | Source File | Rendered SVG |
| :--- | :--- | :--- | :--- | :--- |
| 1 | C4 Context & Container | `d2` | `docs/diagrams/src/c4-context-container.d2` | `docs/diagrams/rendered/c4-context-container.svg` |
| 2 | C4 Component | `d2` | `docs/diagrams/src/c4-component.d2` | `docs/diagrams/rendered/c4-component.svg` |
| 3 | Network & Ingress Topology | `d2` | `docs/diagrams/src/network-ingress-topology.d2` | `docs/diagrams/rendered/network-ingress-topology.svg` |
| 4 | Automated Rails ERD | `rails-erd` + `mmdc` | `docs/diagrams/src/rails-erd.mmd` | `docs/diagrams/rendered/rails-erd.svg` |
| 5 | Annotated PostgreSQL ERD | `mmdc` | `docs/diagrams/src/postgres-erd.mmd` | `docs/diagrams/rendered/postgres-erd.svg` |
| 6 | MediaAsset State Machine | `mmdc` | `docs/diagrams/src/state-media-asset.mmd` | `docs/diagrams/rendered/state-media-asset.svg` |
| 7 | PanoramicRun & SLO State Machine | `mmdc` | `docs/diagrams/src/state-panoramic-run.mmd` | `docs/diagrams/rendered/state-panoramic-run.svg` |
| 8 | Transcription & Episode Cycle States | `mmdc` | `docs/diagrams/src/state-transcription-and-episode-cycle.mmd` | `docs/diagrams/rendered/state-transcription-and-episode-cycle.svg` |
| 9 | HTTP, Pipeline & SSE Sequence | `mmdc` | `docs/diagrams/src/sequence-http-and-pipeline.mmd` | `docs/diagrams/rendered/sequence-http-and-pipeline.svg` |
| 10 | Publish Lane & Editorial Gate Flow | `mmdc` | `docs/diagrams/src/activity-publish-and-cli-flow.mmd` | `docs/diagrams/rendered/activity-publish-and-cli-flow.svg` |
| 11 | Class & Module Dependencies | `dot` | `docs/diagrams/src/class-module-dependency.dot` | `docs/diagrams/rendered/class-module-dependency.svg` |
| 12 | Boot & Runtime Lifecycle | `mmdc` | `docs/diagrams/src/boot-runtime-lifecycle.mmd` | `docs/diagrams/rendered/boot-runtime-lifecycle.svg` |
| 13 | Data Flow & Trust Boundaries | `d2` | `docs/diagrams/src/data-flow-trust-boundaries.d2` | `docs/diagrams/rendered/data-flow-trust-boundaries.svg` |
| 14 | CLI Decision & Mutex Matrix | `d2` | `docs/diagrams/src/cli-decision-mutex-matrix.d2` | `docs/diagrams/rendered/cli-decision-mutex-matrix.svg` |
| 15 | Panoramic View 4D Wave & OTel Spans | `d2` | `docs/diagrams/src/panoramic-4d-wave.d2` | `docs/diagrams/rendered/panoramic-4d-wave.svg` |
| 16 | Security Trust Boundaries & OTel Egress | `d2` | `docs/diagrams/src/security-boundaries.d2` | `docs/diagrams/rendered/security-boundaries.svg` |
| 17 | MediaAsset Callback Cascade | `mmdc` | `docs/diagrams/src/cascades/media-asset-callbacks.mmd` | `docs/diagrams/rendered/cascade-media-asset.svg` |
| 18 | PanoramicRun & Datalake Callback Cascade | `mmdc` | `docs/diagrams/src/cascades/panoramic-and-datalake-callbacks.mmd` | `docs/diagrams/rendered/cascade-panoramic-datalake.svg` |
| 19 | Journey 1: Media Intake to YouTube (4D Wave) | `d2` | `docs/diagrams/src/journeys/media_intake_to_youtube_4d_wave.d2` | `docs/diagrams/rendered/journey-media-intake-to-youtube-4d-wave.svg` |
| 20 | Journey 2: Editorial Review & Release (4D Wave) | `d2` | `docs/diagrams/src/journeys/editorial_review_and_release_4d_wave.d2` | `docs/diagrams/rendered/journey-editorial-review-and-release-4d-wave.svg` |
| 21 | Journey 3: Ztranscribe & Episode Cycle (4D Wave) | `d2` | `docs/diagrams/src/journeys/ztranscribe_and_episode_cycle_4d_wave.d2` | `docs/diagrams/rendered/journey-ztranscribe-and-episode-cycle-4d-wave.svg` |

## Embedded Diagrams

### 1. C4 Context & Container

![C4 Context and Container](../diagrams/rendered/c4-context-container.svg)

### 2. C4 Component

![C4 Component](../diagrams/rendered/c4-component.svg)

### 3. Network & Ingress Topology

![Network and Ingress Topology](../diagrams/rendered/network-ingress-topology.svg)

### 4. Automated Rails ERD (`rails-erd`)

![Automated Rails ERD](../diagrams/rendered/rails-erd.svg)

### 5. Annotated PostgreSQL ERD

![Annotated PostgreSQL ERD](../diagrams/rendered/postgres-erd.svg)

### 6. `MediaAsset` State Machine

![MediaAsset State Machine](../diagrams/rendered/state-media-asset.svg)

### 7. `PanoramicRun` and SLO State Machine

![PanoramicRun and SLO State Machine](../diagrams/rendered/state-panoramic-run.svg)

### 8. `TranscriptionJob` and Episode Cycle States

![TranscriptionJob and Episode Cycle States](../diagrams/rendered/state-transcription-and-episode-cycle.svg)

### 9. HTTP, Pipeline, and SSE Sequence

![HTTP Pipeline and SSE Sequence](../diagrams/rendered/sequence-http-and-pipeline.svg)

### 10. Publish Lane and Editorial Gate Flowchart

![Publish Lane and Editorial Gate Flowchart](../diagrams/rendered/activity-publish-and-cli-flow.svg)

### 11. Class and Module Dependency Graph

![Class and Module Dependency Graph](../diagrams/rendered/class-module-dependency.svg)

### 12. Boot and Runtime Lifecycle

![Boot and Runtime Lifecycle](../diagrams/rendered/boot-runtime-lifecycle.svg)

### 13. Data Flow and Trust Boundaries

![Data Flow and Trust Boundaries](../diagrams/rendered/data-flow-trust-boundaries.svg)

### 14. CLI Decision and Mutex Matrix

![CLI Decision and Mutex Matrix](../diagrams/rendered/cli-decision-mutex-matrix.svg)

### 15. Panoramic View 4D Wave and OpenTelemetry Spans

![Panoramic View 4D Wave](../diagrams/rendered/panoramic-4d-wave.svg)

### 16. Security Trust Boundaries and OTel Egress

![Security Trust Boundaries](../diagrams/rendered/security-boundaries.svg)

### 17. `MediaAsset` Callback Cascade

![MediaAsset Callback Cascade](../diagrams/rendered/cascade-media-asset.svg)

### 18. `PanoramicRun` and Datalake Callback Cascade

![PanoramicRun and Datalake Callback Cascade](../diagrams/rendered/cascade-panoramic-datalake.svg)

### 19. Journey 1: Media Intake to YouTube (4D Wave)

![Journey 1 Media Intake to YouTube](../diagrams/rendered/journey-media-intake-to-youtube-4d-wave.svg)

### 20. Journey 2: Editorial Review and Release (4D Wave)

![Journey 2 Editorial Review and Release](../diagrams/rendered/journey-editorial-review-and-release-4d-wave.svg)

### 21. Journey 3: Ztranscribe and Episode Daily Cycle (4D Wave)

![Journey 3 Ztranscribe and Episode Cycle](../diagrams/rendered/journey-ztranscribe-and-episode-cycle-4d-wave.svg)
