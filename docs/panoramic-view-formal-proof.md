# Mathematical Foundations of Panoramic View

**Initiative**: Panoramic View Labs (PVL)
**Platform Root**: `zdots`
**Reference Implementation**: `media-pipeline` (`config/panoramic_flows/media-publication.v3.yml`, `ztranscribe.v1.yml`)
**Typeset Publication**: [panoramic-view-formal-proof.pdf](panoramic-view-formal-proof.pdf) (compiled from [panoramic-view-formal-proof.typ](panoramic-view-formal-proof.typ))
**Machine-Checked SMT-LIB2 Proof**: [proofs/panoramic_view.smt2](proofs/panoramic_view.smt2) (verified via `bin/mp verify-proof` / `z3`)

---

## Abstract

Panoramic View is a system-cartography and runtime-verification methodology for multi-lane pipelines. This document defines formal models for causal recoverability, typed telemetry availability, SLI cohort filtering, quota safety, and conditional diagram identity. Z3 proves the stated properties of those models. It does not establish by itself that production instrumentation emitted every event or that an external service completed an effect. Runtime boundary events, run observations, reconciliation checks, and generated source hashes provide that separate evidence.

---

## 1. Formal Workflow Contract Model

A **Panoramic Flow Contract** is a 5-tuple

$$F = (V, E, S, \kappa, \gamma)$$

where:

- $S$ is a finite ordered set of lifecycle stages (e.g., `intake`, `hydration`, `local_transcription`, `enrichment`, `publication`, `canonical_transcription`, `lifecycle`).
- $V = V_{\text{start}} \sqcup V_{\text{task}} \sqcup V_{\text{gate}} \sqcup V_{\text{end}}$ is a finite partitioned set of typed workflow nodes, with stage assignment $\sigma: V \to S$.
- $E \subseteq V \times V \times \{\text{ok}, \text{exit}, \text{error}\}$ is a finite set of labeled directed transitions.
- $\kappa: V \to 2^{C}$ maps each node to a finite set of durable checkpoint identifiers in alphabet $C$.
- $\gamma: V_{\text{gate}} \to \mathcal{P}(\Delta)$ assigns each gateway a bounded disposition alphabet $\Delta$ (reason codes and gate outcomes).

A **Journey** $j$ represents a single media asset's end-to-end lifecycle (`panoramic_journey_id`). A **Run** $r = (j, F, \rho)$ is an execution instance within journey $j$ bound to an immutable contract version $F$ and cohort class $\rho \in \{\text{operational}, \text{control}\}$.

An **Observation** emitted at step $t$ of run $r$ is a durable tuple:

$$o_t = (r, c_t, \tau_t, c_0, c_{t-1}, H_t, \ell_t)$$

where $c_t \in C$ is the active checkpoint, $\tau_t$ is the monotonic timestamp, $c_0$ is the initiating checkpoint, $c_{t-1}$ is the immediately preceding checkpoint, $H_t = \langle (g_1, d_1), \dots, (g_k, d_k) \rangle$ ($0 \le k \le K_{\max} = 32$) is the ordered prefix of gate decisions taken so far, and $\ell_t$ is the repository-relative call-site witness `(path, method, line)`.

---

## 2. Theorem 1: Causal Recoverability Across Asynchronous Boundaries

**Statement.** *For any run $r$ whose execution crosses $n \ge 1$ asynchronous worker boundaries (e.g., Solid Queue jobs across `media_hydrate`, `media_processing`, and `media_publish`), if every state transition persists $o_t$ keyed by durable run identity $r$, then any terminal or error observation $o_T$ uniquely determines the initiating intent $c_0$, immediate predecessor $c_{T-1}$, and the ordered gate-decision prefix $H_T$ without requiring in-memory call stacks or W3C trace baggage.*

**Proof.**
Proceed by induction on the observation index $t \ge 0$ within run $r$:

1. *Base case ($t = 0$)*: At run admission, $o_0 = (r, c_0, \tau_0, c_0, \bot, \langle \rangle, \ell_0)$ is persisted to PostgreSQL before any asynchronous handoff. Thus $c_0$ and $H_0 = \langle \rangle$ are durably anchored to $r$.
2. *Inductive step ($t \to t+1$)*: Suppose worker $W_a$ persists $o_t$ and enqueues job $J_b$ carrying only durable run identity $r$. When worker $W_b$ begins $J_b$, it reloads the latest persisted context $(c_0, c_t, H_t)$ for $r$.
   - If step $t+1$ is a non-gate checkpoint, $H_{t+1} = H_t$.
   - If step $t+1$ evaluates gateway $g \in V_{\text{gate}}$ with disposition $d \in \gamma(g)$ and $|H_t| < K_{\max}$, then $H_{t+1} = H_t \mathbin{\Vert} \langle (g, d) \rangle$.
   Persisting $o_{t+1} = (r, c_{t+1}, \tau_{t+1}, c_0, c_t, H_{t+1}, \ell_{t+1})$ preserves the invariant across process restarts, worker swaps, and queue delays.
