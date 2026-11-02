---
title: Panoramic Workflow Comparison, SLI Collection, and SLOs
slug: panoramic-observability
status: implementation-complete-calibration-pending
last_updated: "2026-11-02"
classification: internal_platform_documentation
backlog: Z-357
---

# Panoramic Workflow Comparison, SLI Collection, and SLOs

## Outcome

Make Panoramic View the permanent instrumentation framework for normal process
runs and discrete work-item journeys. Continue the existing tracer harness as
its control test: it validates that the
instrumentation, evidence path, comparisons, and alert evaluation still work.
Keep control runs identifiable and separate from production cohorts used to
derive operating ranges. Collect measurements before selecting objectives. Let
operators compare a baseline with later runs, identify regressions or
improvements at each checkpoint, and define Alerts from measured service-level
indicators (SLIs) and explicit SLO policies.

No numeric targets are assumed in this plan. Calibration reports show sample
counts and observed distributions first; target values are an operator decision
based on representative data.

## Baseline before this implementation

- Legacy `PanoramicTrailService` events record a `run_id`, `flow_id`, contract version,
  checkpoint, component, outcome, and available trace context in
  `MediaAssetEvent.details`.
- `PanoramicFlowDefinition` originally loaded one fixed workflow contract at
  process boot.
- The original Panoramic index listed recent runs and the run page showed one
  run's checkpoint evidence. It had no durable run model, comparison view,
  SLI aggregation, SLO policy evaluator, or Alert state.
- `config/pipeline_stages.yml` contains descriptive SLO text, but those values
  are not evaluated against observed checkpoint samples.
- Entry/exit checkpoint durations existed for instrumented operations. Queue
  wait, inter-marker latency, and handoff time were not consistently measured
  as separate SLIs.

## Implemented in this slice

- Durable versioned runs, stable per-asset journey identities, normalized
  checkpoint observations, queue wait, inter-marker latency, and handoff
  latency are now defined in the pipeline schema.
- Canonical ingestion receives opaque correlation IDs; its source relation and
  per-stage run metadata retain the journey/run link through asynchronous
  stages and chunk fan-out. Context Engine keeps separate historical stage
  rows per Panoramic run, so reprocessing a canonical source does not overwrite
  prior stage timings. Its authenticated aggregate endpoint feeds per-stage
  calibration, comparison, and checkpoint/path SLO evaluation into Panoramic.
- The dashboard and `mp panoramic` provide run history, pairwise comparison,
  chronological route history, route counts/reasons, and percentile
  calibration reports. Calibration excludes control runs by default.
- Versioned SLO window evaluations persist calibration, insufficient-data,
  met, and breached states. An explicitly enabled, sufficiently sampled,
  sustained breach can raise a deduplicated dashboard Alert badge.
- The recurring evaluator is registered every five minutes, but current policy
  configuration has no targets or enabled Alert rules. Historical trails are
  legacy evidence and do not fabricate missing run/observation records.

Operational numeric ranges and targets remain intentionally unconfigured. The
next data-bearing step is to observe ordinary runs through the new envelope,
then review representative samples before approving objective values or Alert
conditions. External Alert delivery is still unconfigured; active Alert state
currently appears in the Panoramic dashboard.

The live Context Engine process returned HTTP 404 for the aggregate observations
route during the 2026-11-02 verification pass, while the new route and its request
contract tests passed in the checked-out code. Reload the app through its
authorized lifecycle, then verify the authenticated endpoint before treating
cross-system stage aggregates as live. Track activation and data-bearing
calibration under Backlog task Z-357 in the zdots Backlog.

## Panoramic map

| Dimension | Evidence to collect and expose |
|---|---|
| Structural | Workflow path and version, component ownership, checkpoint contract, source record and code revision |
| Temporal | Trigger, queue wait, checkpoint execution, retries, gate dwell, terminal path duration |
| Behavioral | Entry, exit, error, deferred, held, missing, unexpected marker, and branch decision |
| Provenance | Run ID, workflow ID/version, fixture identity, policy version, event ID, trace/span IDs, deployment revision |

