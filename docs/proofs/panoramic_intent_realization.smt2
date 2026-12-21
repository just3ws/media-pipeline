; Panoramic View conceptual contract: process identity, paired boundaries,
; terminal evidence, business-metric mapping, and privacy-safe cardinality.
; Run with: z3 docs/proofs/panoramic_intent_realization.smt2
; Expected results: sat, then seven unsat counterexample queries.

(set-logic ALL)

; Versioned business and implementation identities.
(declare-const objective_id String)
(declare-const process_id String)
(declare-const process_version String)
(declare-const decision_id String)
(declare-const codepoint_id String)
(declare-const ingress_boundary_id String)
(declare-const egress_boundary_id String)
(declare-const ingress_boundary_role String)
(declare-const egress_boundary_role String)
(declare-const intent_id String)
(declare-const policy_version String)
(declare-const metric_definition_id String)
(declare-const source_revision String)
(declare-const source_file String)
(declare-const source_line Int)
(declare-fun source_revision_for (String) String)
(declare-fun source_file_for (String) String)
(declare-fun source_line_for (String) Int)

; One process execution and its ingress / process-local egress.
(declare-const journey_id String)
(declare-const run_id String)
(declare-const ingress_observation_id String)
(declare-const egress_observation_id String)
(declare-const ingress_process_id String)
(declare-const egress_process_id String)
(declare-const ingress_journey_id String)
(declare-const egress_journey_id String)
(declare-const ingress_run_id String)
(declare-const egress_run_id String)
(declare-const ingress_codepoint_id String)
(declare-const egress_codepoint_id String)
(declare-const ingress_time Int)
(declare-const egress_time Int)
(declare-const run_closed Bool)
(declare-const egress_present Bool)
(declare-const terminal_outcome String)
(declare-const terminal_error_id String)
(declare-const error_present Bool)
(declare-const error_process_id String)
(declare-const error_journey_id String)
(declare-const error_run_id String)
(declare-const error_codepoint_id String)

; Declared dependencies and evidence of their application/verification.
(declare-fun required_dependency (String) Bool)
(declare-fun verified_dependency (String) Bool)
(define-fun all_required_dependencies_verified () Bool
  (forall ((d String))
    (=> (required_dependency d) (verified_dependency d))))
(declare-const business_success Bool)

; Business metric is bound to objective, process, semantic code points, and time.
(declare-const metric_objective_id String)
(declare-const metric_process_id String)
(declare-const metric_start_codepoint_id String)
(declare-const metric_stop_codepoint_id String)
(declare-const metric_start_boundary_id String)
(declare-const metric_stop_boundary_id String)
(declare-const metric_start_time Int)
(declare-const metric_stop_time Int)
(declare-const realization_duration_ms Int)
(declare-const realization_duration_known Bool)
(declare-const metric_contains_actor_id Bool)

; Base identity and source map constraints.
(assert (> (str.len objective_id) 0))
(assert (> (str.len process_id) 0))
(assert (> (str.len process_version) 0))
(assert (> (str.len decision_id) 0))
(assert (> (str.len codepoint_id) 0))
(assert (> (str.len ingress_boundary_id) 0))
(assert (> (str.len egress_boundary_id) 0))
(assert (= ingress_boundary_role "ingress"))
(assert (= egress_boundary_role "egress"))
(assert (> (str.len intent_id) 0))
(assert (> (str.len policy_version) 0))
(assert (> (str.len metric_definition_id) 0))
(assert (> (str.len source_revision) 0))
(assert (> (str.len source_file) 0))
(assert (> source_line 0))
(assert (> (str.len (source_revision_for ingress_codepoint_id)) 0))
(assert (> (str.len (source_file_for ingress_codepoint_id)) 0))
(assert (> (source_line_for ingress_codepoint_id) 0))
(assert (> (str.len (source_revision_for egress_codepoint_id)) 0))
(assert (> (str.len (source_file_for egress_codepoint_id)) 0))
(assert (> (source_line_for egress_codepoint_id) 0))
(assert (> (str.len journey_id) 0))
(assert (> (str.len run_id) 0))
(assert (> (str.len ingress_observation_id) 0))
(assert (> (str.len ingress_codepoint_id) 0))

