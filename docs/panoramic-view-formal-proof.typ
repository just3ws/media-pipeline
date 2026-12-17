// Mathematical Foundations of Panoramic View
// Compiled with: typst compile docs/panoramic-view-formal-proof.typ docs/panoramic-view-formal-proof.pdf

#set document(
  title: "Mathematical Foundations of Panoramic View",
  author: "Mike Hall (Panoramic View Labs / PVL)",
)

#set page(
  paper: "us-letter",
  margin: (x: 0.9in, y: 0.9in),
  header: context {
    if counter(page).get().first() > 1 [
      #set text(size: 8.5pt, fill: rgb("#64748b"))
      Mathematical Foundations of Panoramic View
      #h(1fr)
      Panoramic View Labs (PVL)
    ]
  },
  footer: context [
    #set text(size: 8.5pt, fill: rgb("#64748b"))
    Platform Root: zdots | Reference: media-pipeline (media-publication.v3)
    #h(1fr)
    Page #counter(page).display("1 of 1", both: true)
  ],
)

#set text(font: ("New Computer Modern", "Georgia", "Helvetica"), size: 10.5pt, fill: rgb("#0f172a"))
#set par(leading: 0.65em, justify: true)
#set heading(numbering: "1.1")

#let theorem(title, body) = block(
  width: 100%,
  fill: rgb("#f8fafc"),
  stroke: (left: 3pt + rgb("#0f766e"), rest: 0.5pt + rgb("#cbd5e1")),
  radius: 3pt,
  inset: 10pt,
  breakable: true,
)[
  #text(weight: "bold", fill: rgb("#0f766e"))[#title.] #h(4pt)
  #emph(body)
]

#let proof(body) = block(
  width: 100%,
  inset: (left: 6pt, top: 4pt, bottom: 8pt),
  breakable: true,
)[
  #text(weight: "bold", style: "italic")[Proof.] #h(4pt) #body #h(1fr) $square$
]

// Title Banner
#block(
  width: 100%,
  inset: (bottom: 14pt),
  stroke: (bottom: 1.5pt + rgb("#0f766e")),
)[
  #text(size: 9pt, weight: "bold", fill: rgb("#0f766e"), tracking: 0.08em)[
    PANORAMIC VIEW LABS (PVL) TECHNICAL MONOGRAPH
  ]
  #v(4pt)
  #text(size: 21pt, weight: "bold", fill: rgb("#0f172a"))[
    Mathematical Foundations of Panoramic View
  ]
  #v(5pt)
  #text(size: 10pt, fill: rgb("#475569"))[
    Formal Models of Causal Recoverability, Typed Telemetry, SLI Purity, Quota Safety, and Surface Mapping
  ]
  #v(6pt)
  #text(size: 9pt, fill: rgb("#64748b"))[
    Author: Mike Hall (`@just3ws-mike`) #h(10pt) | #h(10pt) Platform: `zdots` / `media-pipeline` #h(10pt) | #h(10pt) Contract: `media-publication.v3`
  ]
]

#v(10pt)

#block(
  width: 100%,
  fill: rgb("#f1f5f9"),
  radius: 4pt,
  inset: 10pt,
)[
  #text(weight: "bold")[Abstract.] Panoramic View combines formal models with durable runtime evidence. Z3 proves properties of the stated models; it does not by itself prove that production emitted every event or that an external service completed an effect. The runtime boundary matrix, run observations, reconciliation checks, generated proof inputs, and their recorded hashes provide that separate evidence.
]

= Formal Workflow Contract Model

A *Panoramic Flow Contract* is a 5-tuple $F = (V, E, S, kappa, gamma)$ where:
- $S$ is a finite ordered set of lifecycle stages (`intake`, `hydration`, `local_transcription`, `enrichment`, `publication`, `canonical_transcription`, `lifecycle`).
- $V = V_"start" union.sq V_"task" union.sq V_"gate" union.sq V_"end"$ is a finite partitioned set of typed workflow nodes with stage assignment $sigma: V -> S$.
- $E subset.eq V times V times {"ok", "exit", "error"}$ is a finite set of labeled directed transitions.
- $kappa: V -> 2^C$ maps each node to a finite set of durable checkpoint identifiers in alphabet $C$.
- $gamma: V_"gate" -> cal(P)(Delta)$ assigns each gateway a bounded disposition alphabet $Delta$.