Each journey must answer: what path was intended, which version ran, what
decisions were made, where work exited or continued, how long each seam and
handoff took, and where authoritative evidence lives.

Instrumentation is not enabled only for tracer targets. Normal eligible
workflow runs emit the same versioned evidence envelope and measurements. The
synthetic control run is tagged with a run class and dedicated fixture identity;
it validates coverage and end-to-end evidence delivery, but its timings do not
silently enter production operating-range calculations. A control-test failure
is an instrumentation/verification Alert, distinct from a production SLO
breach.

## Application and integration pattern mapping

| Pattern | Panoramic mapping |
|---|---|
| Service Layer (PoEAA) | `PanoramicTrailService` is the narrow application seam used by intake, hydration, enrichment, publication, and downstream handoffs. It records evidence without owning each component's business decision. |
| Unit of Work (PoEAA) | Persist each Panoramic event and its normalized observation in one local transaction. When a business transition and its route decision share the database and an explicit call seam, commit them together. Evidence write loss must be visible, never silently leave a partial measurement. |
| Active Record / Domain Model (PoEAA) | `MediaAsset` remains current lifecycle state. The append-only event history is audit evidence and a measurement source; this is not event sourcing and the event ledger does not replace domain state. |
| Process Manager (EIP) | The versioned workflow definition plus asynchronous jobs describes the long-running process and its branch decisions. `workflow_id` identifies a comparable path family; `flow_id` identifies its immutable version. |
| Correlation Identifier (EIP) | `journey_id` follows one business/work-item lifecycle across repeated executions. `run_id` identifies one execution; `correlation_id` follows its asynchronous messages and downstream replies. These differ from OTel `trace_id`. |
| Message History (EIP) | The journey/run event ledger records every component, decision, handoff, retry, and exit so operators can walk backward from an outcome to its causes. |
| Content-Based Router / Message Router (EIP) | Title review, quota, validation, and publication gates record the selected route, reason code, eligible denominator, and next disposition. Every offramp is observed, not inferred from an absent success marker. |
| Dead Letter Channel (EIP) | Failed and blocked work remain distinct dispositions with bounded reasons and a link to the last confirmed checkpoint. Counts are segmented by exit point and reason. |
| Wire Tap (EIP) | Low-cardinality calibration and SLO read models consume observed transitions as a side channel; they never own or mutate business state. |
| Idempotent Receiver (EIP) | Retries remain attributable to the same journey/run and attempt number; repeat delivery is not counted as a new journey. |

Do not model this as a success-only funnel. Every gate reports eligible count,
continued count, and named offramp counts on decision outcomes only, never on
marker-entry events. Journey history shows the exact
decision and last observed handoff; cohort metrics show where exits cluster
and how those rates change over time.

Decision reasons use bounded codes such as `title_review_required`,
`quota_unavailable`, `validation_rejected`, `processing_error`, and
`operator_hold`. Never derive a metric dimension from a free-form exception
message, source metadata, or operator note.

## Domain identifiers

- `workflow_id`: stable name for a comparable path family.
- `flow_id`: immutable, versioned workflow contract, such as
  `media-publication.v1`.
- `journey_id`: stable opaque identity for one business/work-item lifecycle.
- `run_id`: one execution of one workflow contract within a journey.
- `correlation_id`: message-level reference propagated across asynchronous
  jobs and downstream integration requests for one run. When a canonical
  source is re-used, a separate many-to-one correlation ledger preserves each
  journey without confusing content identity with work-item identity.
- `baseline_run_id`: optional explicit comparison anchor.
- `checkpoint_id`: stable measurement seam within a workflow contract.
- `slo_policy_id` and policy version: the objectives used to evaluate a run or
  time window.

Changing a contract creates a new `flow_id`; it never rewrites old evidence.
Cross-version comparisons align stable checkpoint IDs and visibly mark added,
removed, or incompatible checkpoints.

## Measurement and calibration

