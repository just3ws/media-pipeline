; Theorem 03: CLI & Strong Parameters Mutex Satisfiability
; Source: bin/mp-reconcile:16-17, bin/mp-duplicates:18-19, app/controllers/media_assets_controller.rb:468-493
; Expected verdict: unsat (forbidden flag combinations cannot pass validation)
(set-logic QF_LIA)
(declare-const flag_video_id Bool)
(declare-const flag_confirm_no_video Bool)
(declare-const flag_level_hash Bool)
(declare-const flag_max_bytes_present Bool)
(declare-const reconcile_valid Bool)
(declare-const duplicates_valid Bool)
(assert (= reconcile_valid (xor flag_video_id flag_confirm_no_video)))
(assert (= duplicates_valid (=> flag_level_hash flag_max_bytes_present)))
; Violation query: can mutually exclusive reconcile flags both be true and valid,
; or can --level hash pass without --max-bytes?
(assert (or
  (and flag_video_id flag_confirm_no_video reconcile_valid)
  (and flag_level_hash (not flag_max_bytes_present) duplicates_valid)))
(check-sat)