A *Journey* $j$ denotes a single asset's end-to-end lifecycle (`panoramic_journey_id`). A *Run* $r = (j, F, rho)$ binds execution to an immutable contract $F$ and cohort class $rho in {"operational", "control"}$. Every persisted observation at step $t$ of run $r$ is a tuple:
$ o_t = (r, c_t, tau_t, c_0, c_(t-1), H_t, ell_t) $
where $c_t in C$ is the active checkpoint, $tau_t$ is the monotonic timestamp, $c_0$ is the initiating checkpoint, $c_(t-1)$ is the immediate predecessor, $H_t = chevron.l (g_1, d_1), dots, (g_k, d_k) chevron.r$ ($0 <= k <= K_"max" = 32$) is the ordered gate-decision prefix, and $ell_t$ is the repository-relative call-site witness `(path, method, line)`.

= Causal Recoverability Across Asynchronous Boundaries

#theorem("Theorem 1 (Causal Recoverability)")[
  For any run $r$ crossing $n >= 1$ asynchronous worker boundaries (e.g., Solid Queue jobs across `media_hydrate`, `media_processing`, and `media_publish`), if every transition persists $o_t$ keyed by durable run identity $r$, then any terminal or error observation $o_T$ uniquely determines the initiating intent $c_0$, immediate predecessor $c_(T-1)$, and ordered gate-decision prefix $H_T$ without relying on ephemeral call stacks or W3C trace baggage.
]

#proof[
  Proceed by induction on observation index $t >= 0$ within run $r$.
  - *Base case ($t = 0$)*: At admission, $o_0 = (r, c_0, tau_0, c_0, bot, chevron.l chevron.r, ell_0)$ is persisted to PostgreSQL prior to any asynchronous handoff. Thus $c_0$ and $H_0 = chevron.l chevron.r$ are durably anchored to $r$.
  - *Inductive step ($t -> t + 1$)*: Suppose worker $W_a$ persists $o_t$ and enqueues job $J_b$ carrying only durable identity $r$. When worker $W_b$ executes $J_b$, it reloads $(c_0, c_t, H_t)$ for $r$. If step $t + 1$ is a non-gate checkpoint, $H_(t+1) = H_t$; if it evaluates gateway $g in V_"gate"$ with disposition $d in gamma(g)$ and $|H_t| < K_"max"$, then $H_(t+1) = H_t || chevron.l (g, d) chevron.r$. Persisting $o_(t+1)$ preserves the invariant across process restarts, worker swaps, and queue delays.
  Because $c_0$ is immutable and $H_t$ is append-only up to $K_"max"$, any terminal or error observation $o_T$ is a self-contained witness of its causal path.
]

= Observability Completeness & Absence Proofs

A flow contract $F$ is *decision-total* if for every gateway $g in V_"gate"$ and every runtime outcome $omega$, there exists a unique outgoing transition $(g, v, lambda) in E$ with $lambda in {"exit", "error"}$.

#theorem("Theorem 2 (Typed Telemetry Contract)")[
  A typed telemetry result distinguishes `ValidCount(0)` from `Unavailable`, and the declared gateway outcome type contains only `GateExit` or `GateError`.
]

#proof[
  The algebraic data type has distinct constructors for a valid count and an unavailable read. This proves the type contract only; it does not prove every application gateway emits an observation. The generated surface proof and Panoramic runtime evidence matrix check those implementation facts.
]

= SLI Denominator Purity & Non-Contamination

