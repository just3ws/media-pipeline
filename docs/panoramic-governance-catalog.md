# Panoramic View Governance Catalog and Collibra Pattern Gap Analysis

**Reviewed:** 2026-12-21
**Local source revision:** `cf14f6b89c6d99ed5f511e0bb830f2ee26872efc`
**GitHub `main` revision observed:** `8a36aebdbde31cdf9efe98903e0ae85c4fe8bffc` (initial review; pinned inventory anchors target the reviewed local SHA above)
**Recommendation:** Hybrid architecture. Keep Panoramic View as the operational evidence and execution registry. Add a small governed catalog for durable definitions, ownership, policy, and source provenance. Adopt Collibra only if its enterprise stewardship and access-control needs justify the platform and integration cost.

## Decision

Panoramic View can support a Collibra-patterned inventory, but its run and observation store is not a governance catalog. The catalog belongs beside the operational system. It should describe systems, versioned workflow contracts, decision gates, evidence stores, interfaces, metric definitions, ownership, and policy. It should point to runtime evidence, not copy it.

This first implementation is a version-controlled YAML registry with stable IDs, lifecycle labels, Community and Domain groupings, responsibility slots, separate curated and harvested attributes, typed relations, and source line references. The read-only export is available through `bin/mp panoramic catalog` and `GET /panoramic/catalog.json`. The registry is not part of a job, web request mutation, or publication gate.

The responsibility map intentionally says `Unassigned` for Steward and Custodian. The codebase establishes a platform owner, but does not establish who separately curates the catalog or operates its technical custody. That gap should stay visible until those roles are actually assigned.

## Source inventory

Each link names the source file and line range at the reviewed commit. At initial review, GitHub `main` was 18 commits behind the checkout. The reviewed source snapshot `cf14f6b89c6d99ed5f511e0bb830f2ee26872efc` was subsequently pushed, and every inventory anchor now pins to that immutable revision. This proves which source was reviewed and published; the deployment revision remains `unknown` until the running process reports an exact `APP_REVISION`.