3. Because $H_t$ is append-only up to $K_{\max}$ and $c_0$ is immutable for run $r$, any terminal or exception observation $o_T$ carries a self-contained witness of its causal path independent of transient trace exporters. $\blacksquare$

---

## 3. Theorem 2: Observability Completeness & Absence Proofs

**Definition (Total Gateway Partition).** A flow contract $F$ is *decision-total* if for every gateway $g \in V_{\text{gate}}$ and every runtime evaluation outcome $\omega$, there exists a unique outgoing transition $(g, v, \lambda) \in E$ with $\lambda \in \{\text{exit}, \text{error}\}$.

**Model statement.** *A typed telemetry result cannot confuse a valid zero count with an unavailable read, and the declared gateway outcome alphabet contains only `GateExit` or `GateError`.*

1. *Typed distinction*: `ValidCount(0)` and `Unavailable` are distinct constructors.
2. *Declared gateway outcomes*: A `GateOutcome` value is either `GateExit` or `GateError` by the model definition.

This theorem checks the type contract only. It does not prove every application gateway emits an observation. The generated surface proof checks discovered entrypoint mapping, while `/panoramic` reports boundary observations and unclosed interactions.

**Proof.**

The SMT data type has distinct constructors for `ValidCount` and `Unavailable`, and the `GateOutcome` type has only `GateExit` and `GateError`. The counterexample query is unsatisfiable by those type definitions. This proves only the declared type contract. Runtime code coverage and observed outcomes are checked separately by the generated surface mapping proof, PanoramicBoundaryEvent rows, and run observations. $\blacksquare$

---

## 4. Theorem 3: SLI Denominator Purity & Non-Contamination

Let $\mathcal{R}(F) = \mathcal{R}_{\text{op}} \sqcup \mathcal{R}_{\text{ctrl}}$ partition all runs of contract $F$ into **operational** runs and **synthetic control** runs (`panoramic-view-tracer`). Partition $\mathcal{R}_{\text{op}}$ by terminal class into:

- $\mathcal{R}_{\text{ok}}$: completed (`processed`)
- $\mathcal{R}_{\text{fail}}$: genuine processing failures (`failed`)
- $\mathcal{R}_{\text{excl}}$: non-failure exclusions (`duplicate`, `canceled`, `interrupted`, `active`)

Define the **Operational Completion Rate** as:

$$\widehat{R}_{\text{op}}(F) = \frac{|\mathcal{R}_{\text{ok}}|}{|\mathcal{R}_{\text{ok}}| + |\mathcal{R}_{\text{fail}}|}$$

**Statement.** *Adding any number $m \ge 0$ of synthetic control runs, duplicate ingests, or operator cancellations leaves $\widehat{R}_{\text{op}}(F)$ strictly invariant:*

$$\widehat{R}_{\text{op}}(F \cup \Delta_{\text{ctrl}} \cup \Delta_{\text{dup}} \cup \Delta_{\text{cancel}}) = \widehat{R}_{\text{op}}(F)$$

**Proof.**
The SMT model defines the rate using only operational successes and failures. Control, duplicate, and canceled counts change before and after, while operational counts remain fixed. The solver searches for a changed rate or a value outside $[0,1]$; it finds no counterexample. Calibration service specs are required to show the application applies the same cohort filter. $\blacksquare$

---

## 5. Theorem 4: Quota Safety & Bounded Starvation Under 1-Item WIP

Consider the decoupled publication lane (`media_publish`) with:

- Daily YouTube API budget $B = 10{,}000$ units, reset period $\Delta T = 24\text{h}$ (`00:00 PT / 02:00 CT`).
- Publish cost $c_{\text{pub}} = 501$ units (`video_upload` + `captions_upload` + `playlist_insert` + lookup overhead), yielding $M = \lfloor B / c_{\text{pub}} \rfloor = 19$ full publishes per cycle (assuming zero spare-quota maintenance draw).
- Strict 1-item WIP concurrency and pre-flight quota gate $Q_{\text{rem}} \ge c_{\text{pub}}$.
- Round-robin priority ring over $m$ series targets $P = (p_1, \dots, p_m)$ with intra-playlist FIFO ordering.

