# Panoramic View: Advanced Modernization

## Slide 1: Change the system without losing the plot

Strangler Fig migrations, feature flags, experiments, and service extraction all move behavior across boundaries.

Panoramic View helps you see what owns each decision today, what must change, and how to tell when the new path is safe.

## Slide 2: Start with the current state

Map one real user journey from intent through decision, state change, side effects, and settled outcome.

Show the code path, data owner, queues, consumers, retries, and human handoffs. Mark what you know and what you still need to verify.

## Slide 3: Find extraction candidates

Look for a cohesive capability with a clear input, decision, state owner, and outcome. Map its dependencies and callers before drawing a new service box.

Repeated handoffs, duplicated decisions, unclear ownership, and hard-to-reverse side effects are signals to investigate, not automatic reasons to extract.

## Slide 4: Draw the Strangler seam

Choose a boundary where requests can be routed to the old or new implementation. Keep the contract stable while the implementation changes behind it.

Map both paths, their state reads and writes, and the fallback. The seam is useful only if you can observe which path ran and what it changed.

## Slide 5: Compare current and target state

Describe the target journey in the same terms as the current one: actors, decisions, state owners, transitions, and outcomes.

Compare the maps. Identify which decision moves, which data authority changes, which integrations remain, and which old paths must disappear.

## Slide 6: Move decision ownership deliberately

When a decision moves from a monolith to a service, define who decides during the transition. Avoid two active authorities making conflicting choices.

Record the decision input, policy version, result, owner, and correlation identity. Then verify the old and new paths agree where parity is required.

## Slide 7: Move state ownership safely

Choose one authoritative writer at each migration stage. Map replication, ordering, idempotency, conflicts, and stale updates before dual-writing.

Track a state change from capture through commit, propagation, and settlement. “Saved” in one component may not mean the journey is complete.

## Slide 8: Use flags as controls

Feature flags can route traffic, enable a capability, or select an experiment cohort. Give each flag one purpose, an owner, a removal condition, and a rollback path.

Propagate the evaluated flag and variant with the journey. Otherwise downstream services may act on different versions of the decision.

## Slide 9: Make distributed experiments interpretable

Assign cohorts consistently and record exposure, not just assignment. Carry cohort identity across asynchronous work and retries.

Compare outcomes over a defined window. Watch for cross-cohort contamination, duplicate events, selection bias, and side effects that outlive the experiment.

## Slide 10: Keep measures honest

Separate operational outcomes from synthetic controls, duplicates, cancellations, and incomplete journeys. Define the denominator before reading the result.

Measure user-visible completion and system settlement separately when they differ. A successful response can precede a failed downstream update.

## Slide 11: Roll out in observable steps

1. Capture the baseline journey.
2. Add the seam and instrumentation.
3. Shadow or compare the new path where safe.
4. Route a bounded cohort.
5. Check outcomes and state parity.
6. Expand, pause, or roll back.

Every step has an owner, evidence, and a stop condition.

## Slide 12: Know when to expand or stop

Expand when the new path meets its outcome, correctness, and operational criteria across the intended cohort.

Stop when evidence is missing, state diverges, error rates rise, or ownership is unclear. A flag is useful only if it can stop the change before damage spreads.

## Slide 13: Retire the old path

The migration is not done when traffic first reaches the new service. Reconcile stored state, consumers, scheduled work, support procedures, and fallback code.

Remove the old path only after its callers and data responsibilities are accounted for.

## Slide 14: Keep current and target maps in time

Version the flow and its decision ownership. Record when routing, state authority, and policy changed, and which cohorts saw each version.

Now you can answer: what was true before rollout, what changed, what is true now, and what evidence supports the claim?

## Slide 15: Panoramic View as migration control

`current journey → extraction seam → bounded rollout → measured comparison → target journey`

The map connects architecture intent to runtime evidence. It helps teams move decisions and state deliberately, keep experiments interpretable, and find the moment a migration drifts.

## Slide 16: About Mike Hall

Mike Hall is a systems architect and software craftsman working with Ruby on Rails, PostgreSQL, distributed observability, legacy modernization, and local-first tools.

Panoramic View grew from mapping real production behavior across boundaries and over time.

## Slide 17: Keep exploring

- Panoramic View: `docs/panoramic-view.md`
- Formal model: `docs/panoramic-view-formal-proof.md`
- Calibration: `docs/panoramic-view-calibration.md`
- System cartography: `docs/audit/08-panoramic-view-cartography.md`
- Project: `https://github.com/just3ws/media-pipeline`
- Website: `https://www.just3ws.com/`
- Contact: `https://www.linkedin.com/in/just3ws/`

## Speaker notes

Use one capability as a running example. Map its current journey, identify the decision and state seams, then draw a target journey. Explain why extraction boundaries follow ownership and behavior rather than deployment diagrams. Walk through routing, flag evaluation, cohort propagation, and state authority. Show the measurements and stop conditions that make each rollout step reversible. Close by showing how versioned current and target maps help answer what changed and whether the system has settled.

## Source basis

- `docs/panoramic-view.md`
- `docs/panoramic-view-formal-proof.md`
- `docs/panoramic-view-calibration.md`
- `docs/audit/08-panoramic-view-cartography.md`