Partition all runs $cal(R)(F) = cal(R)_"op" union.sq cal(R)_"ctrl"$ into operational and synthetic control (`panoramic-view-tracer`) cohorts. Partition $cal(R)_"op"$ into completed ($cal(R)_"ok"$), genuine failures ($cal(R)_"fail"$), and non-failure exclusions ($cal(R)_"excl"$: duplicates, operator cancellations, worker interrupts, active runs). Define the operational completion rate:
$ hat(R)_"op"(F) = (|cal(R)_"ok"|) / (|cal(R)_"ok"| + |cal(R)_"fail"|) $

#theorem("Theorem 3 (SLI Denominator Purity)")[
  Adding any number $m >= 0$ of synthetic control runs $Delta_"ctrl"$, duplicate ingests $Delta_"dup"$, or operator cancellations $Delta_"cancel"$ leaves $hat(R)_"op"(F)$ strictly invariant.
]

#proof[
  The SMT model computes the rate from operational successes and failures while control, duplicate, and canceled counts change. The operational inputs remain fixed, so the solver finds no counterexample. Calibration service specs are required to show the application applies this filter.
]

= Quota Safety & Bounded Starvation Under 1-Item WIP

Consider the decoupled `media_publish` lane with daily YouTube API budget $B = 10,000$ units, publish cost $c_"pub" = 501$ units, per-cycle capacity $M = floor(B / c_"pub") = 19$, strict 1-item WIP concurrency, pre-flight quota guard $Q_"rem" >= c_"pub"$, and round-robin priority ring $P = (p_1, dots, p_m)$ with intra-playlist FIFO ordering.

#theorem("Theorem 4 (Quota Safety and Bounded Starvation)")[
  (1) *Safety*: No publish upload starts when $Q_"rem" < c_"pub"$, and $Q_"rem"$ never underflows below $0$ from concurrent over-commit.
  (2) *Liveness*: Any editorial-cleared, enriched asset at FIFO depth $d >= 1$ across $k <= m$ non-empty playlists is guaranteed publication within at most $D(k, d) <= ceil((k dot d) / M)$ quota cycles.
]

#proof[
  (1) Under WIP $= 1$, at most one publish job evaluates `YoutubeQuotaService.can_afford?(:publish)` at any time, eliminating TOCTOU races; when $Q_"rem" < c_"pub"$, `quota_gate` defers the asset to `quota_hold` (`enriched`), preserving $Q_"rem" >= 0$.
  (2) Each complete rotation of the round-robin ring across $k$ non-empty playlists advances every playlist's FIFO head by $1$ in at most $k$ dispatches. An asset at depth $d$ therefore dispatches after at most $k dot d$ publishes. Dividing by per-cycle capacity $M$ yields the upper bound $ceil((k dot d) / M)$ cycles.
]

= Conditional Cartographic Identity

Let $Phi: cal(F) -> cal(D)$ be the pure deterministic compiler `PanoramicD2Renderer.render` and let $cal(C)_"CI"$ be the CI freshness gate (`bin/mp diagrams check`) asserting $D_"repo"(F) = Phi(F)$.

#theorem("Theorem 5 (Conditional Cartographic Identity)")[
  Assuming renderer injectivity and exact CI freshness equality, a checked diagram identifies the same runtime and documented contract.
]

#proof[
  The SMT obligation assumes injectivity and checked freshness equalities. It does not prove renderer injectivity or visual node completeness. `bin/mp diagrams check` and renderer specs compare generated artifacts with current YAML.
]

= Discovered Surface Mapping

#theorem("Theorem 6 (Discovered Surface Mapping)")[
  The generated `05_panoramic_surface_mapping.smt2` has no unmapped discovered Rails job, mutating route, GraphQL mutation, or MCP write tool.
]

#proof[
  The generator discovers those surfaces from the running Rails application, resolves each against `PanoramicFlowPillar::FLOW_CATALOG`, and encodes the mapping booleans in SMT. An unmapped entrypoint makes the violation query satisfiable. The certificate records source and model hashes. Other declared CLI, schedule, subprocess, and file-drop surfaces are visible in the runtime matrix; a catalog declaration alone is not execution evidence.
]
