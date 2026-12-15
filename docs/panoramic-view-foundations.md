# Panoramic View: Keeping Ground Truth as Systems Change

## Slide 1: When the ground keeps moving

Systems change. Code piles up. Some of it arrives faster than anyone can understand it.

So what is the system doing now? Where? Why? When did it change?

## Slide 2: Four questions reveal a system

Start with four questions:

- **Before:** What is true, and what is supposed to happen?
- **During:** What happens, where, and by whose decision?
- **After:** What changed, what resulted, and what evidence remains?
- **What if?** Which alternate path, failure, delay, or unknown could change the result?

Keep asking them. They reveal the system around the work.

## Slide 3: State is the smallest system

If something has state and that state can change, you can describe it as a state machine. The possible states may be unbounded.

`A.foo`: `{unset → 1 → 2}`. The names are local. The change has a before, a transition, and an after.

The system can change without being observed. Mark the gap. Don't fill it with a guess.

## Slide 4: Learn the ideas on their own

Characterization tests. Seams. Tracing. Domain language. Value streams. Each helps on its own.

Learn them one at a time. Connect them around real work, and Panoramic View starts to emerge.

## Slide 5: Before means establish the origin

Before work begins, capture its identity, starting state, context, and intent.

Tests do this with setup. Production needs the same starting coordinates, especially across async handoffs.

## Slide 6: During means observe decisions

During the work, name the seams and record each decision in domain language.

Characterization tests show what a seam does today. Follow it across queues, workers, services, and teams.

The click, confirmation, database commit, and downstream change are separate moments. Follow them all.

## Slide 7: After means account for outcomes

Afterward, record the new state and the evidence. The journey ends in a known outcome or stays visibly active.

Did the write commit? Did it propagate? Did the system settle, or can a stale process still overwrite it? Say what “done” means, then prove it.

Zero is a valid measurement. Unavailable is unknown. A recorded `NOOP` is not missing evidence.

## Slide 8: What if means map alternatives

What if a precondition changes, a dependency fails, a worker stops, quota runs out, or evidence disappears?

Put each branch in the flow contract: exit, error, hold, retry, or terminal outcome.

## Slide 9: From questions to a journey

`customer intent → captured decision → durable commit → propagation → settled effect`

The mallet strikes. The vibration travels. Identity, checkpoints, and correlation show how far the change went.

Now you have a journey, not just timestamps.

## Slide 10: The Ruby craft connection

- **Observer pattern:** a semantic decision event lets Support, Operations, and Analytics observe the same fact independently.
- **Rails instrumentation:** `ActiveSupport::Notifications`, Rack middleware, and callbacks wrap execution and publish structured events without mixing every listener's concern into domain logic.
- **TDD setup and teardown:** known preconditions and clean boundaries become pinned origins and control bands for production journeys.
- **Nested RSpec contexts:** named capabilities and branches under explicit preconditions become readable decision maps and living specifications.

Local craft. System-wide view.

## Slide 11: Where the work happens

Map the work from intake through workers, storage, and outside services. Mark every handoff.

Go where the work happens. Follow real execution and support evidence, not just the architecture slide.

## Slide 12: Expand the view

- **Longitudinal:** follow one journey from before through after.
- **Latitudinal:** compare the layers and components participating at a point in the journey.
- **Contextual:** reconcile declared behavior, implementation, and observed evidence.
- **Temporal:** understand ordering, latency, retries, and change.

Follow one journey. Then look across layers, contexts, and time.

## Slide 13: One map, three accounts

1. **Declared:** docs, schemas, flow contracts, and API descriptions.
2. **Implemented:** application code, database state, jobs, and configuration.
3. **Observed:** traces, persisted journeys, metrics, and live probes.

Compare the accounts. The gaps are the work. The shared map lets each team see the same journey.

## Slide 14: Shared coordinates expose organization

Named seams show where decisions happen, who owns them, and who depends on them.

Conway's Law shows how systems mirror communication. Use the observed flow to shape collaboration, not an aspirational org chart.

Use the same business language in code, docs, and operations.

## Slide 15: Tune the Sound Above

Queues build. Decisions branch. Failures cross boundaries. Each team hears a different racket.

Panoramic View tunes those signals into a shared account of what happened, where, and why.

Compare docs, code, and runtime. Make the gaps visible. Decide what to do next.

## Slide 16: Calibrate what you measure

Instrument meaningful transitions. Keep real work separate from controls, duplicates, and cancellations.

Calibrate the sensors. Check whether the evidence supports the claim. Prove the invariants you depend on.

## Slide 17: The synthesized Panoramic View

**Before. During. After. What if?** These questions fit every state change. The state names belong to each system.

Together, these practices connect software, teams, decisions, and evidence across time.

Each practice stands on its own. Together, they show the whole system.

Keep the map current: what was true, what changed, and what the evidence says now. People and AI can work from the same ground truth.

Can you find the journey, decision, evidence, and next action?

## Slide 18: About Mike Hall

Mike Hall is a systems architect and software craftsman working with Ruby on Rails, PostgreSQL, distributed observability, legacy modernization, and local-first tools.

Panoramic View grew from mapping real production behavior across system boundaries and over time.

## Slide 19: Keep exploring

- Panoramic View overview: `docs/panoramic-view.md`
- Formal model and invariants: `docs/panoramic-view-formal-proof.md`
- Calibration and evidence limits: `docs/panoramic-view-calibration.md`
- Cartography and reconciliation: `docs/audit/08-panoramic-view-cartography.md`
- Project and source: `https://github.com/just3ws/media-pipeline`
- Website and interviews: `https://www.just3ws.com/`
- Contact and profiles: `https://www.linkedin.com/in/just3ws/`

## Speaker notes

Open with the moving-ground problem, then introduce state and transition as the smallest unit of system behavior. Use `A.foo: unset → 1 → 2` to distinguish system-specific meaning from the general before/transition/after structure. Clarify that unobserved change still happens and must remain marked as unknown. Present Before / During / After / What if? as tools for describing the history and alternatives. Make clear each concept is independently useful; synthesis establishes shared, time-aware ground truth. Widen to boundaries, value flow, reconciliation, calibration, and invariants. Close by asking where the system changed and what evidence establishes that.

## Source basis

- `docs/panoramic-view.md`
- `docs/panoramic-view-formal-proof.md`
- `docs/panoramic-view-calibration.md`
- `docs/audit/08-panoramic-view-cartography.md`
- `docs/proofs/panoramic_view.smt2`
