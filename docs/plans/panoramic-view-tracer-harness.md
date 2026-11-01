---
title: Panoramic View Tracer Harness
slug: panoramic-view-tracer-harness
status: proposal
last_updated: "2026-11-01"
classification: internal_platform_documentation
---

# Panoramic View Tracer Harness

## Purpose

Make one known video a repeatable tracer round through the full media process,
from intake to publication in a dedicated test playlist. The run should prove
that the expected work happened, in the expected order, with the expected data
shape at each seam. It should also make missing, duplicated, delayed, or failed
work visible without requiring an operator to reconstruct the run from separate
dashboards.

This applies Panoramic View as runtime cartography: map business-process flow
and system inventory from evidence. The map is an operator-facing product, not
an aspirational architecture diagram. Record both impact (what happened) and
absence (what was checked but did not happen).

## Method: tracker points

A tracker point is an explicit instrumentation checkpoint at a meaningful
system seam. Each process stage has:

- **Entry**: the component accepted the work, its input contract was checked,
  and the next operation began.
- **Exit**: the component completed, emitted its output contract, and handed
  off to the next owner.
- **Error**: the component rejected or failed the work, with a bounded error
  category and enough identifiers to locate the evidence.

Entry and exit events let the harness distinguish queue wait from execution
time. Error points make failed paths first-class trails. A point that should
have occurred but is absent is reported as an evidence gap; the harness must
not infer success from a later state alone.

## Model the trail from intention to resolution

Start the trail before the first application component acts. Record the
initiating actor class and declared intention, then the concrete trigger (for
example, a fixture being uploaded to a watched location). The declared
intention belongs to the scenario manifest; runtime evidence begins at the
trigger. This keeps the human purpose and the machine-observed process
correlated without putting a person's identity or free-form sensitive text in
telemetry.

As the trail proceeds, mark the actual state transitions, decisions, and
thresholds that change what happens next. For each transition, record the
component that made it, the state before and after, the triggering event, the
decision or threshold result, and the linked entry/exit/error point. Compare
these observed transitions with the declared process contract. When the code
changes state without emitting a transition marker, report an instrumentation
gap; do not reconstruct the missing event as if it had been observed.

The trail has an explicit terminal destination. A successful tracer reaches
the expected published test-playlist item and captures its canonical
references. A failed tracer ends at a classified terminal failure or
operator-held gate, with the last confirmed checkpoint and outstanding work
visible. An absent destination is an incomplete run, not a successful one.

Every point should carry a small, stable envelope:

```text
pv.run_id             tracer round identity
pv.flow_id            versioned media process definition
pv.point_id           stable checkpoint name
pv.outcome            entered | exited | failed | absent
pv.attempt            retry number
pv.contract_version   evidence envelope version
pv.actor_kind         operator | scheduled_process | service
pv.intent_id          scenario-declared purpose identifier
pv.trigger            safe trigger category
pv.state_from / to    observed lifecycle transition, when applicable
pv.threshold          named gate or threshold decision, when applicable
service.name          emitting component
trace_id / span_id    OTel operation identity
```

Payload-specific fields remain bounded and non-sensitive: lifecycle state,
artifact/reference IDs, safe counts, duration, queue position, and error code.
Never emit transcript text, credentials, cookies, or source filenames. The
stable run ID correlates asynchronous work whose spans may not share one
continuous trace; preserve trace context where practical and use span links
where work resumes in a separate trace.

## Tracer round

The operator starts a named scenario from Media Pipeline using one pre-created,
known-good video fixture. The run manifest records the actor kind, declared
intention, fixture reference, triggering upload location, expected playlist,
process version, enabled gates, latency budgets, and assertions. A run ID is
created before the trigger and propagated to each component.

The first end-to-end scenario covers:

1. The operator's declared intention is recorded; the fixture upload triggers
   the process at the expected intake location.
2. Intake accepts the fixture and creates or finds its canonical media record.
3. Hydration and validation produce the expected media metadata.
4. ztranscribe receives the source and retains its canonical source/run
   reference, transcript, and terminal status.
5. Intelligence creates the expected summary and contextual artifacts from
   that source.
6. Review findings, implicit state transitions, and the configured quality
   gate decision are recorded.
7. The gate releases the asset; publication uses the dedicated test playlist.
8. The trail closes at its destination with the final YouTube reference and
   all canonical source/run links visible.

The test playlist must be isolated from normal publication. The manifest must
state its privacy mode and expected playlist ID, and the harness must fail
closed if publication targets anything else. Uploads consume real API quota;
the operator starts this explicit scenario, and the run report records that
side effect. A local-only or dry-run scenario can test through the release
decision without uploading.

## Sequence and health assertions

The harness evaluates an explicit flow contract rather than searching for
loosely related telemetry after the fact. Assertions should include:

- required entry/exit points exist exactly once per attempt;
- point order and allowed branches match the process definition;
- each handoff contains the required next-owner identifiers and contract
  shape;
- retries are linked to the original run and do not create duplicate sources,
  jobs, or publications;
- terminal database state agrees with the emitted evidence;
- transcription, distillation, gate, and publication references point to the
  same source asset;
- stage wait, active duration, gate hold duration, and total elapsed time are
  measured separately against scenario budgets;