**Statement.**

1. *(Safety)* No publish job initiates an upload when remaining budget $Q_{\text{rem}} < c_{\text{pub}}$, and remaining budget never underflows below $0$ due to concurrent over-commit.
2. *(Bounded Starvation / Liveness)* Any editorial-cleared, enriched asset sitting at FIFO depth $d \ge 1$ in a playlist when $k \le m$ playlists are non-empty is guaranteed publication within at most

$$D(k, d) \le \left\lceil \frac{k \cdot d}{M} \right\rceil \quad \text{quota cycles.}$$

**Proof.**

1. *Safety*: Because the `media_publish` lane enforces WIP $= 1$, at most one publish transaction evaluates `YoutubeQuotaService.can_afford?(:publish)` at any instant. There is no TOCTOU race between parallel uploaders. If $Q_{\text{rem}} < c_{\text{pub}}$, the `quota_gate` transitions the asset to `quota_hold` (returning it to `enriched`), preserving $Q_{\text{rem}} \ge 0$.
2. *Liveness*: In each complete rotation of the round-robin ring across $k$ non-empty playlists, every non-empty playlist advances its FIFO head by exactly $1$ asset in at most $k$ dispatches. Therefore, an asset at FIFO depth $d$ is dispatched after at most $k \cdot d$ publish operations. Since each full quota cycle executes $M = \lfloor B / c_{\text{pub}} \rfloor$ publish operations, the number of cycles until dispatch is bounded above by $\lceil (k \cdot d) / M \rceil$. $\blacksquare$

---

## 6. Theorem 5: Conditional Cartographic Identity

Let $\Phi: \mathcal{F} \to \mathcal{D}$ be the deterministic compiler implemented by `PanoramicD2Renderer.render`, mapping a flow contract $F \in \mathcal{F}$ to its canonical D2 source string $D \in \mathcal{D}$. Let $\mathcal{C}_{\text{CI}}$ be the CI freshness gate (`bin/mp diagrams check`) asserting $D_{\text{repo}}(F) = \Phi(F)$ on every pull request and push to `main`.

**Conditional statement.** *Assuming the renderer is injective and CI confirms that the checked-in diagram is the renderer output for the runtime contract, a diagram matching that output identifies the same contract.*

**Proof.**
The SMT obligation assumes injectivity and the checked freshness equalities, then searches for unequal runtime and documented contracts that produce the same checked diagram. That counterexample is unsatisfiable under those assumptions. The obligation does not prove renderer injectivity or node-by-node visual completeness. `bin/mp diagrams check` and renderer specs verify generated artifacts against current YAML; the limitation remains explicit. $\blacksquare$

## 7. Theorem 6: Discovered Surface Mapping

`05_panoramic_surface_mapping.smt2` is generated from discovered Rails jobs, mutating routes, GraphQL mutations, MCP write tools, and `PanoramicFlowPillar::FLOW_CATALOG`. It asserts a mapping result for each discovered entrypoint and asks Z3 for an unmapped counterexample. `unsat` means the generated census found no unmapped member of those discovered sets. CLI commands, schedules, subprocesses, and file drops are also declared and reported by the runtime matrix; their catalog listing alone does not prove that they executed.

The proof certificate records SHA-256 hashes for each SMT input, the generator, and the live surface model input. `rake docs:verify` regenerates the expected proof source in memory and fails if the checked-in model or conformance ledger is stale.

---

## 8. Operational Verification Commands

Every theorem above corresponds directly to an executable verification check in `media-pipeline`:

| Theorem | Executable Proof / Check |
| :--- | :--- |
| **Theorem 1** (Causal Recoverability) | `bin/mp panoramic inspect <journey_id>` & `spec/services/panoramic_*_spec.rb` |
| **Theorem 2** (Observability Completeness) | `bin/mp panoramic verify-scheduling` & `docs/panoramic-view-calibration.md` |
| **Theorem 3** (SLI Denominator Purity) | `bin/mp panoramic calibrate media-publication --class operational` |
| **Theorem 4** (Quota Safety & Liveness) | `bin/mp datalake plan` & `bin/mp quota` |
| **Theorem 5** (Conditional Cartographic Identity) | `bin/mp diagrams check` and renderer specs; the SMT implication assumes injectivity |
| **Theorem 6** (Discovered Surface Mapping) | Generated `05_panoramic_surface_mapping.smt2`, `rake docs:prove`, and `/panoramic` runtime evidence matrix |
