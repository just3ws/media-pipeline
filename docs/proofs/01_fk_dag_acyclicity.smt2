; Theorem 01: PostgreSQL Foreign-Key Graph Strict Acyclicity (DAG)
; Generated from live primary + queue schemas (db/schema.rb, db/queue_schema.rb)
; Expected verdict: sat (model yields valid topological deletion order)
(set-logic QF_LIA)
(declare-const rank_editorial_reviews Int)
(assert (>= rank_editorial_reviews 0))
(declare-const rank_media_asset_chunks Int)
(assert (>= rank_media_asset_chunks 0))
(declare-const rank_media_asset_events Int)
(assert (>= rank_media_asset_events 0))
(declare-const rank_media_asset_versions Int)
(assert (>= rank_media_asset_versions 0))
(declare-const rank_media_assets Int)
(assert (>= rank_media_assets 0))
(declare-const rank_media_targets Int)
(assert (>= rank_media_targets 0))
(declare-const rank_panoramic_boundary_events Int)
(assert (>= rank_panoramic_boundary_events 0))
(declare-const rank_panoramic_observations Int)
(assert (>= rank_panoramic_observations 0))
(declare-const rank_panoramic_runs Int)
(assert (>= rank_panoramic_runs 0))
(declare-const rank_pipeline_error_occurrences Int)
(assert (>= rank_pipeline_error_occurrences 0))
(declare-const rank_pipeline_errors Int)
(assert (>= rank_pipeline_errors 0))
(declare-const rank_solid_queue_batch_executions Int)
(assert (>= rank_solid_queue_batch_executions 0))
(declare-const rank_solid_queue_batches Int)
(assert (>= rank_solid_queue_batches 0))
(declare-const rank_solid_queue_blocked_executions Int)
(assert (>= rank_solid_queue_blocked_executions 0))
(declare-const rank_solid_queue_claimed_executions Int)
(assert (>= rank_solid_queue_claimed_executions 0))
(declare-const rank_solid_queue_failed_executions Int)
(assert (>= rank_solid_queue_failed_executions 0))
(declare-const rank_solid_queue_jobs Int)
(assert (>= rank_solid_queue_jobs 0))
(declare-const rank_solid_queue_ready_executions Int)
(assert (>= rank_solid_queue_ready_executions 0))
(declare-const rank_solid_queue_recurring_executions Int)
(assert (>= rank_solid_queue_recurring_executions 0))
(declare-const rank_solid_queue_scheduled_executions Int)
(assert (>= rank_solid_queue_scheduled_executions 0))
(declare-const rank_transcription_jobs Int)
(assert (>= rank_transcription_jobs 0))
(declare-const rank_youtube_playlists Int)
(assert (>= rank_youtube_playlists 0))
(declare-const rank_youtube_video_snapshots Int)
(assert (>= rank_youtube_video_snapshots 0))
(declare-const rank_youtube_videos Int)
(assert (>= rank_youtube_videos 0))
(assert (< rank_editorial_reviews rank_media_assets)) ; editorial_reviews -> media_assets
(assert (< rank_media_asset_chunks rank_media_assets)) ; media_asset_chunks -> media_assets
(assert (< rank_media_asset_events rank_media_assets)) ; media_asset_events -> media_assets
(assert (< rank_media_asset_versions rank_media_assets)) ; media_asset_versions -> media_assets
(assert (< rank_media_assets rank_media_targets)) ; media_assets -> media_targets
(assert (< rank_panoramic_boundary_events rank_panoramic_runs)) ; panoramic_boundary_events -> panoramic_runs
(assert (< rank_panoramic_observations rank_media_asset_events)) ; panoramic_observations -> media_asset_events
(assert (< rank_panoramic_observations rank_panoramic_runs)) ; panoramic_observations -> panoramic_runs
(assert (< rank_panoramic_runs rank_media_assets)) ; panoramic_runs -> media_assets
(assert (< rank_panoramic_runs rank_transcription_jobs)) ; panoramic_runs -> transcription_jobs
(assert (< rank_pipeline_error_occurrences rank_media_assets)) ; pipeline_error_occurrences -> media_assets
(assert (< rank_pipeline_error_occurrences rank_panoramic_runs)) ; pipeline_error_occurrences -> panoramic_runs
(assert (< rank_pipeline_error_occurrences rank_pipeline_errors)) ; pipeline_error_occurrences -> pipeline_errors
(assert (< rank_solid_queue_batch_executions rank_solid_queue_batches)) ; solid_queue_batch_executions -> solid_queue_batches
(assert (< rank_solid_queue_batch_executions rank_solid_queue_jobs)) ; solid_queue_batch_executions -> solid_queue_jobs
(assert (< rank_solid_queue_blocked_executions rank_solid_queue_jobs)) ; solid_queue_blocked_executions -> solid_queue_jobs
(assert (< rank_solid_queue_claimed_executions rank_solid_queue_jobs)) ; solid_queue_claimed_executions -> solid_queue_jobs
(assert (< rank_solid_queue_failed_executions rank_solid_queue_jobs)) ; solid_queue_failed_executions -> solid_queue_jobs
(assert (< rank_solid_queue_ready_executions rank_solid_queue_jobs)) ; solid_queue_ready_executions -> solid_queue_jobs
(assert (< rank_solid_queue_recurring_executions rank_solid_queue_jobs)) ; solid_queue_recurring_executions -> solid_queue_jobs
(assert (< rank_solid_queue_scheduled_executions rank_solid_queue_jobs)) ; solid_queue_scheduled_executions -> solid_queue_jobs
(assert (< rank_youtube_playlists rank_media_targets)) ; youtube_playlists -> media_targets
(assert (< rank_youtube_video_snapshots rank_youtube_videos)) ; youtube_video_snapshots -> youtube_videos
(assert (< rank_youtube_videos rank_media_assets)) ; youtube_videos -> media_assets
(check-sat)
(get-model)