Collect raw observations for every eligible normal process run before enabling
threshold Alerts. Preserve individual samples and derive low-cardinality
aggregate read models. OTel metrics export is deferred because the installed
Ruby OTel API has no meter surface in this application. Never put
`journey_id`, `run_id`, asset ID, video ID, title, filename, or transcript
content in metric labels if a future exporter is added.

Checkpoint observations include execution duration, time since the prior
marker, retry attempt, queue wait where observable, route decision, reason code,
eligibility, and disposition. Path observations include trigger-to-terminal
duration, completion outcome, and evidence completeness. Intentional holds,
offramps, and contractually unreached branches are separate outcomes; they are
not counted as missing evidence or silently dropped from the denominator.

Calibration reports use production runs by default; control-test runs are a
separate selectable cohort. Reports provide journey counts, checkpoint
eligible/continued/offramp counts and rates, reason-code breakdowns, sample
count, median, tail percentiles, spread, success/error ratio, retries, handoff
latency, queue wait, and missing-evidence rate. Segment reports by
workflow/contract version and safe execution dimensions (such as component or
configured target class). Avoid assuming a normal distribution. Warn when sample
volume or workload diversity is inadequate to derive a stable range.

The canonical transcription path has its own run-scoped stage evidence and
aggregate endpoint. Its `canonical_transcription.complete` checkpoint measures
from the original Panoramic journey start through the last Context Engine
stage, including asynchronous queue delay. The preceding
`transcription.canonical_enqueue` checkpoint remains a distinct handoff
measurement.

Record queue wait separately from execution latency. Keep operator wait at
editorial gates separate from automated processing time. Include fixture and
code/deployment revision so performance changes can be attributed rather than
mistaken for workload changes.

For the canonical Context Engine handoff, persist opaque journey/run/correlation
identifiers as a separate relation to the canonical source row. A source reused
by multiple work-item journeys retains all links. Stage durations remain owned
by Context Engine and join Panoramic through this relation; source IDs are
fallback links for legacy runs only.

## SLOs and Alerts

An SLO policy can define checkpoint and whole-workflow objectives over a
rolling window:

- latency objective over eligible samples;
- success/completion objective;
- checkpoint evidence completeness;
- queue wait and gate dwell objectives when those seams are measured;
- explicit eligible outcomes, branch exclusions, and minimum sample rule.

Policy evaluation stores the policy version, window, sample count, observed
SLI, target, and pass/breach/insufficient-data state. Calibration mode records
SLIs without inventing targets. Alerts activate only after a policy has an
operator-approved target and enough data; missing instrumentation and
insufficient samples have distinct states from SLO breaches. Dashboard Alerts
require a sustained breach, deduplicate by workflow/checkpoint/policy/window,
and link to the comparison, run evidence, and runbook. The implemented action
is a dashboard badge. No external Alert delivery is configured until an
existing local observability route is selected.

The Alert is operational evidence; it does not rewrite workflow state or claim
that a run failed solely because an SLO was breached.

## Dashboard and operator tools

1. **Workflow catalog:** list stable paths, available contract versions,
   calibration coverage, and configured SLO policy state.
2. **Run history:** filter by workflow, version, fixture, outcome, and time.
3. **Run detail:** preserve the existing left-to-right checkpoint and
   top-to-bottom component map with linked records and trace context.
4. **Comparison:** select a baseline and one or more runs; align checkpoint
   evidence; show duration/outcome deltas, retries, gaps, and version changes.
5. **Calibration:** chart raw distributions and sample sufficiency before
   offering policy editing.
6. **SLO evaluation:** show per-checkpoint and whole-path SLI, target, budget,
   window, and evaluation state.
7. **Alert drill-down:** link each Alert to its policy, affected workflow,
   comparison, and evidence without exposing sensitive source content.

CLI and MCP inspection should call the same read services as the dashboard.
Mutating a workflow contract or SLO policy is explicit and versioned. Starting
a public or quota-consuming tracer remains a separate explicit action.

## Add a Panoramic path

