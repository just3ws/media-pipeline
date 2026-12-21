# Panoramic Intent Realization Contract (conceptual v1)

This document defines a reusable conceptual contract for mapping a business intention to code, process, infrastructure, and observed outcome. The privacy preference example is illustrative; it does not claim media-pipeline implements a customer privacy-preference service.

## 1. Claim and scope

A business process is a versioned, bounded piece of work that supports a business objective. It begins when an actor or upstream process enters through a named ingress boundary and ends when the subject leaves that process through a named egress boundary. A process can emit error occurrences before it exits. Its parent business journey can continue across other processes after this local egress.

The model makes five distinct claims:

1. A declared business objective and process contract exist.
2. A specific actor or upstream process, in a known state, expressed or initiated an intent.
3. A named code point made a decision or performed a business-significant action.
4. The action crossed named software and infrastructure dependencies.
5. Evidence supports whether the intended state was realized, where it remains pending, or what is unknown.

A request response alone proves only what its contract states. Acceptance is not downstream application, and downstream application is not verified realization.

## 2. Stable definition IDs and occurrence IDs

| Identity | Scope and meaning | Stability |
|---|---|---|
| `business_objective_id` | Durable business outcome this process supports | Stable definition; version as objective semantics change |
| `business_process_id` + `process_version` | Named process contract and version | Stable definition; new version on semantic change |
| `decision_id` | Meaning of a business decision independent of code location | Stable definition |
| `codepoint_id` | Semantic instrumentation point (e.g. `privacy.preference.accepted`) | Stable across line movement; version mapping when semantics change |
| `metric_definition_id` | Formula, boundaries, unit, cohort, and success rule | Stable definition; version when formula changes |
| `boundary_id` | Named process ingress, egress, or error site | Stable definition |
| `journey_id` | Long lived business work item across executions/processes | Durable occurrence identity |
| `process_run_id` | One execution of one process version | Unique per attempt; retries get a new run |
| `intent_id` | One scoped actor expression or command | Durable through propagation and supersession |
| `observation_id` | One emitted signal/receipt | Unique occurrence |
| `causation_id` | Immediate cause/event that led to this occurrence | Per causal edge |
| `correlation_id` | Application-defined asynchronous relationship | Durable as needed; distinct from trace ID |
| `trace_id`, `span_id`, `parent_span_id` | Technical operation and timing relationship | Trace lifetime; may be sampled/rotated |
| `dependency_id`, `state_version` | Which subsystem obligation and effective version is being reported | Stable dependency definition plus occurrence version |
| `source_revision`, `source_file`, `source_line`, `symbol` | Exact implementation mapping for one deployed revision | Revision-bound; regenerate after each build |

IDs answer different questions and must never be silently aliased. A process definition ID identifies a kind of work; a process run ID identifies one execution. A trace is not a durable business journey. A pathname or inode locates a file at a moment; it is not durable content identity.

## 3. Process envelope and code-point map

Every ingress, egress, error, decision, and dependency receipt uses the same envelope (with fields optional only where the boundary contract permits):

```yaml
schema: panoramic.process-signal.v1
business_objective_id: privacy.preference.effective
business_process_id: customer.privacy.preference.change
process_version: 1
process_run_id: <new UUID per process attempt>
journey_id: <stable opaque work identity>
intent_id: <stable opaque actor-intent identity>
decision_id: privacy.preference.accept
codepoint_id: privacy.preference.accepted
boundary_id: customer.privacy.preference.ingress.accept
boundary_role: ingress # ingress | egress | error
observation_id: <unique UUID per signal>
causation_id: <immediate causal signal>
correlation_id: <application async context>
trace_id: <technical trace, if present>
span_id: <technical span, if present>
actor_ref: <opaque, access-controlled reference; no direct PII>
actor_state_before: <state/version relevant to the decision>
actor_state_after: <state/version if changed>
policy_version: <decision rules used>
dependency_id: <required downstream subsystem, when applicable>
event_time: <source occurrence time>
observed_at: <collector observation time>
source_revision: <deployed commit/build ID>
source_file: <repo-relative source path>
source_line: <line in source_revision>
symbol: <method/function/job>
outcome: accepted # accepted | applied | verified | rejected | held | deferred | failed | unknown
```

The stable `codepoint_id` carries business meaning. The exact line and symbol are a revision-specific locator. Production registration fails closed when a required ingress/egress/error code point has no source revision and resolvable source mapping. Source line changes do not create new business identities; changed semantics do.

Metric definitions map to both boundary IDs and code points:

```yaml
metric_definition_id: privacy.intent.realization.duration.v1
business_objective_id: privacy.preference.effective
business_process_id: customer.privacy.preference.change
start_boundary_id: customer.privacy.preference.ingress.accepted
stop_boundary_id: customer.privacy.preference.egress.verified
start_codepoint_id: privacy.preference.accepted
stop_codepoint_id: privacy.preference.realization.verified
unit: milliseconds
success_condition: all_required_dependencies_verified_for_latest_intent_version
cohort: operational
labels: [process_version, route, outcome]
```

The metric must be explainable from its start and stop signals. It must not use actor, intent, journey, run, or resource IDs as metric labels. Those high-cardinality identities belong in access-controlled events/traces with retention and privacy controls.

## 4. Boundary and outcome rules

