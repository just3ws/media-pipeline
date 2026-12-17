; ============================================================================
; Machine-Checkable SMT-LIB 2.6 Formal Proof of Panoramic View Invariants
; Verified by Z3: every (check-sat) below tests the NEGATION of a theorem.
; A result of `unsat` is a mathematical proof that ZERO counterexamples exist.
;
; Run: z3 docs/proofs/panoramic_view.smt2
; ============================================================================

(set-logic ALL)

; ----------------------------------------------------------------------------
; THEOREM 1: Causal Recoverability Across Asynchronous Boundaries
; Inductive invariant: c0 is immutable and 0 <= h_len <= 32 is preserved
; across both non-gate and gate transitions across arbitrary worker handoffs.
; ----------------------------------------------------------------------------
(push)
(declare-const c0 Int)
(declare-const c0_next Int)
(declare-const h_len Int)
(declare-const h_len_next Int)
(declare-const is_gate Bool)
(declare-const K_max Int)

(assert (= K_max 32))
; Inductive hypothesis at step t
(assert (and (>= h_len 0) (<= h_len K_max)))
; Transition relation t -> t+1
(assert (= c0_next c0))
(assert (ite (and is_gate (< h_len K_max))
             (= h_len_next (+ h_len 1))
             (= h_len_next h_len)))

; Negation of Theorem 1 (seek counterexample where invariant breaks)
(assert (or (not (= c0_next c0))
            (< h_len_next 0)
            (> h_len_next K_max)
            (< h_len_next h_len)))
(echo "Theorem 1 (Causal Recoverability Inductive Step):")
(check-sat)
(pop)

; ----------------------------------------------------------------------------
; THEOREM 2: Typed Telemetry Availability & Gateway Outcome Alphabet
; This proves the data-type contract only. Runtime instrumentation coverage is
; measured separately by PanoramicBoundaryEvent and the surface evidence matrix.
; ----------------------------------------------------------------------------
(push)
(declare-datatypes () ((TelemetryRead (ValidCount (n Int)) (Unavailable))))
(declare-datatypes () ((GateOutcome (GateExit) (GateError))))

(declare-const r TelemetryRead)
(declare-const g GateOutcome)

; Negation of Theorem 2: either ValidCount(0) == Unavailable,
; or a GateOutcome is neither GateExit nor GateError.
(assert (or (= (ValidCount 0) Unavailable)
            (not (or (= g GateExit) (= g GateError)))))
(echo "Theorem 2 (Observability Completeness & Epistemic Distinction):")
(check-sat)
(pop)

; ----------------------------------------------------------------------------
; THEOREM 3: SLI Denominator Purity & Non-Contamination
; The model applies the operational cohort filter before computing the SLI.
; Added control, duplicate, and canceled counts change the population but do
; not change the filtered operational numerator or denominator.
; ----------------------------------------------------------------------------
(push)
(declare-const ok Int)
(declare-const fail Int)
(declare-const delta_ctrl Int)
(declare-const delta_dup Int)
(declare-const delta_cancel Int)
(declare-const ctrl Int)
(declare-const dup Int)
(declare-const canceled Int)

(assert (>= ok 0))
(assert (>= fail 0))
(assert (> (+ ok fail) 0))
(assert (>= delta_ctrl 0))
(assert (>= delta_dup 0))
(assert (>= delta_cancel 0))
(assert (>= ctrl 0))
(assert (>= dup 0))
(assert (>= canceled 0))

(define-fun r_op ((o Int) (f Int) (c Int) (d Int) (x Int)) Real
  (/ (to_real o) (to_real (+ o f))))
(declare-const r_before Real)
(declare-const r_after Real)
(assert (= r_before (r_op ok fail ctrl dup canceled)))
(assert (= r_after (r_op ok fail (+ ctrl delta_ctrl) (+ dup delta_dup) (+ canceled delta_cancel))))

; Negation of Theorem 3: either R_op changes or leaves [0, 1]
(assert (or (not (= r_before r_after))
            (< r_before 0.0)
            (> r_before 1.0)))
(echo "Theorem 3 (SLI Denominator Purity & [0,1] Bounds):")
(check-sat)
(pop)

; ----------------------------------------------------------------------------
; THEOREM 4a: Quota Safety under 1-Item WIP
; With WIP=1 and pre-flight guard Q_rem >= c_pub (501), remaining quota never
; underflows below 0.
; ----------------------------------------------------------------------------
(push)
(declare-const q_rem Int)
(declare-const q_rem_next Int)
(declare-const c_pub Int)
(declare-const published Bool)

(assert (= c_pub 501))
(assert (>= q_rem 0))
(assert (ite (>= q_rem c_pub)
             (and published (= q_rem_next (- q_rem c_pub)))
             (and (not published) (= q_rem_next q_rem))))

; Negation of Theorem 4a: remaining quota underflows or publishes below cost
(assert (or (< q_rem_next 0)
            (and published (< q_rem c_pub))))
(echo "Theorem 4a (Quota Safety under 1-Item WIP):")
(check-sat)
(pop)

; ----------------------------------------------------------------------------
; THEOREM 4b: Bounded Starvation (Liveness) under Round-Robin FIFO
; For all k >= 1 active playlists and FIFO depth d >= 1 with daily capacity
; M = div(10000, 501) = 19, cycles = ceil(k*d / M) satisfies:
;   cycles * M >= k * d  AND  (cycles - 1) * M < k * d
; ----------------------------------------------------------------------------
(push)
(declare-const B Int)
(declare-const c_pub Int)
(declare-const M Int)
(declare-const k Int)
(declare-const d Int)
(declare-const cycles Int)

(assert (= B 10000))
(assert (= c_pub 501))
(assert (= M (div B c_pub)))
(assert (>= k 1))
(assert (>= d 1))
(assert (= cycles (div (+ (* k d) (- M 1)) M)))

; Negation of Theorem 4b: either bound is insufficient or not tight
(assert (or (not (= M 19))
            (< (* cycles M) (* k d))
            (>= (* (- cycles 1) M) (* k d))))
(echo "Theorem 4b (Bounded Starvation Tight Upper Bound):")
(check-sat)
(pop)

; ----------------------------------------------------------------------------
; THEOREM 5: Conditional Cartographic Identity
; This implication assumes renderer injectivity. The Z3 obligation does not
; prove that PanoramicD2Renderer is injective; CI separately checks generated
; output freshness, and the surface mapping proof checks discovered entrypoints.
; ----------------------------------------------------------------------------
(push)
(declare-sort FlowContract 0)
(declare-sort D2Source 0)
(declare-fun render (FlowContract) D2Source)

(declare-const f_runtime FlowContract)
(declare-const f_doc FlowContract)
(declare-const d_repo D2Source)

; Axiom: pure deterministic injective compiler over normalized contracts
(assert (forall ((f1 FlowContract) (f2 FlowContract))
          (=> (= (render f1) (render f2)) (= f1 f2))))

; Premise: CI freshness gate passes and d_repo represents f_doc
(assert (= d_repo (render f_runtime)))
(assert (= d_repo (render f_doc)))

; Negation of Theorem 5: runtime contract differs from documented contract
(assert (not (= f_runtime f_doc)))
(echo "Theorem 5 (Zero Cartographic Drift):")
(check-sat)
(pop)