; An observed run has one ingress. Closed runs have exactly one process-local
; egress; active runs have none. An error occurrence is not itself egress.
(assert (= ingress_process_id process_id))
(assert (= ingress_journey_id journey_id))
(assert (= ingress_run_id run_id))
(assert (= (not run_closed) (not egress_present)))
(assert (=> egress_present (= egress_process_id process_id)))
(assert (=> egress_present (= egress_journey_id journey_id)))
(assert (=> egress_present (= egress_run_id run_id)))
(assert (=> egress_present (> (str.len egress_observation_id) 0)))
(assert (=> egress_present (>= egress_time ingress_time)))
(assert (=> error_present
            (and (= error_process_id process_id)
                 (= error_journey_id journey_id)
                 (= error_run_id run_id)
                 (> (str.len terminal_error_id) 0)
                 (> (str.len error_codepoint_id) 0)
                 (> (str.len (source_revision_for error_codepoint_id)) 0)
                 (> (str.len (source_file_for error_codepoint_id)) 0)
                 (> (source_line_for error_codepoint_id) 0))))
(assert (=> (= terminal_outcome "failed")
            (and run_closed egress_present error_present
                 (> (str.len terminal_error_id) 0))))

; Success means every declared required dependency is verified for the
; applicable intent/state version; acceptance or dispatch alone is insufficient.
(assert (= business_success (= terminal_outcome "succeeded")))
(assert (=> business_success
            (and run_closed egress_present
                 all_required_dependencies_verified)))

; Metric semantics are anchored to stable semantic code points. The exact line
; is revision-bound metadata, not the stable business identity.
(assert (= metric_objective_id objective_id))
(assert (= metric_process_id process_id))
(assert (= metric_start_codepoint_id ingress_codepoint_id))
(assert (= metric_start_boundary_id ingress_boundary_id))
(assert (=> egress_present (= metric_stop_codepoint_id egress_codepoint_id)))
(assert (=> egress_present (= metric_stop_boundary_id egress_boundary_id)))
(assert (= metric_start_time ingress_time))
(assert (=> realization_duration_known
            (and business_success egress_present
                 (= metric_stop_time egress_time)
                 (= realization_duration_ms (- metric_stop_time metric_start_time))
                 (>= realization_duration_ms 0))))
(assert (not metric_contains_actor_id))

; A satisfying interpretation of the conceptual contract exists.
(check-sat)

; Proof obligation 1: egress cannot point to another process/run/journey.
(push)
(assert egress_present)
(assert (not (= egress_run_id run_id)))
(check-sat)
(pop)

; Proof obligation 2: declared success cannot precede required verification.
(push)
(assert business_success)
(assert (exists ((d String))
  (and (required_dependency d) (not (verified_dependency d)))))
(check-sat)
(pop)

; Proof obligation 3: a known realization duration must equal the anchored interval.
(push)
(assert realization_duration_known)
(assert (not (= realization_duration_ms (- egress_time ingress_time))))
(check-sat)
(pop)

; Proof obligation 4: direct actor identity cannot be a metric label.
(push)
(assert metric_contains_actor_id)
(check-sat)
(pop)

; Proof obligation 5: a closed run cannot omit its process-local egress.
(push)
(assert run_closed)
(assert (not egress_present))
(check-sat)
(pop)

; Proof obligation 6: an egress cannot precede the corresponding ingress.
(push)
(assert egress_present)
(assert (< egress_time ingress_time))
(check-sat)
(pop)

; Proof obligation 7: the metric stop boundary must be the paired process egress.
(push)
(assert egress_present)
(assert (not (= metric_stop_boundary_id egress_boundary_id)))
(check-sat)
(pop)