- Every observed process run has exactly one ingress, identified by `boundary_id` and `observation_id`.
- An active run has no terminal egress yet; its age and last evidence are visible.
- A terminal run has exactly one process-local egress. Its outcome is `succeeded`, `rejected`, `held`, `deferred`, `cancelled`, or `failed`.
- Error occurrences have their own `error_id`/`observation_id`, stable error code, originating `codepoint_id`, and the same `business_process_id`, `process_run_id`, and `journey_id` as the run. An error may be recoverable; it does not itself imply egress.
- A terminal failure egress references the terminal error occurrence. A success egress requires every declared required dependency to be verified against the latest applicable intent and state version.
- Process-local egress means the subject has left this process scope. It does not imply the parent journey is complete.
- Missing terminal evidence is `active_or_unknown`, never inferred success. `0`, `not observed`, `unavailable`, and `unknown` remain distinct.
- Child processes retain the parent journey identity and an explicit parent/causation link while owning their own process ID, process run ID, boundaries, and outcomes.

## 5. Privacy-preference example

Illustrative process: `customer.privacy.preference.change.v1`.

```text
option presented
  -> actor expresses scoped preference (intent_id)
  -> ingress accepts it (journey_id + process_run_id)
  -> policy/authorization decision (decision_id + policy_version)
  -> authoritative state commit (state_version)
  -> outbox/event dispatch to required dependencies
  -> each subsystem receives / accepts / applies / verifies
  -> process-local verified egress
  -> parent relationship journey enters its next phase
```

The contract must define what “private” means for each participating subsystem, which dependencies are required for the business promise, and what constitutes readback. A provider that only acknowledges receipt yields `sent_unconfirmed`; do not call it verified. A newer intent can supersede an older in-flight intent; state versions/sequence numbers must prevent stale work from restoring the old preference.

## 6. Business and technical measures

| Metric | Definition | Why it matters |
|---|---|---|
| `intent_expression_to_accept_ms` | durable accept time minus expressed time (client time annotated as untrusted) | UI/ingress friction and acceptance feedback |
| `intent_accept_to_verified_ms` | last required verification time minus server accepted time | end-to-end realization latency |
| `process_boundary_duration_ms` | egress time minus ingress time for one process run | local process delay and process owner |
| `dependency_queue_wait_ms` | consumer start minus enqueue time | infrastructure / queue bottleneck |
| `dependency_apply_duration_ms` | applied time minus received/accepted time | subsystem processing delay |
| `required_dependency_coverage` | verified required dependencies / required dependencies | completeness of proof, not just throughput |
| `latest_intent_fidelity` | latest observed effective state agrees with latest accepted intent and policy version | correctness of business realization |
| `stale_intent_conflict_count` | older intent attempted to overwrite a newer version | ordering risk and temporal coupling |
| `unknown_receipt_count` | required dependencies lacking verifiable receipt by observation cutoff | unclosed evidence and risk exposure |

Before/after cohorts use the same objective, process semantics, dependency set, inclusion rules, and outcome definition. Report sample counts, versions, p50/p95/p99, success/fidelity rates, and incomplete/unknown counts. Avoid thresholds from sparse or mixed cohorts. Measure user-facing correctness and realization separately from service uptime.

DORA delivery measures can show whether teams change and recover software faster or with less instability; they do not substitute for customer-intent realization measures. Infrastructure CPU, network, storage, and queue signals explain why a process missed its objective, but do not establish that the business objective was met.

## 7. Recursive dependency mapping

A parent process declares dependency obligations and links each child receipt. Each child reports `received -> accepted -> applied -> verified`, its state/policy version, and a source/evidence reference. Recurse into further dependencies only where declared or supported by runtime evidence. Bound the graph at explicit process/service/provider contracts.

This supports three evidence classes:

- **Declared:** process contracts, objectives, expected dependency edges, and metric definitions.
- **Implemented:** code points, deployed revision, configured routes, storage, queues, and infrastructure resources.
- **Observed:** ingress/egress/error occurrences, traces, timestamps, state versions, dependency receipts, and outcomes.

AI can propose call paths, missing links, repeated sub-patterns, and likely owners. Every proposed edge retains provenance, source revision, confidence, and a validation action. Owners confirm important edges against deployed configuration and runtime evidence. Static code can miss configuration; tracing can miss unsampled/uninstrumented work; a contract can drift. Model output is an investigation lead, not evidence by itself.

## 8. Evidence-to-code-to-infrastructure registry (starter shape)

Each real process needs an inventory row with:

```yaml
business_objective_id: <objective>
business_process_id: <versioned process contract>
actor_and_state_contract: <who may act; state/version at each decision>
process_owner: <role/team>
codepoints:
  - codepoint_id: <stable semantic action>
    role: ingress | decision | egress | error
    decision_id: <business decision, if any>
    source_revision: <deployed revision>
    source_file: <path>
    source_line: <line in that revision>
    symbol: <callable>
metrics:
  - metric_definition_id: <formula and semantics>
    start_boundary_id: <explicit point>
    stop_boundary_id: <explicit point>
dependencies:
  - dependency_id: <stable system/service/provider ID>
    transport: <HTTP | event | queue | database | filesystem | device | other>
    infrastructure: <network, compute, storage, hardware, external provider>
    required_for_success: true | false
    receipt_capability: none | accepted | applied | verified
    identity_mapping: <parent intent/journey/run to child IDs>
```

Do not populate source paths or line numbers by guess. Bind them to a deployed source revision. The privacy example is a conceptual starter until a real service and its implementation are identified.
