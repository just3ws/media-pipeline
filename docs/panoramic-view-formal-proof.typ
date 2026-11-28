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
    Formal Proofs of Causal Recoverability, Observability Completeness, SLI Purity, Quota Liveness, and Zero Cartographic Drift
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
  #text(weight: "bold")[Abstract.] Panoramic View is a deterministic system-cartography and runtime-verification methodology for sovereign, multi-lane pipelines. By binding a declarative workflow contract to durable causal observations, explicit off-ramp absence proofs, isolated calibration cohorts, and CI-verified diagram compilation, Panoramic View turns operational architecture into a falsifiable formal system. We state the model and prove five core invariants implemented in `media-pipeline`.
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

#theorem("Theorem 2 (Observability Completeness)")[
  In a decision-total contract $F$ where empty scheduler evaluations emit an explicit `NOOP` absence proof (`round_robin_noop`) and unavailable telemetry reads return a distinguished sentinel $bot_"unavail" in.not NN$, every admitted run $r$ either remains active at a known checkpoint $c_t$ or terminates in a unique explicit class $T(F) = {"processed", "duplicate", "review_hold", "quota_hold", "round_robin_noop", "canceled", "interrupted", "failed"}$, and evidence of absence ($0$ with valid read) is strictly disjoint from absence of evidence ($bot_"unavail"$).
]

#proof[
  In `media-publication.v3.yml`, every gateway (`content_identity`, `title_review`, `round_robin_gate`, `quota_gate`) defines exhaustive `exit:` and `error:` branches, and global lifecycle interrupts (`operator_cancel`, `worker_interrupt`) map to explicit terminal nodes. Guarded AASM persistence ensures no run exits an active state without writing either a successor checkpoint or a terminal node in $T(F)$. For calibration reads $cal(Q)(r) in NN union {bot_"unavail"}$, the disjointness $bot_"unavail" in.not NN$ separates verified empty queues (`NOOP`) from failed or unauthorized queries.
]

= SLI Denominator Purity & Non-Contamination

Partition all runs $cal(R)(F) = cal(R)_"op" union.sq cal(R)_"ctrl"$ into operational and synthetic control (`panoramic-view-tracer`) cohorts. Partition $cal(R)_"op"$ into completed ($cal(R)_"ok"$), genuine failures ($cal(R)_"fail"$), and non-failure exclusions ($cal(R)_"excl"$: duplicates, operator cancellations, worker interrupts, active runs). Define the operational completion rate:
$ hat(R)_"op"(F) = (|cal(R)_"ok"|) / (|cal(R)_"ok"| + |cal(R)_"fail"|) $

#theorem("Theorem 3 (SLI Denominator Purity)")[
  Adding any number $m >= 0$ of synthetic control runs $Delta_"ctrl"$, duplicate ingests $Delta_"dup"$, or operator cancellations $Delta_"cancel"$ leaves $hat(R)_"op"(F)$ strictly invariant.
]

#proof[
  By cohort isolation, $Delta_"ctrl" inter cal(R)_"op" = emptyset$. By terminal classification, $Delta_"dup" union Delta_"cancel" subset.eq cal(R)_"excl"$, which is disjoint from both $cal(R)_"ok"$ and $cal(R)_"fail"$. Consequently neither numerator nor denominator changes.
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

= Zero Cartographic Drift (Contract-Diagram Bijection)

Let $Phi: cal(F) -> cal(D)$ be the pure deterministic compiler `PanoramicD2Renderer.render` and let $cal(C)_"CI"$ be the CI freshness gate (`bin/mp diagrams check`) asserting $D_"repo"(F) = Phi(F)$.

#theorem("Theorem 5 (Zero Cartographic Drift)")[
  On every commit passing $cal(C)_"CI"$, the published topology diagram $D_"repo"(F)$ is structurally isomorphic to the runtime flow contract $F$.
]

#proof[
  `PanoramicD2Renderer#to_d2` iterates deterministically over `stages`, `nodes`, and `flows` with zero non-deterministic inputs. Distinct flow contracts produce distinct D2 outputs. Because $cal(C)_"CI"$ enforces exact equality $D_"repo"(F) = Phi(F)$, any unreflected contract change fails CI, making silent architectural drift impossible on passing builds.
]