Add a new `config/panoramic_flows/<name>.vN.yml` contract with a new immutable
`flow_id`, stable `workflow_id`, checkpoint IDs, and branch nodes. Register the
ID on the owning `MediaTarget` as `panoramic_flow_id`; target synchronization
preserves that selection. Restart/reload the application to load a newly added
contract. Do not edit an existing version after runs reference it. Add explicit
reason-code mappings at each gate and tests for each continue/offramp route.

Add SLO policies only after collecting the operational cohort. Bump policy
version whenever the target, eligible outcomes, window, sample rule, or Alert
condition changes. Keep the global policy mode in calibration until that review
is complete.

## Implementation sequence

1. Add stable journey, run, and correlation identities; bind each run to its
   workflow and contract version and record fixture/revision metadata.
2. Instrument routing decisions, offramps, queue wait, execution duration,
   inter-marker latency, retries, and terminal outcome. Persist bounded
   observations and derive low-cardinality aggregates without sensitive or
   run-specific labels.
3. Build calibration and comparison read services; expose them in CLI and the
   Panoramic dashboard with cross-version gaps made explicit.
4. Add versioned SLO policies and a rolling-window evaluator. Start in
   calibration-only mode with no numeric targets.
5. Add Alert rules and delivery through the established local observability
   route only after policies have approved targets and sufficient samples.
6. Update the Panoramic agent skill, Media Pipeline AGENTS guidance, zdots
   tooling catalog, CLI reference, and runbooks.

## Acceptance criteria

- Multiple executions of the same workflow version are filterable and
  comparable; runs are never conflated by asset identity.
- A contract change creates a new immutable `flow_id`; old runs render against
  the contract they recorded.
- A comparison shows aligned checkpoint outcomes, duration deltas, retries,
  queue wait, branch holds, and missing/unmapped evidence.
- A journey history shows route decisions, continued branches, offramps,
  reason codes, retries, and a backward link to preceding evidence.
- Every instrumented gate reports eligible, continued, and offramped counts;
  exit rates are segmented by decision point and reason.
- Raw observations remain available for calibration and can be re-aggregated
  without rerunning source media.
- Calibration output includes sample counts and distributions and does not
  silently assume Gaussian timings or invent an objective.
- Checkpoint and whole-workflow policies are versioned and can report
  pass/breach/insufficient-data separately.
- No Alert fires for an unconfigured target or an intentional hold. Once
  enabled, breach Alerts link to policy and evidence and deduplicate across
  repeated evaluator runs.
- CLI, dashboard, and MCP read the same workflow, comparison, and evaluation
  services.
- Agent guidance explains safe read-only inspection and explicitly warns that
  worker-status commands can start workers where that behavior applies.

## Risks and safeguards

- High-cardinality telemetry: keep run-specific IDs in persisted events and
  trace attributes, not future metric labels.
- Biased samples: preserve workload/fixture/version context and show sample
  sufficiency; do not mix materially different paths into one range.
- Cross-version false matches: align only stable checkpoint IDs and show
  incompatible or unmapped checkpoints.
- Alert noise: require an explicit policy target and sustained breach before
  delivery; distinguish holds, missing evidence, and insufficient data.
- Sensitive media: never put source content or private identifiers in SLO
  labels, public docs, or Alert messages.
- Operational side effects: keep publication-capable tracer runs separately
  guarded; observation and comparison commands remain read-only.

## Pattern references

- [Fowler's PoEAA catalog](https://martinfowler.com/eaaCatalog/index.html),
  especially [Service Layer](https://martinfowler.com/eaaCatalog/serviceLayer.html)
  and Unit of Work.
- [Enterprise Integration Patterns catalog](https://www.enterpriseintegrationpatterns.com/patterns/messaging/),
  especially [Message History](https://www.enterpriseintegrationpatterns.com/patterns/messaging/MessageHistory.html)
  and [Correlation Identifier](https://www.enterpriseintegrationpatterns.com/patterns/messaging/CorrelationIdentifier.html).
