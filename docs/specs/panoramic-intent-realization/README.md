# Intent realization model artifacts

For the broader cross-system model, see [Panoramic View: mapping the system as a complicated machine](../panoramic-system-as-machine.md), its [nested inverted graph source](../panoramic-system-as-machine.mmd), and the [rendered system map](../../diagrams/rendered/panoramic-system-as-machine.svg).

This package formalizes an illustrative customer privacy-preference journey. The BPMN/state artifacts define process boundaries and lifecycle; the signal timeline and waterfall define when evidence is emitted and how intervals are measured; the SMT-LIB model checks core identity, terminal, success, metric, and privacy-label invariants.

## Artifacts

| Artifact | Purpose |
|---|---|
| [Conceptual contract](contract.md) | Definitions, ID scopes, envelope, boundaries, metric formulas, dependency recursion, and inventory schema |
| [SMT-LIB2 model](../../proofs/panoramic_intent_realization.smt2) | Seven checked counterexample obligations |
| [BPMN 2.0 process](../../diagrams/src/panoramic-intent-realization/intent-realization.bpmn) | Actor, authority, dependencies, process-local terminal outcomes |
| [State diagram source](../../diagrams/src/panoramic-intent-realization/state.mmd) and [rendered SVG](../../diagrams/rendered/panoramic-intent-realization/state.svg) | Intent and relationship lifecycle, including retry, supersession, error, and unknown |
| [Signal sequence source](../../diagrams/src/panoramic-intent-realization/signal-timeline.mmd) and [rendered SVG](../../diagrams/rendered/panoramic-intent-realization/signal-timeline.svg) | Cross-system signals and shared identities |
| [Timeline source](../../diagrams/src/panoramic-intent-realization/timeline.mmd) and [rendered SVG](../../diagrams/rendered/panoramic-intent-realization/timeline.svg) | Ordered events from offer to settled egress |
| [Waterfall SVG](../../diagrams/rendered/panoramic-intent-realization/waterfall.svg) | Schematic latency intervals; not production data |

## Verification

Run `z3 docs/proofs/panoramic_intent_realization.smt2`. Expected output is one `sat` base model followed by seven `unsat` counterexample queries. Parse the BPMN XML with a BPMN 2.0 tool; the XML also includes diagram interchange coordinates. Render the Mermaid sources with `mmdc` when the Mermaid CLI browser runtime is available.

The example is conceptual and is not a declaration that media-pipeline currently implements a customer privacy-preference workflow. Populate source file/line mappings only after binding a real process to a deployed source revision.