| Registry ID | Type and meaning | Source file and lines |
| --- | --- | --- |
| `system/media-pipeline` | Technology asset coordinating media operations | [app/services/panoramic_flow_pillar.rb, lines 3-53](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/services/panoramic_flow_pillar.rb#L3-L53) |
| `system/ztranscribe-engine` | Transcription subsystem invoked by media workflows | [app/jobs/transcribe_media_job.rb, lines 8-26](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/jobs/transcribe_media_job.rb#L8-L26) |
| `workflow/media-publication.v3` | Versioned media publication process | [config/panoramic_flows/media-publication.v3.yml, lines 1-6](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/config/panoramic_flows/media-publication.v3.yml#L1-L6) |
| `workflow/ztranscribe.v1` | Versioned transcription subprocess | [config/panoramic_flows/ztranscribe.v1.yml, lines 1-8](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/config/panoramic_flows/ztranscribe.v1.yml#L1-L8) |
| `gate/profanity-confidence` | Confidence-based profanity routing gate | [config/panoramic_flows/media-publication.v3.yml, lines 93-118](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/config/panoramic_flows/media-publication.v3.yml#L93-L118) |
| `gate/editorial-review` | Editorial approval and hold gate | [config/panoramic_flows/media-publication.v3.yml, lines 120-146](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/config/panoramic_flows/media-publication.v3.yml#L120-L146) |
| `gate/profanity-bleep` | Reviewed redaction render gate | [config/panoramic_flows/media-publication.v3.yml, lines 198-215](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/config/panoramic_flows/media-publication.v3.yml#L198-L215) |
| `data/panoramic-run` | Durable run identity, contract version, status, and duration | [app/models/panoramic_run.rb, lines 3-42](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/models/panoramic_run.rb#L3-L42) |
| `data/panoramic-observation` | Checkpoint measurements, decisions, gate IDs, and code locations | [app/models/panoramic_observation.rb, lines 3-49](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/models/panoramic_observation.rb#L3-L49) |
| `data/panoramic-boundary-event` | Append-only ingress, egress, and error boundary evidence | [app/models/panoramic_boundary_event.rb, lines 3-23](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/models/panoramic_boundary_event.rb#L3-L23) |
| `issue/pipeline-error-family` | Fingerprinted, resolvable issue family | [app/models/pipeline_error.rb, lines 5-37](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/models/pipeline_error.rb#L5-L37) |
| `data/pipeline-error-occurrence` | Immutable individual failure evidence | [app/models/pipeline_error_occurrence.rb, lines 3-22](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/models/pipeline_error_occurrence.rb#L3-L22) |
| `metric/checkpoint-calibration` | Windowed latency and route distributions from observations | [app/services/panoramic_calibration_service.rb, lines 3-95](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/services/panoramic_calibration_service.rb#L3-L95) |
| `interface/panoramic-cli` | Operator export and run inspection commands | [bin/mp-panoramic, lines 1-26](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/bin/mp-panoramic#L1-L26), [script/panoramic_cli.rb, lines 1-24](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/script/panoramic_cli.rb#L1-L24) |
| `interface/panoramic-http` | Panoramic browser, graph, and JSON inventory routes | [config/routes.rb, lines 45-56](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/config/routes.rb#L45-L56), [app/controllers/panoramic_controller.rb, lines 6-82](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/controllers/panoramic_controller.rb#L6-L82) |

The inventory source of truth, including Community, Domain, responsibilities, harvested and curated attributes, relations, lifecycle, and source links, is [`config/panoramic_catalog.yml`](../config/panoramic_catalog.yml). The read contract and validation rules are [`app/services/panoramic_catalog_service.rb`](../app/services/panoramic_catalog_service.rb).

The flow definitions enumerate the actual gate nodes. The broader process census, with its entry surfaces and cross-cutting hubs, is in [app/services/panoramic_flow_pillar.rb](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/services/panoramic_flow_pillar.rb#L3-L100). Source-specific gate identity is attached to spans and observations by [app/services/panoramic_trail_service.rb](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/services/panoramic_trail_service.rb#L1002-L1047).

## Concept-to-metamodel mapping

Collibra's operating model directly supports Communities and Domains, typed assets, configurable attributes and relations, responsibilities, statuses, and workflows. Its five parent asset categories are Business Asset, Data Asset, Governance Asset, Issue, and Technology Asset. The Panoramic catalog can map to this model, with custom asset and relation types for workflow-specific objects. [Collibra operating model](https://productresources.collibra.com/docs/collibra/2026.02/Content/to_operating-model.htm)

| Panoramic object | Closest Collibra concept | Fit | Handling |
| --- | --- | --- | --- |
| Personal system grouping and operational domains | Community and typed Domain | Partial | Use one Community for the accountable system boundary, then domains for media operations, transcription, and observability governance. These are catalog groupings, not enforced tenant isolation. |
| `Media Pipeline`, `ztranscribe` | Technology Asset | Direct with custom attributes | Keep repository, framework, contract, source revision, and lifecycle as harvested facts. Keep description, criticality, and stewarded classifications curated. |
| `media-publication.v3`, `ztranscribe.v1` | Technology Asset / Process Asset | Partial | Add a `Workflow Contract` asset type and model contract version as immutable harvested identity. Do not treat a current run as a workflow definition. |
| Versioned flow nodes, checkpoints, and gates | Technology or Governance Assets | Partial | Use custom `Decision Gate` and `Checkpoint` types with stable node IDs, decision meanings, policy links, code locations, and evidence links. |
| `PanoramicRun` | Operational process execution | Non-fit for inventory | Keep each execution in PostgreSQL and linked traces. A catalog entry may describe the run schema and summarize counts, never store each run as a governance asset. |
| `PanoramicObservation` and span | Measurement event / time series point | Non-fit | Keep high-frequency checkpoint evidence in PostgreSQL and OpenTelemetry. Store SLI definitions and bounded aggregates in the catalog. |
| `PanoramicBoundaryEvent` | Lineage or integration boundary definition | Partial | Catalog the typed boundary contract and surfaces; retain each append-only ingress, egress, and error event in the runtime ledger. |
| `PipelineError` fingerprint | Issue | Partial | A stable fingerprint can be an Issue asset when it needs ownership, impact, policy mapping, and remediation workflow. Keep each `PipelineErrorOccurrence` in the operational ledger. |
| Flow Pillar's 18 flows and 5 hubs | Process / Technology Assets and relations | Partial | The catalog should represent the stable flow and hub definitions, with typed `contains`, `calls`, `evaluates`, and `emits` relations. The implementation census remains in Panoramic. |
| Gate, run, and observation attributes | Asset characteristics | Partial | Separate curated governance fields from harvested implementation facts. Do not mix human description, lifecycle, ownership, and raw telemetry in one free-form attribute bag. |
| `actor_kind`, `trigger` | Actor and provenance metadata | Partial | These identify the initiating category and trigger. They do not identify an accountable Owner, Steward, or Custodian. |
| `PanoramicCalibrationService` output | Metric / SLI definition plus value | Partial | Catalog the metric definition, threshold, window, and owner. Keep samples and percentile series in the metrics/runtime layer. |
| Phalanx Duel deterministic rules and replay chain | External technology system and business rules | Reference only | Useful as a live comparison, but it is not currently a Panoramic-instrumented system in this catalog. Its separate source of truth is [phalanxduel/phalanxduel](https://github.com/phalanxduel/phalanxduel). |

The live 2026 SLO file has a calibration-only mode and no policy entries, so checkpoint distributions are not yet tied to approved objectives. [`config/panoramic_slo_policies.yml`](../config/panoramic_slo_policies.yml) is the place to make that distinction explicit.

The read-only catalog now includes a versioned outcome contract. It distinguishes durable process, decision, codepoint, and boundary definitions from journey, run, observation, causation, trace, and span occurrences. Its publication outcome means the client returned an upload acknowledgment; later visibility, playlist membership, and drift reconciliation remain separate evidence. The metric definitions state cohort, window, unit, source, missing-evidence handling, and zero-denominator behavior. Monetary cost remains explicitly incomplete because compute cost rates and human review duration are not instrumented, and external API units are not dollar charges.

For staged media, `bin/mp panoramic staged` maps each observed file to a logical `maildir://<target>/staged/<filename>` boundary and verifies that the file exists under a configured intake root. This is a read-only pre-run path check. A staged file has no catalog asset or Panoramic journey until promotion. The command labels `intake.handoff_to_hydration` as the expected next boundary and says promotion has not been observed. It flags duplicate-style filenames as candidates but does not claim equal content until hashes are verified. On 2026-12-21 the check first saw two, then three Ramblin' & Amblin' staged files, including a same-size `(1)` filename candidate. File hashing stalled on local storage, so content identity remains unverified. No file was promoted or modified.

## Workflow and state-machine compatibility

Keep two workflow classes separate:

1. **Governance plane:** register or deprecate a flow contract, assign an owner and steward, review a change to gate semantics, approve classifications, map a control to a policy, and open or resolve an aggregate issue. Collibra workflows fit these human approvals and scheduled drift reviews. Workflows can start manually, on asset events, or on a schedule. [Collibra workflows](https://productresources.collibra.com/docs/collibra/2026.02/Content/Workflows/to_workflows.htm)
2. **Runtime plane:** scan a media queue, transcribe a file, evaluate profanity confidence, hold editorial content, allocate quota, publish, or write a trace. Keep those synchronous and asynchronous execution decisions inside media-pipeline, ztranscribe, and their operational stores.

Do not put Collibra calls in a job or request's hot path. The Import API is bulk-oriented and event-triggered workflows are not designed for mass imports. A catalog sync should batch and run asynchronously, with narrow workflow scopes and asynchronous scripts where needed. [Collibra workflow import guidance](https://productresources.collibra.com/docs/collibra/2026.02/Content/Workflows/ManageWorkflows/co_general-wf-settings.htm)

## Ingestion, identity, and drift

The Panoramic registry uses immutable IDs such as `workflow/media-publication.v3` and `gate/profanity-confidence`. For a Collibra adapter, map `source_system_id` to `externalSystemId` and the stable registry ID to `externalEntityId`. Avoid relying on `domain_id + full_name` as the durable key: names and grouping can change, while Collibra's Import API supports external identifiers and requires names to be scoped to their community or domain when used as identity. [Collibra Import API identifiers](https://developer.collibra.com/tutorials/getting-started-with-the-import-api)

The code already versions flow contracts, uses stable node/checkpoint IDs, and rejects duplicate flow IDs when loading definitions. That is a strong base for drift comparisons. A scheduled export can compare the current manifest to the prior approved one and mark removed objects as `deprecated`; reserve `missing_from_source` for an object that disappeared from the authoritative source after a successful scan. Do not delete catalog records automatically. Collibra's missing-from-source behavior can recover prior status when stable external IDs are used, while name-only identity can create duplicates after a source object returns. [Collibra Missing from source](https://productresources.collibra.com/docs/collibra/2026.02/Content/CollibraDataLineage/TechnicalLineage/co_missing-from-source.htm)

The local catalog JSON also reports whether each pinned file exists at the reviewed Git revision, whether its line range is valid there, and whether the working copy changed after review. It separately reports whether that revision has been published and whether the deployed revision is known, matching, different, or unknown. A missing source remains listed with a missing state; it is not silently removed from the inventory.

`PanoramicRun.code_revision` is optional and receives `APP_REVISION` when available ([PanoramicTrailService](https://github.com/just3ws/media-pipeline/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/app/services/panoramic_trail_service.rb#L79-L101)). Set it to the deployed Git SHA for new executions. Otherwise, a recorded path and line number cannot identify the exact historical code version after line movement.

## Gap severity and mitigation

| Dimension / feature | Panoramic implementation | Collibra-style equivalent | Severity | Mitigation |
| --- | --- | --- | --- | --- |
| Community, Domain, tenant boundary | Flow categories and technical ownership context; no governance membership or permission model | Community and typed Domain with inherited resource roles | Medium - Custom Metamodel/API | Add stable catalog grouping and explicit access boundary. Do not claim tenant isolation from a YAML Community. |
| Asset types and lifecycle | Flow contract, gate, run, observation, boundary, and issue models exist, but they do not share one catalog metamodel | Typed assets and configurable Candidate, Approved, Deprecated, and Missing from Source states | Medium - Custom Metamodel/API | Version and validate the proposed type/status vocabulary in `panoramic_catalog.yml`; promote to Collibra types only through an approved mapping. |
| Responsibilities | `actor_kind` describes who triggered work; Owner, Steward, and Custodian are not mapped across assets | Resource-role assignments can be inherited from Community and Domain | Medium - Custom Metamodel/API | Assign catalog Owner, Steward, and Custodian explicitly. Current prototype leaves Steward and Custodian unassigned. [Responsibilities](https://productresources.collibra.com/docs/collibra/2026.02/Content/Responsibilities/to_responsibilities.htm) |
| Harvested vs curated attributes | Code facts and curated context are documented in separate files, not consistently tagged | Typed attributes assigned to asset types and scopes | Low - Config | Retain separate `attributes.harvested` and `attributes.curated` structures and define an overwrite policy for future sync. |
| Typed relations and lineage | Flow graph and database associations exist; no general typed governance relationship registry | Relation and complex-relation types | Medium - Custom Metamodel/API | Map containment, workflow calls, implemented-by, evaluated-by, emits, and governed-by relations. |
| Run and observation volume | Persistent Postgres execution, checkpoint, boundary, span, and occurrence evidence | Catalog assets and relations | High - Architectural Mismatch | Never import individual run, span, or observation rows. Import definitions and bounded daily aggregates only. |
| Governance issue lifecycle | Fingerprinted errors have aggregate resolution state, while occurrences are immutable | Issue assets and issue-remediation workflows | Medium - Custom Metamodel/API | Create issues only for selected fingerprints that require owner, impact, policy, and remediation tracking. |
| Workflow engines | Runtime pipeline jobs and explicit gate decisions | Human governance workflows and asset lifecycle actions | High - Architectural Mismatch | Keep runtime work in Panoramic. Use Collibra for human review and asynchronous catalog change control. |
| Ingestion connector | No Collibra Edge capability or adapter is present | Edge capability templates and Import/Core APIs | Medium - Custom Metamodel/API | Start with a versioned export and asynchronous Import API adapter. Edge is useful only if a supported source capability fits or a custom integration is justified. [Edge capabilities](https://productresources.collibra.com/docs/collibra/2026.08/Content/Edge/EdgeCapabilities/ref_edge-capabilities.htm) |
| Stable source identity and revision | Flow and gate IDs are stable; code revision may be absent from runs | External System and Entity IDs, plus source metadata | Medium - Custom Metamodel/API | Use external IDs and populate `APP_REVISION`; pin every source link to an exact commit before external publication. |
| Drift and deprecation | Flow loading detects duplicate IDs; no generic approved-catalog drift workflow | Missing from Source and lifecycle transitions | Medium - Custom Metamodel/API | Compare versioned manifests on a schedule; deprecate removed definitions and preserve historical records. |
| SLO governance | Calibration computes percentiles; configured SLO policy list is empty | Governance asset, workflow, objective, and issue | Low - Config | Add named objectives, accountable owner, sample floor, evaluation cadence, and remediation mapping before treating calibration as compliance. |
| Source links | Runtime observations include repository path and line; revision is optional | Technical asset metadata and source URL | Medium - Custom Metamodel/API | Pin links to SHA and automate anchor validation during inventory generation. Current public branch lag is noted above. |
| Staged assets before promotion | File cards are read directly from staged directories and have no `MediaAsset` or journey ID yet | Source observation with a lifecycle identity | Medium - Custom Metamodel/API | `bin/mp panoramic staged` verifies logical and physical path correspondence. Promotion creates the asset and first persistent journey evidence; do not invent a run for pre-promotion files. |
| Cost per business outcome | Durations and quota units exist, but compute prices and human review effort are not measured | Cost metric with component-level numerator, denominator, and allocation policy | High - Architectural Mismatch | Keep the cost definition `incomplete`; add metering for compute, dollars per external unit, and review duration. Do not sum parent wall time with child execution intervals. |

## Recommended boundaries

**Put in the catalog:** Community and Domain definitions; software systems and repositories; flow and subprocess contracts; stable checkpoints and gates; policy/control definitions; SLI definitions and objective thresholds; aggregate error families selected for remediation; owners, stewards, custodians, lifecycle, classifications, typed relations, source links, and provenance.

**Keep in Panoramic and its operational stores:** individual Panoramic runs and observations; boundary event occurrences; OpenTelemetry spans and trace IDs; raw error occurrences and stack frames; sub-second status transitions; queue depths and time-series samples; media content, transcripts, and per-asset editorial evidence. Catalog views can link to filtered runtime pages without importing the records.

**Integration shape:** generate an inventory manifest from the versioned YAML flow contracts and the curated registry; validate identity, relation endpoints, required roles, and source revisions; send batched deltas through a background sync process; record import job IDs and result summaries back in Panoramic. Never wait for the catalog sync in an operational request or publication gate. Collibra Edge runs source-specific capabilities as jobs; its documented capability templates target particular data-source use cases rather than serving as a generic Panoramic collector. [Collibra Edge capabilities](https://productresources.collibra.com/docs/collibra/2026.08/Content/Edge/EdgeCapabilities/ref_edge-capabilities.htm)

## Next steps

1. Assign the Steward and Custodian responsibilities and decide which systems or domains need separate access controls.
2. Populate `APP_REVISION` in every deployed web and worker process; verify that run source links can resolve to immutable code.
3. Generate the manifest from the registry plus flow-contract YAML and fail validation when a registered contract, gate, or checkpoint disappears or changes identity.
4. Prototype one batched Collibra Import API sync for the Community, Domains, Media Pipeline, two workflow contracts, and three gates. Use a sandbox and idempotent external IDs.
5. Measure import latency, workflow side effects, stale-object handling, and review effort. Decide whether the local catalog is sufficient or Collibra's role permissions, workflow UI, and enterprise lineage justify adoption.

## Live episode discussion map

For a presentation that compares Panoramic View with governance catalogs, use a concrete progression:

1. Follow a media asset from intake through the media-publication contract. Pause at transcription confidence, editorial review, and the bleep gate. Ask what the code intends, what the operator sees, and what the trace proves.
2. Follow the nested `ztranscribe.v1` process. Contrast the local speech-to-text work and confidence evidence with the parent publication decision. Show why subsystem telemetry belongs near its engine while the contract and stewardship belong in the inventory.
3. Move to Phalanx Duel as a different kind of system. Its published rules and deterministic engine make a move replayable. Compare a deterministic state transition with a media workflow that crosses queues, local transcription, human review, quota, and an external publication boundary. Phalanx Duel is a comparison, not a currently instrumented Panoramic asset.
4. Open the JSON catalog. Ask what should be stable enough to govern, who should own it, and which facts change too quickly for a metadata catalog.
5. Close with the unresolved gaps: unassigned Steward and Custodian, optional run source revision, no configured SLO objectives, and source links awaiting publication of the reviewed source snapshot.

Useful starting points: [Panoramic View](https://www.just3ws.com/panoramic-view/), [media-pipeline source](https://github.com/just3ws/media-pipeline), [ztranscribe source](https://github.com/just3ws/ztranscribe), [Phalanx Duel source](https://github.com/phalanxduel/phalanxduel), and [Phalanx Duel canonical rules](https://github.com/phalanxduel/phalanxduel/blob/cf14f6b89c6d99ed5f511e0bb830f2ee26872efc/docs/gameplay/rules.md).
