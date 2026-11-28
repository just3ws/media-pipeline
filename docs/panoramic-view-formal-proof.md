# Mathematical Foundations of Panoramic View

**Initiative**: Panoramic View Labs (PVL)
**Platform Root**: `zdots`
**Reference Implementation**: `media-pipeline` (`config/panoramic_flows/media-publication.v3.yml`, `ztranscribe.v1.yml`)
**Typeset Publication**: [panoramic-view-formal-proof.pdf](panoramic-view-formal-proof.pdf) (compiled from [panoramic-view-formal-proof.typ](panoramic-view-formal-proof.typ))
**Machine-Checked SMT-LIB2 Proof**: [proofs/panoramic_view.smt2](proofs/panoramic_view.smt2) (verified via `bin/mp verify-proof` / `z3`)

---

## Abstract

Panoramic View is a deterministic system-cartography and runtime-verification methodology for sovereign, multi-lane pipelines. Unlike ad-hoc observability stacks that rely on sampled traces and hand-drawn architecture diagrams, Panoramic View binds a declarative workflow contract to durable causal observations, explicit off-ramp absence proofs, isolated calibration cohorts, and CI-verified diagram compilation. This document states the formal model and proves five core properties: **Causal Recoverability**, **Observability Completeness**, **SLI Denominator Purity**, **Quota Safety & Bounded Starvation**, and **Zero Cartographic Drift**.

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

**Statement.** *In a decision-total Panoramic Flow Contract $F$ where empty scheduler evaluations emit an explicit `NOOP` absence proof (`round_robin_noop`) and unavailable telemetry reads return a distinguished sentinel $\bot_{\text{unavail}}$ rather than $0$, every admitted run $r$ satisfies:*

1. *No silent disappearance*: At any time $\tau$, $r$ is either active at a known checkpoint $c_t$ or in exactly one explicit terminal class $T(F) = \{\text{processed}, \text{duplicate}, \text{review\_hold}, \text{quota\_hold}, \text{round\_robin\_noop}, \text{canceled}, \text{interrupted}, \text{failed}\}$.
2. *Epistemic distinction*: Evidence of absence (`NOOP` recorded in the dispatch ledger, count $= 0$ with valid read) is formally distinguishable from absence of evidence ($\bot_{\text{unavail}}$, e.g., `unauthorized` aggregate query).

**Proof.**

1. By construction of $V_{\text{end}}$ in `media-publication.v3.yml`, every gateway (`content_identity`, `title_review`, `round_robin_gate`, `quota_gate`) has exhaustive `exit:` and `error:` branches, and global lifecycle interrupts (`operator_cancel`, `worker_interrupt`) have explicit terminal nodes. Since every transition is guarded by AASM state persistence and checkpoint recording, no run can exit an active stage without recording either a successor checkpoint or a terminal node in $T(F)$.
2. Let $\mathcal{Q}(r) \in \mathbb{N} \cup \{\bot_{\text{unavail}}\}$ be a calibration read. Because $\bot_{\text{unavail}} \notin \mathbb{N}$, the predicate $\mathcal{Q}(r) = 0$ (verified empty queue / `NOOP` absence proof) is disjoint from $\mathcal{Q}(r) = \bot_{\text{unavail}}$ (query failure or missing credentials), preventing false-zero health claims. $\blacksquare$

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
By cohort isolation, $\Delta_{\text{ctrl}} \cap \mathcal{R}_{\text{op}} = \emptyset$, so neither numerator $|\mathcal{R}_{\text{ok}}|$ nor denominator $|\mathcal{R}_{\text{ok}}| + |\mathcal{R}_{\text{fail}}|$ changes. By outcome classification, $\Delta_{\text{dup}} \cup \Delta_{\text{cancel}} \subseteq \mathcal{R}_{\text{excl}}$, which is disjoint from both $\mathcal{R}_{\text{ok}}$ and $\mathcal{R}_{\text{fail}}$. Therefore both numerator and denominator are unchanged, proving zero contamination of operational SLIs by synthetic canaries, deduplicated uploads, or intentional operator cancellations. $\blacksquare$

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

## 6. Theorem 5: Zero Cartographic Drift (Contract-Diagram Bijection)

Let $\Phi: \mathcal{F} \to \mathcal{D}$ be the deterministic compiler implemented by `PanoramicD2Renderer.render`, mapping a flow contract $F \in \mathcal{F}$ to its canonical D2 source string $D \in \mathcal{D}$. Let $\mathcal{C}_{\text{CI}}$ be the CI freshness gate (`bin/mp diagrams check`) asserting $D_{\text{repo}}(F) = \Phi(F)$ on every pull request and push to `main`.

**Statement.** *If $\mathcal{C}_{\text{CI}}$ passes on commit $h$, then the published topology diagram $D_{\text{repo}}(F)$ is structurally isomorphic to the runtime flow contract $F$ at commit $h$: every stage, node, gateway, off-ramp, and transition in $F$ appears in $D_{\text{repo}}(F)$ and vice versa.*

**Proof.**
`PanoramicD2Renderer#to_d2` iterates deterministically over `flow_definition.stages`, `flow_definition.nodes`, and `flow_definition.flows` with zero non-deterministic inputs (no timestamps, no random IDs, no database reads). Hence $\Phi$ is a pure function, and distinct sets of nodes, stages, or edges produce distinct D2 outputs. Because $\mathcal{C}_{\text{CI}}$ enforces string equality $D_{\text{repo}}(F) = \Phi(F)$, any unreflected edit to `config/panoramic_flows/*.yml` causes $\mathcal{C}_{\text{CI}}$ to reject commit $h$. Thus structural drift between runtime contract and visual cartography is impossible on any passing build. $\blacksquare$

---

## 7. Operational Verification Commands

Every theorem above corresponds directly to an executable verification check in `media-pipeline`:

| Theorem | Executable Proof / Check |
| :--- | :--- |
| **Theorem 1** (Causal Recoverability) | `bin/mp panoramic inspect <journey_id>` & `spec/services/panoramic_*_spec.rb` |
| **Theorem 2** (Observability Completeness) | `bin/mp panoramic verify-scheduling` & `docs/panoramic-view-calibration.md` |
| **Theorem 3** (SLI Denominator Purity) | `bin/mp panoramic calibrate media-publication --class operational` |
| **Theorem 4** (Quota Safety & Liveness) | `bin/mp datalake plan` & `bin/mp quota` |
| **Theorem 5** (Zero Cartographic Drift) | `bin/mp diagrams check` (enforced in `.github/workflows/ci.yml`) |
