# Panoramic View: The Deeper Concepts

## Slide 1: From useful practices to a shared map

Characterization tests. Journey maps. Traces. Domain language. Value streams. Each solves a problem on its own.

Together, they help explain one changing system.

## Slide 2: State and change are the kernel

If a thing has state and it can change, you can describe it as a state machine. The possible states may be unbounded.

`A.foo`: `{unset → 1 → 2}`. The names are local. The change has a before, a transition, and an after.

Add identity, time, and context. Now the sequence is evidence. If nobody observed a change, mark it unknown. Don't guess.

## Slide 3: Begin with characterization

When behavior is unclear, record what the system actually does. Characterization tests capture intended and accidental behavior before you change it.

First, get the evidence.

## Slide 4: Find the seam

A seam lets you observe or change behavior without rewriting every dependent part. It might be a method, callback, middleware, event, or interface.

Across services, look at queue handoffs, calls, persistence, and business decisions.

## Slide 5: Map the user journey

Start with the outcome the customer wants. Follow the work, including waits, handoffs, retries, approvals, and failures.

Keep the technical details connected to the value delivered.

The click, confirmation, commit, propagation, and settled effect aren't the same moment. Follow each one.

## Slide 6: Name decision points

At each fork, name the preconditions, decision, and next path in business language.

The checkbox may change before the database or queue does. Mark where the choice is captured and where it takes effect.

Nested RSpec contexts do this locally. At system scale, the branches become a readable map for tests and runtime evidence.

## Slide 7: Wrap seams with instrumentation

Wrap a seam to observe cross-cutting behavior. Keep diagnostic code out of every business method.

Rails gives you `ActiveSupport::Notifications`, Rack middleware, filters, and callbacks. Emit named events with context. Carry that context across async work.

## Slide 8: Let observers stay independent

The Observer pattern separates a change from the listeners. One named event can serve operations, audit, analytics, and support.

Keep the event meaningful. Keep enough evidence to answer the question.

The decision is the mallet strike. Follow the vibration until the system settles. Otherwise, a stale writer may put the old value back.

## Slide 9: Preserve causal order

Timestamps alone don't prove cause. Correlation IDs, parent context, and checkpoints show the path through commit, propagation, retries, and settlement.

Now you can explain how the journey got there.

## Slide 10: Keep one language across contexts

Name the business decision, not just the implementation. Show where the concept crosses contexts.

Use the same terms in code, product docs, operations, and support. Tie each term to its contract, code, and evidence.

## Slide 11: Reconcile three accounts

- **Declared:** flow contracts, docs, schemas, and API descriptions.
- **Implemented:** code, configuration, persisted state, and jobs.
- **Observed:** traces, journey checkpoints, metrics, and probes.

Compare them. The disagreement shows where to look.

## Slide 12: Make the map a boundary object

A shared journey map gives Support, Engineering, Product, and Business one place to start.

Each group can ask its own question and still point to the same reality.

## Slide 13: See value flow and team boundaries

Go see the work. Value-stream mapping shows where it waits. Conway's Law explains why system boundaries often mirror team boundaries.

Use the observed handoffs to shape how teams work together.

## Slide 14: Tune the Sound Above

Each team hears a fragment. Queues, decisions, retries, and failures become a racket.

Journey maps, seams, and traces put the fragments in order. Now the system sounds like one coordinated piece.

## Slide 15: Calibrate the instruments

Measure meaningful transitions. Separate real work from test runs. Keep unavailable distinct from zero.

Can your instrument see the journey? Does the evidence support the claim? A trace has limits.

## Slide 16: Test the model's invariants

Check the claims that matter: context survives handoffs, gateways have outcomes, control runs stay separate, quota stays safe, and diagrams match contracts.

Proofs test the model. Calibration checks it against the running system.

## Slide 17: How the concepts compose

`user outcome → journey → decision seam → semantic event → causal evidence → three-account reconciliation → shared action`

Tests preserve behavior. Journeys add context. Instrumentation records decisions. Traces keep order. Shared language makes the map useful. Reconciliation finds change.

## Slide 18: Panoramic View emerges

Each practice works on its own. Together, they show what the system should do, what it does, where decisions happen, and when reality changes.

That's Panoramic View: shared context while the system changes.

## Slide 19: About Mike Hall

Mike Hall is a systems architect and software craftsman working with Ruby on Rails, PostgreSQL, distributed observability, legacy modernization, and local-first tools.

Panoramic View grew from mapping real production behavior across system boundaries and over time.

## Slide 20: Keep exploring

- Panoramic View overview: `docs/panoramic-view.md`
- Formal model and invariants: `docs/panoramic-view-formal-proof.md`
- Calibration and evidence limits: `docs/panoramic-view-calibration.md`
- Cartography and reconciliation: `docs/audit/08-panoramic-view-cartography.md`
- Project and source: `https://github.com/just3ws/media-pipeline`
- Website and interviews: `https://www.just3ws.com/`
- Contact and profiles: `https://www.linkedin.com/in/just3ws/`

## Speaker notes

Start from the smallest premise: state can change, so behavior can be described as transitions. Use `A.foo: unset → 1 → 2` to separate local meaning from the universal before/transition/after structure. Follow one user preference from intent, through capture and commit, across the queue, to settled effect. Show how a stale writer can reverse the apparent success. Add identity, time, and context; teach each practice independently before connecting them through the journey. Emphasize evidence limits and close by asking how far the change propagated and what proves it settled.

## Source basis

- `docs/panoramic-view.md`
- `docs/panoramic-view-formal-proof.md`
- `docs/panoramic-view-calibration.md`
- `docs/audit/08-panoramic-view-cartography.md`
- `docs/proofs/panoramic_view.smt2`
