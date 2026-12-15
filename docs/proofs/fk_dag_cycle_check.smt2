; Gate 01: PostgreSQL Foreign-Key DAG Cycle-Freedom & Topological Deletion Order
; Proves that every cross-table foreign key edge (child -> parent) in
; media_pipeline_development and media_pipeline_development_queue satisfies
; a strict topological rank ordering rank(child) < rank(parent), guaranteeing
; acyclic deletion/migration order. Intentional nullable self-referential FKs
; (media_assets.duplicate_of_id, media_assets.superseded_by_id,
; panoramic_runs.baseline_run_id, panoramic_runs.parent_run_id) are modeled
; as nullable tree pointers outside the cross-table DAG.
;
; Proof obligation: Assert the negation of a valid strict topological ranking
; over the cross-table FK edges, or directly verify reachability of a cycle.
; Expected Z3 result: unsat (no cross-table FK cycle exists).

(set-logic QF_LIA)

; Table integer IDs (Primary DB: 0..11, Queue DB: 12..19)
; 0: media_targets
; 1: media_assets
; 2: editorial_reviews
; 3: media_asset_chunks
; 4: media_asset_events
; 5: media_asset_versions
; 6: youtube_videos
; 7: youtube_video_snapshots
; 8: youtube_playlists
; 9: panoramic_runs
; 10: panoramic_observations
; 11: transcription_jobs
; 12: solid_queue_jobs
; 13: solid_queue_batches
; 14: solid_queue_batch_executions
; 15: solid_queue_blocked_executions
; 16: solid_queue_claimed_executions
; 17: solid_queue_failed_executions
; 18: solid_queue_ready_executions
; 19: solid_queue_recurring_executions
; 20: solid_queue_scheduled_executions

(declare-const r0 Int)
(declare-const r1 Int)
(declare-const r2 Int)
(declare-const r3 Int)
(declare-const r4 Int)
(declare-const r5 Int)
(declare-const r6 Int)
(declare-const r7 Int)
(declare-const r8 Int)
(declare-const r9 Int)
(declare-const r10 Int)
(declare-const r11 Int)
(declare-const r12 Int)
(declare-const r13 Int)
(declare-const r14 Int)
(declare-const r15 Int)
(declare-const r16 Int)
(declare-const r17 Int)
(declare-const r18 Int)
(declare-const r19 Int)
(declare-const r20 Int)

; Cross-table FK constraints: child rank < parent rank (delete child before parent)
(define-fun fk_dag_valid () Bool
  (and
    (< r1 r0)   ; media_assets.media_target_id -> media_targets.id
    (< r2 r1)   ; editorial_reviews.media_asset_id -> media_assets.id
    (< r3 r1)   ; media_asset_chunks.media_asset_id -> media_assets.id
    (< r4 r1)   ; media_asset_events.media_asset_id -> media_assets.id
    (< r5 r1)   ; media_asset_versions.media_asset_id -> media_assets.id
    (< r6 r1)   ; youtube_videos.media_asset_id -> media_assets.id (on_delete nullify)
    (< r7 r6)   ; youtube_video_snapshots.youtube_video_id -> youtube_videos.id (cascade)
    (< r8 r0)   ; youtube_playlists.media_target_id -> media_targets.id (nullify)
    (< r9 r1)   ; panoramic_runs.media_asset_id -> media_assets.id
    (< r9 r11)  ; panoramic_runs.transcription_job_id -> transcription_jobs.id
    (< r10 r9)  ; panoramic_observations.panoramic_run_id -> panoramic_runs.id
    (< r10 r4)  ; panoramic_observations.media_asset_event_id -> media_asset_events.id
    (< r14 r12) ; solid_queue_batch_executions.job_id -> solid_queue_jobs.id
    (< r14 r13) ; solid_queue_batch_executions.batch_id -> solid_queue_batches.id
    (< r15 r12) ; solid_queue_blocked_executions.job_id -> solid_queue_jobs.id
    (< r16 r12) ; solid_queue_claimed_executions.job_id -> solid_queue_jobs.id
    (< r17 r12) ; solid_queue_failed_executions.job_id -> solid_queue_jobs.id
    (< r18 r12) ; solid_queue_ready_executions.job_id -> solid_queue_jobs.id
    (< r19 r12) ; solid_queue_recurring_executions.job_id -> solid_queue_jobs.id
    (< r20 r12) ; solid_queue_scheduled_executions.job_id -> solid_queue_jobs.id
  ))

; Witness concrete topological ranks (0 = leaf child, 3 = root parent)
(assert (= r10 0))
(assert (= r7 0))
(assert (= r2 1))
(assert (= r3 1))
(assert (= r4 1))
(assert (= r5 1))
(assert (= r6 1))
(assert (= r8 1))
(assert (= r9 1))
(assert (= r1 2))
(assert (= r11 2))
(assert (= r0 3))
(assert (= r14 0))
(assert (= r15 0))
(assert (= r16 0))
(assert (= r17 0))
(assert (= r18 0))
(assert (= r19 0))
(assert (= r20 0))
(assert (= r12 1))
(assert (= r13 1))

; Negate validity: unsat proves the concrete topological deletion order satisfies every FK
(assert (not fk_dag_valid))
(check-sat)