- no unexpected side effect occurred, especially publication outside the test
  playlist;
- missing telemetry is reported as unknown or absent evidence, never silently
  counted as a pass.

The existing `otel-smoke --verify` proves collector transport and storage for
synthetic trace, metric, and log signals. It does not prove that a media asset
was transcribed, summarized, reviewed, or published in order. Keep that smoke
check as an infrastructure prerequisite; the tracer harness owns business-flow
assertions. OTel/OpenObserve and Jaeger provide correlated evidence, while
canonical application records remain authoritative for media, transcription,
distillation, and publication state.

## Panoramic View surface

Media Pipeline is the top-level run surface. It should show a readable overview
first, with drill-down into every checkpoint and component interaction:

- a left-to-right time axis with horizontally scrollable, fixed-width,
  side-by-side swimlanes for Media Pipeline, ztranscribe, Intelligence /
  Context Engine, YouTube, and telemetry evidence;
- tracker points at entry, exit, and error seams, connected by the observed
  path; expected-but-missing points remain visible as gaps;
- per-stage queue wait, execution latency, gate hold, retry count, and outcome;
- a run health summary with failed assertions, unexpected side effects, and
  evidence completeness;
- checkpoint detail showing expected versus observed contract shape, safe
  metadata, source record links, and trace/span links;
- direct links to the canonical ztranscribe source/run and Intelligence
  artifacts, plus the related OTel trace and logs;
- filtering by run, stage, component, outcome, and anomaly.

Swimlanes remain side by side and do not wrap into stacked rows. At a narrow
viewport, preserve the time axis and use horizontal scrolling. The main view
answers “did the process complete and where did it diverge?”; selecting a point
opens its local evidence and neighboring handoffs.

The visual language follows the walking-trail metaphor: tracker points mark
places where the system entered, exited, or failed a segment. Compressing the
time axis can make the completed route read as a loop: an execution begins,
passes gates, reaches publication, then its findings inform the next run's
scenario, vocabulary, and quality checks. This feedback loop is a separate,
clearly labeled return path; it must not imply that one run re-enters intake.

## Ownership and surfaces

- **Media Pipeline** owns the tracer-run manifest, scenario orchestration,
  publication test-target guard, run report, and the system-wide Panoramic
  View.
- **ztranscribe** owns canonical transcription source and run state. Its page
  links back to the originating tracer run; it does not duplicate the run
  ledger.
- **Context Engine / Intelligence** owns canonical distilled artifacts and
  knowledge references. Its source and insight pages link back to the tracer
  run and expose their own stage evidence.
- **OpenTelemetry collector, OpenObserve, and Jaeger** carry and display
  operational evidence keyed by `pv.run_id`; they do not own business state or
  decide whether the scenario passed.
- **CLI and MCP** expose the same run status and evidence through shared
  application services. Starting a publish-capable tracer is explicit and
  auditable; read-only inspection is safe to repeat.

## Delivery plan

1. **Map the observed flow:** inventory actual lifecycle transitions, job
   handoffs, canonical records, and telemetry in each component. Mark unknown
   seams and define the first scenario contract.
2. **Instrument tracker points:** add versioned entry/exit/error evidence at
   the existing application seams. Propagate `pv.run_id`, avoid sensitive
   payloads, and prove asynchronous correlation.
3. **Create the run harness:** persist the manifest and assertion results;
   execute one known fixture through transcription and distillation, with
   publication disabled by default.
4. **Add the guarded test publication:** support an explicit run to the
   dedicated test playlist, validate its target before upload, and report quota
   use and the resulting video reference.
5. **Render Panoramic View:** show run summary, horizontally scrollable
   side-by-side swimlanes, tracker points, latency, gaps, anomalies, and
   cross-system drill-down links.
6. **Expose CLI and MCP:** call the same run/evidence application services as
   the UI; require explicit opt-in for external publication.
7. **Prove recovery and repeatability:** rerun the fixture, force representative
   missing-point, out-of-order, retry, gate-hold, and publication-target
   failures, and verify that each appears accurately in the run report.

## Acceptance criteria

- One explicit tracer round can be followed from intake to the expected test
  playlist publication using a single `pv.run_id`.
- Entry, exit, and error points establish the observed sequence, shape, and
  latency at each declared seam.
- The report distinguishes process failure, intentional gate hold, and missing
  evidence.
- A retry is traceable and does not duplicate canonical records or publication.
- The UI remains left to right, horizontally scrollable, with non-wrapping
  side-by-side swimlanes and component-level drill-down.
- Media Pipeline, ztranscribe, Context Engine, and telemetry links agree on the
  same run and source without duplicating canonical state.
- Publish-capable runs cannot target a non-test playlist and clearly disclose
  quota-consuming side effects before execution.

## Source guidance

This plan follows the local Panoramic View foundations in
`~/my/knowledge/panoramic_view/`: runtime reality over declared architecture,
trace correlation, sequential visualization, and evidence of impact and
absence. The archived methodology also frames the map as both business-process
mapping and system-inventory mapping. The tracker-point entry/exit/error
vocabulary is the operator's clarification for applying that method to this
media flow.

Related: [Operator-Controlled Workflow Gates](operator-controlled-workflow-gates.md)
and [Media Publication Pipeline Cartography](../panoramic-view.md).
