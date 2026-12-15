; Theorem 04: Trace-to-Model Behavioral Conformance (E_spec symmetric diff E_obs = empty)
; Source: app/models/media_asset.rb:77-139 vs Runtime Trace Collector
; Expected verdict: unsat (delta = 0)
(set-logic QF_LIA)
; Edge 0: blocked->enriching
(declare-const spec_0 Bool)
(declare-const obs_0 Bool)
(assert (= spec_0 true))
(assert (= obs_0 true))
; Edge 1: blocked->hydrating
(declare-const spec_1 Bool)
(declare-const obs_1 Bool)
(assert (= spec_1 true))
(assert (= obs_1 true))
; Edge 2: blocked->pending
(declare-const spec_2 Bool)
(declare-const obs_2 Bool)
(assert (= spec_2 true))
(assert (= obs_2 true))
; Edge 3: blocked->processing
(declare-const spec_3 Bool)
(declare-const obs_3 Bool)
(assert (= spec_3 true))
(assert (= obs_3 true))
; Edge 4: blocked->publishing
(declare-const spec_4 Bool)
(declare-const obs_4 Bool)
(assert (= spec_4 true))
(assert (= obs_4 true))
; Edge 5: enriched->publishing
(declare-const spec_5 Bool)
(declare-const obs_5 Bool)
(assert (= spec_5 true))
(assert (= obs_5 true))
; Edge 6: enriching->enriched
(declare-const spec_6 Bool)
(declare-const obs_6 Bool)
(assert (= spec_6 true))
(assert (= obs_6 true))
; Edge 7: enriching->failed
(declare-const spec_7 Bool)
(declare-const obs_7 Bool)
(assert (= spec_7 true))
(assert (= obs_7 true))
; Edge 8: failed->enriching
(declare-const spec_8 Bool)
(declare-const obs_8 Bool)
(assert (= spec_8 true))
(assert (= obs_8 true))
; Edge 9: failed->hydrating
(declare-const spec_9 Bool)
(declare-const obs_9 Bool)
(assert (= spec_9 true))
(assert (= obs_9 true))
; Edge 10: failed->pending
(declare-const spec_10 Bool)
(declare-const obs_10 Bool)
(assert (= spec_10 true))
(assert (= obs_10 true))
; Edge 11: failed->processing
(declare-const spec_11 Bool)
(declare-const obs_11 Bool)
(assert (= spec_11 true))
(assert (= obs_11 true))
; Edge 12: failed->publishing
(declare-const spec_12 Bool)
(declare-const obs_12 Bool)
(assert (= spec_12 true))
(assert (= obs_12 true))
; Edge 13: hydrating->pending
(declare-const spec_13 Bool)
(declare-const obs_13 Bool)
(assert (= spec_13 true))
(assert (= obs_13 true))
; Edge 14: pending->enriching
(declare-const spec_14 Bool)
(declare-const obs_14 Bool)
(assert (= spec_14 true))
(assert (= obs_14 true))
; Edge 15: pending->failed
(declare-const spec_15 Bool)
(declare-const obs_15 Bool)
(assert (= spec_15 true))
(assert (= obs_15 true))
; Edge 16: pending->hydrating
(declare-const spec_16 Bool)
(declare-const obs_16 Bool)
(assert (= spec_16 true))
(assert (= obs_16 true))
; Edge 17: pending->processing
(declare-const spec_17 Bool)
(declare-const obs_17 Bool)
(assert (= spec_17 true))
(assert (= obs_17 true))
; Edge 18: processing->blocked
(declare-const spec_18 Bool)
(declare-const obs_18 Bool)
(assert (= spec_18 true))
(assert (= obs_18 true))
; Edge 19: processing->enriched
(declare-const spec_19 Bool)
(declare-const obs_19 Bool)
(assert (= spec_19 true))
(assert (= obs_19 true))
; Edge 20: processing->failed
(declare-const spec_20 Bool)
(declare-const obs_20 Bool)
(assert (= spec_20 true))
(assert (= obs_20 true))
; Edge 21: processing->processed
(declare-const spec_21 Bool)
(declare-const obs_21 Bool)
(assert (= spec_21 true))
(assert (= obs_21 true))
; Edge 22: processing->uploaded
(declare-const spec_22 Bool)
(declare-const obs_22 Bool)
(assert (= spec_22 true))
(assert (= obs_22 true))
; Edge 23: publishing->blocked
(declare-const spec_23 Bool)
(declare-const obs_23 Bool)
(assert (= spec_23 true))
(assert (= obs_23 true))
; Edge 24: publishing->enriched
(declare-const spec_24 Bool)
(declare-const obs_24 Bool)
(assert (= spec_24 true))
(assert (= obs_24 true))
; Edge 25: publishing->failed
(declare-const spec_25 Bool)
(declare-const obs_25 Bool)
(assert (= spec_25 true))
(assert (= obs_25 true))
; Edge 26: publishing->processed
(declare-const spec_26 Bool)
(declare-const obs_26 Bool)
(assert (= spec_26 true))
(assert (= obs_26 true))
; Edge 27: publishing->uploaded
(declare-const spec_27 Bool)
(declare-const obs_27 Bool)
(assert (= spec_27 true))
(assert (= obs_27 true))
; Edge 28: staged->hydrating
(declare-const spec_28 Bool)
(declare-const obs_28 Bool)
(assert (= spec_28 true))
(assert (= obs_28 true))
; Edge 29: staged->pending
(declare-const spec_29 Bool)
(declare-const obs_29 Bool)
(assert (= spec_29 true))
(assert (= obs_29 true))
; Edge 30: uploaded->failed
(declare-const spec_30 Bool)
(declare-const obs_30 Bool)
(assert (= spec_30 true))
(assert (= obs_30 true))
; Edge 31: uploaded->processed
(declare-const spec_31 Bool)
(declare-const obs_31 Bool)
(assert (= spec_31 true))
(assert (= obs_31 true))
(assert (or (xor spec_0 obs_0) (xor spec_1 obs_1) (xor spec_2 obs_2) (xor spec_3 obs_3) (xor spec_4 obs_4) (xor spec_5 obs_5) (xor spec_6 obs_6) (xor spec_7 obs_7) (xor spec_8 obs_8) (xor spec_9 obs_9) (xor spec_10 obs_10) (xor spec_11 obs_11) (xor spec_12 obs_12) (xor spec_13 obs_13) (xor spec_14 obs_14) (xor spec_15 obs_15) (xor spec_16 obs_16) (xor spec_17 obs_17) (xor spec_18 obs_18) (xor spec_19 obs_19) (xor spec_20 obs_20) (xor spec_21 obs_21) (xor spec_22 obs_22) (xor spec_23 obs_23) (xor spec_24 obs_24) (xor spec_25 obs_25) (xor spec_26 obs_26) (xor spec_27 obs_27) (xor spec_28 obs_28) (xor spec_29 obs_29) (xor spec_30 obs_30) (xor spec_31 obs_31)))
(check-sat)
