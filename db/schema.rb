# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_17_110000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_stat_statements"
  enable_extension "vector"

  create_table "ahoy_events", force: :cascade do |t|
    t.integer "visit_id"
    t.integer "user_id"
    t.string "name"
    t.text "properties"
    t.datetime "time"
    t.string "trace_id"
    t.string "span_id"
    t.index ["name", "time"], name: "index_ahoy_events_on_name_and_time"
    t.index ["trace_id"], name: "index_ahoy_events_on_trace_id"
    t.index ["user_id"], name: "index_ahoy_events_on_user_id"
    t.index ["visit_id"], name: "index_ahoy_events_on_visit_id"
  end

  create_table "ahoy_visits", force: :cascade do |t|
    t.string "visit_token"
    t.string "visitor_token"
    t.integer "user_id"
    t.string "ip"
    t.text "user_agent"
    t.text "referrer"
    t.string "referring_domain"
    t.text "landing_page"
    t.string "browser"
    t.string "os"
    t.string "device_type"
    t.string "country"
    t.string "region"
    t.string "city"
    t.float "latitude"
    t.float "longitude"
    t.string "utm_source"
    t.string "utm_medium"
    t.string "utm_term"
    t.string "utm_content"
    t.string "utm_campaign"
    t.string "app_version"
    t.string "os_version"
    t.string "platform"
    t.datetime "started_at"
    t.string "trace_id"
    t.string "span_id"
    t.index ["trace_id"], name: "index_ahoy_visits_on_trace_id"
    t.index ["user_id"], name: "index_ahoy_visits_on_user_id"
    t.index ["visit_token"], name: "index_ahoy_visits_on_visit_token", unique: true
    t.index ["visitor_token", "started_at"], name: "index_ahoy_visits_on_visitor_token_and_started_at"
  end

  create_table "daily_activity_reports", force: :cascade do |t|
    t.date "report_date", null: false
    t.datetime "window_started_at", null: false
    t.datetime "window_ended_at", null: false
    t.integer "published_count", default: 0, null: false
    t.integer "failed_count", default: 0, null: false
    t.integer "blocked_count", default: 0, null: false
    t.integer "quota_spent_units", default: 0, null: false
    t.datetime "rate_limit_hit_at"
    t.string "rate_limit_reason"
    t.string "status", default: "nominal", null: false
    t.text "summary_markdown", null: false
    t.jsonb "details", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "report_kind", default: "daily", null: false
    t.string "trigger", default: "scheduled", null: false
    t.string "title"
    t.index ["report_date"], name: "index_daily_activity_reports_on_daily_report_date", unique: true, where: "((report_kind)::text = 'daily'::text)"
    t.index ["report_kind", "window_ended_at"], name: "index_daily_activity_reports_on_kind_and_window_end"
    t.index ["status"], name: "index_daily_activity_reports_on_status"
    t.index ["window_started_at"], name: "index_daily_activity_reports_on_window_started_at"
  end

  create_table "editorial_reviews", force: :cascade do |t|
    t.bigint "media_asset_id", null: false
    t.string "decision", null: false
    t.string "recording_quality", null: false
    t.string "consent_status", null: false
    t.string "rights_status", null: false
    t.string "sensitive_content_status", null: false
    t.boolean "metadata_approved", default: false, null: false
    t.string "reviewer", null: false
    t.text "rationale", null: false
    t.datetime "reviewed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["media_asset_id"], name: "index_editorial_reviews_on_media_asset_id", unique: true
    t.check_constraint "consent_status::text = ANY (ARRAY['confirmed'::character varying, 'not_applicable'::character varying, 'needs_review'::character varying]::text[])", name: "editorial_reviews_consent_status_valid"
    t.check_constraint "decision::text = ANY (ARRAY['publish'::character varying, 'publish_short'::character varying, 'hold_for_edit'::character varying, 'private_candidate'::character varying, 'discard_candidate'::character varying]::text[])", name: "editorial_reviews_decision_valid"
    t.check_constraint "recording_quality::text = ANY (ARRAY['complete'::character varying, 'short_form'::character varying, 'incomplete'::character varying]::text[])", name: "editorial_reviews_recording_quality_valid"
    t.check_constraint "rights_status::text = ANY (ARRAY['cleared'::character varying, 'not_applicable'::character varying, 'needs_review'::character varying]::text[])", name: "editorial_reviews_rights_status_valid"
    t.check_constraint "sensitive_content_status::text = ANY (ARRAY['cleared'::character varying, 'needs_edit'::character varying, 'hold'::character varying]::text[])", name: "editorial_reviews_sensitive_status_valid"
  end

  create_table "media_asset_chunks", force: :cascade do |t|
    t.bigint "media_asset_id", null: false
    t.integer "chunk_index", null: false
    t.float "start_seconds"
    t.float "end_seconds"
    t.text "content", null: false
    t.vector "embedding", limit: 768
    t.virtual "search_vector", type: :tsvector, as: "to_tsvector('english'::regconfig, COALESCE(content, ''::text))", stored: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["embedding"], name: "index_media_asset_chunks_on_embedding", opclass: :vector_cosine_ops, using: :hnsw
    t.index ["media_asset_id", "chunk_index"], name: "index_media_asset_chunks_on_media_asset_id_and_chunk_index", unique: true
    t.index ["search_vector"], name: "index_media_asset_chunks_on_search_vector", using: :gin
  end

  create_table "media_asset_events", force: :cascade do |t|
    t.integer "media_asset_id", null: false
    t.string "event_type", null: false
    t.string "from_status"
    t.string "to_status"
    t.integer "duration_ms"
    t.json "details"
    t.datetime "created_at", null: false
    t.index ["event_type"], name: "index_media_asset_events_on_event_type"
    t.index ["media_asset_id", "created_at"], name: "index_media_asset_events_on_media_asset_id_and_created_at"
  end

  create_table "media_asset_versions", force: :cascade do |t|
    t.integer "media_asset_id", null: false
    t.string "title"
    t.text "description"
    t.json "tags"
    t.text "social_copy"
    t.text "lessons_learned"
    t.string "privacy"
    t.string "source", default: "manual_edit"
    t.datetime "created_at", null: false
    t.index ["media_asset_id", "created_at"], name: "index_media_asset_versions_on_media_asset_id_and_created_at"
  end

  create_table "media_assets", force: :cascade do |t|
    t.integer "media_target_id", null: false
    t.string "filename"
    t.string "file_path"
    t.bigint "file_size_bytes"
    t.string "status"
    t.string "title"
    t.text "description"
    t.json "tags"
    t.string "privacy"
    t.string "video_id"
    t.string "youtube_playlist_id"
    t.text "error_message"
    t.text "error_context"
    t.json "sidecar_data"
    t.text "transcript_text"
    t.text "transcript_vtt"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "social_copy"
    t.text "publication_notes"
    t.text "lessons_learned"
    t.datetime "published_at"
    t.string "original_filename"
    t.float "duration_seconds"
    t.decimal "latitude", precision: 10, scale: 6
    t.decimal "longitude", precision: 10, scale: 6
    t.float "altitude"
    t.datetime "recorded_at"
    t.json "exif_metadata"
    t.string "sync_state", default: "pending_verification"
    t.json "sync_details"
    t.vector "embedding", limit: 768
    t.boolean "evergreen", default: false, null: false
    t.text "youtube_upload_session_url"
    t.uuid "panoramic_journey_id", null: false
    t.string "content_sha256"
    t.bigint "duplicate_of_id"
    t.datetime "cancel_requested_at"
    t.string "cancel_requested_by"
    t.string "cancel_reason"
    t.boolean "editorial_review_required", default: true, null: false
    t.boolean "evergreen_candidate", default: false, null: false
    t.boolean "evergreen_requested", default: false, null: false
    t.bigint "superseded_by_id"
    t.string "superseded_reason"
    t.string "canonical_slot"
    t.jsonb "temporal_provenance", default: {}, null: false
    t.integer "origin_confidence"
    t.index ["canonical_slot"], name: "index_media_assets_on_canonical_slot"
    t.index ["content_sha256"], name: "index_media_assets_on_content_sha256", unique: true
    t.index ["duplicate_of_id"], name: "index_media_assets_on_duplicate_of_id"
    t.index ["editorial_review_required"], name: "index_media_assets_on_editorial_review_required"
    t.index ["embedding"], name: "index_media_assets_on_embedding", opclass: :vector_cosine_ops, using: :hnsw
    t.index ["evergreen"], name: "index_media_assets_on_evergreen"
    t.index ["evergreen_candidate"], name: "index_media_assets_on_evergreen_candidate"
    t.index ["evergreen_requested"], name: "index_media_assets_on_evergreen_requested"
    t.index ["latitude", "longitude"], name: "index_media_assets_on_latitude_and_longitude"
    t.index ["media_target_id"], name: "index_media_assets_on_media_target_id"
    t.index ["origin_confidence"], name: "index_media_assets_on_origin_confidence"
    t.index ["panoramic_journey_id"], name: "index_media_assets_on_panoramic_journey_id", unique: true
    t.index ["status", "updated_at"], name: "index_media_assets_on_status_and_updated_at"
    t.index ["superseded_by_id"], name: "index_media_assets_on_superseded_by_id"
    t.index ["sync_state"], name: "index_media_assets_on_sync_state"
  end

  create_table "media_targets", force: :cascade do |t|
    t.string "slug"
    t.string "playlist_id"
    t.string "series_name"
    t.string "archetype"
    t.string "category_id"
    t.string "default_privacy"
    t.boolean "ephemerality_enabled"
    t.string "vault_playlist_id"
    t.json "tags"
    t.text "description_template"
    t.text "intro_structure"
    t.text "outro_structure"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "channel_handle"
    t.text "publication_context"
    t.integer "media_assets_count", default: 0, null: false
    t.text "transcription_prompt"
    t.boolean "test_only", default: false, null: false
    t.string "panoramic_flow_id", default: "media-publication.v3", null: false
    t.string "default_audio_language"
    t.boolean "editorial_review_required", default: true, null: false
    t.boolean "youtube_contains_synthetic_media", default: false, null: false
    t.index ["slug"], name: "index_media_targets_on_slug", unique: true
  end

  create_table "panoramic_boundary_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_uuid", null: false
    t.uuid "boundary_pair_id", null: false
    t.string "boundary_role", null: false
    t.string "surface_flow_id"
    t.string "surface", null: false
    t.string "boundary_uri", null: false
    t.string "trigger", null: false
    t.string "actor_kind", null: false
    t.string "outcome", null: false
    t.string "error_type"
    t.uuid "causation_id"
    t.datetime "observed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "panoramic_run_id"
    t.index ["boundary_pair_id"], name: "index_panoramic_boundary_events_on_boundary_pair_id"
    t.index ["event_uuid"], name: "index_panoramic_boundary_events_on_event_uuid", unique: true
    t.index ["panoramic_run_id"], name: "index_panoramic_boundary_events_on_panoramic_run_id"
    t.index ["surface_flow_id", "boundary_role", "observed_at"], name: "index_panoramic_boundary_events_on_flow_role_time"
    t.check_constraint "boundary_role::text = ANY (ARRAY['ingress'::character varying, 'egress'::character varying, 'error'::character varying]::text[])", name: "panoramic_boundary_events_role_check"
  end

  create_table "panoramic_observations", force: :cascade do |t|
    t.uuid "panoramic_run_id", null: false
    t.bigint "media_asset_event_id"
    t.uuid "journey_id", null: false
    t.uuid "correlation_id", null: false
    t.string "checkpoint_id", null: false
    t.string "stage", null: false
    t.string "component", null: false
    t.string "route_id"
    t.string "decision"
    t.string "reason_code"
    t.string "disposition"
    t.integer "eligible_count"
    t.integer "continued_count"
    t.integer "offramp_count"
    t.string "outcome", null: false
    t.integer "attempt", default: 1, null: false
    t.decimal "duration_ms", precision: 14, scale: 2
    t.decimal "queue_wait_ms", precision: 14, scale: 2
    t.decimal "time_since_previous_ms", precision: 14, scale: 2
    t.decimal "handoff_latency_ms", precision: 14, scale: 2
    t.datetime "observed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "workflow_context", default: {}, null: false
    t.string "gate_id"
    t.jsonb "code_location", default: {}, null: false
    t.uuid "observation_uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "boundary_role"
    t.uuid "paired_ingress_id"
    t.uuid "causation_id"
    t.string "boundary_uri"
    t.string "trace_id"
    t.string "span_id"
    t.string "surface_flow_id"
    t.string "surface"
    t.index ["causation_id"], name: "index_panoramic_observations_on_causation_id"
    t.index ["checkpoint_id", "observed_at"], name: "index_panoramic_observations_on_checkpoint_and_time"
    t.index ["journey_id", "observed_at"], name: "index_panoramic_observations_on_journey_and_time"
    t.index ["media_asset_event_id"], name: "index_panoramic_observations_on_media_asset_event_id", unique: true
    t.index ["observation_uuid"], name: "index_panoramic_observations_on_observation_uuid", unique: true
    t.index ["paired_ingress_id"], name: "index_panoramic_observations_on_paired_ingress_id"
    t.index ["panoramic_run_id", "boundary_role"], name: "index_panoramic_observations_on_run_and_boundary_role"
    t.index ["panoramic_run_id"], name: "index_panoramic_observations_on_panoramic_run_id"
    t.index ["surface_flow_id", "boundary_role"], name: "index_panoramic_observations_on_surface_flow_and_role"
    t.index ["trace_id"], name: "index_panoramic_observations_on_trace_id"
  end

  create_table "panoramic_runs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "media_asset_id"
    t.uuid "journey_id", null: false
    t.uuid "correlation_id", null: false
    t.string "workflow_id", null: false
    t.string "flow_id", null: false
    t.integer "contract_version", null: false
    t.string "run_class", default: "operational", null: false
    t.string "intent_id", null: false
    t.string "actor_kind", null: false
    t.string "trigger", null: false
    t.string "fixture_key"
    t.string "code_revision"
    t.uuid "baseline_run_id"
    t.string "status", default: "running", null: false
    t.datetime "started_at", null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "path_duration_ms", precision: 14, scale: 2
    t.bigint "transcription_job_id"
    t.uuid "parent_run_id"
    t.string "parent_checkpoint_id"
    t.uuid "ingress_id"
    t.uuid "terminal_observation_id"
    t.uuid "causation_id"
    t.string "ingress_boundary_uri"
    t.string "terminal_boundary_uri"
    t.string "surface_flow_id"
    t.index ["causation_id"], name: "index_panoramic_runs_on_causation_id"
    t.index ["ingress_id"], name: "index_panoramic_runs_on_ingress_id"
    t.index ["journey_id", "started_at"], name: "index_panoramic_runs_on_journey_and_start"
    t.index ["media_asset_id"], name: "index_panoramic_runs_on_media_asset_id"
    t.index ["parent_run_id"], name: "index_panoramic_runs_on_parent_run_id"
    t.index ["run_class", "started_at"], name: "index_panoramic_runs_on_class_and_start"
    t.index ["surface_flow_id"], name: "index_panoramic_runs_on_surface_flow_id"
    t.index ["transcription_job_id"], name: "index_panoramic_runs_on_transcription_job_id"
    t.index ["workflow_id", "flow_id", "started_at"], name: "index_panoramic_runs_on_workflow_and_start"
  end

  create_table "panoramic_slo_evaluations", force: :cascade do |t|
    t.string "policy_id", null: false
    t.integer "policy_version", null: false
    t.string "workflow_id", null: false
    t.string "flow_id", null: false
    t.string "checkpoint_id"
    t.datetime "window_started_at", null: false
    t.datetime "window_ended_at", null: false
    t.string "state", null: false
    t.integer "sample_count", default: 0, null: false
    t.decimal "observed_value", precision: 14, scale: 4
    t.decimal "target_value", precision: 14, scale: 4
    t.json "details", default: {}, null: false
    t.datetime "alerted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["policy_id", "policy_version", "window_started_at", "window_ended_at"], name: "index_panoramic_slo_evaluations_on_policy_window", unique: true
  end

  create_table "pipeline_error_occurrences", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "pipeline_error_id", null: false
    t.bigint "media_asset_id"
    t.uuid "error_uuid", null: false
    t.uuid "panoramic_run_id"
    t.uuid "panoramic_journey_id"
    t.uuid "paired_ingress_id"
    t.uuid "causation_id"
    t.string "flow_id"
    t.string "checkpoint_id"
    t.string "stage"
    t.string "boundary_uri"
    t.jsonb "code_location", default: {}, null: false
    t.string "trace_id"
    t.string "span_id"
    t.datetime "occurred_at", null: false
    t.jsonb "context", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["error_uuid"], name: "index_pipeline_error_occurrences_on_error_uuid", unique: true
    t.index ["media_asset_id"], name: "index_pipeline_error_occurrences_on_media_asset_id"
    t.index ["occurred_at"], name: "index_pipeline_error_occurrences_on_occurred_at"
    t.index ["panoramic_journey_id"], name: "index_pipeline_error_occurrences_on_panoramic_journey_id"
    t.index ["panoramic_run_id"], name: "index_pipeline_error_occurrences_on_panoramic_run_id"
    t.index ["pipeline_error_id"], name: "index_pipeline_error_occurrences_on_pipeline_error_id"
    t.index ["trace_id"], name: "index_pipeline_error_occurrences_on_trace_id"
  end

  create_table "pipeline_errors", force: :cascade do |t|
    t.string "fingerprint", null: false
    t.string "exception_class", null: false
    t.text "message", null: false
    t.jsonb "app_backtrace", default: [], null: false
    t.string "source", default: "application", null: false
    t.string "severity", default: "error", null: false
    t.boolean "handled", default: false, null: false
    t.integer "occurrences_count", default: 1, null: false
    t.datetime "first_seen_at", null: false
    t.datetime "last_seen_at", null: false
    t.datetime "resolved_at"
    t.string "last_trace_id"
    t.string "last_span_id"
    t.string "panoramic_run_id"
    t.string "panoramic_journey_id"
    t.string "panoramic_correlation_id"
    t.string "panoramic_flow_id"
    t.string "panoramic_point_id"
    t.string "panoramic_stage"
    t.bigint "media_asset_id"
    t.jsonb "last_context", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "panoramic_last_gate_id"
    t.string "panoramic_last_gate_decision"
    t.index ["fingerprint"], name: "index_pipeline_errors_on_fingerprint", unique: true
    t.index ["last_seen_at"], name: "index_pipeline_errors_on_last_seen_at"
    t.index ["media_asset_id"], name: "index_pipeline_errors_on_media_asset_id"
    t.index ["panoramic_journey_id"], name: "index_pipeline_errors_on_panoramic_journey_id"
    t.index ["panoramic_last_gate_id"], name: "index_pipeline_errors_on_panoramic_last_gate_id"
    t.index ["panoramic_run_id"], name: "index_pipeline_errors_on_panoramic_run_id"
    t.index ["resolved_at"], name: "index_pipeline_errors_on_resolved_at"
  end

  create_table "transcription_jobs", force: :cascade do |t|
    t.string "source_kind", default: "url", null: false
    t.string "source_url"
    t.string "source_filename"
    t.string "local_scratch_path"
    t.string "title"
    t.text "fetched_description"
    t.text "training_guidance"
    t.jsonb "tags", default: [], null: false
    t.string "whisper_profile", default: "max-accuracy", null: false
    t.boolean "diarize", default: false, null: false
    t.boolean "summarize", default: false, null: false
    t.string "archive_mode", default: "none", null: false
    t.string "status", default: "queued", null: false
    t.text "transcript_text"
    t.text "transcript_vtt"
    t.text "summary_md"
    t.string "drive_audio_file_id"
    t.string "drive_audio_url"
    t.string "drive_video_file_id"
    t.string "drive_video_url"
    t.uuid "panoramic_run_id"
    t.text "error_message"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_transcription_jobs_on_created_at"
    t.index ["panoramic_run_id"], name: "index_transcription_jobs_on_panoramic_run_id"
    t.index ["status"], name: "index_transcription_jobs_on_status"
  end

  create_table "youtube_playlists", force: :cascade do |t|
    t.string "playlist_id", null: false
    t.bigint "media_target_id"
    t.string "title"
    t.text "description"
    t.string "privacy_status"
    t.integer "item_count", default: 0, null: false
    t.jsonb "video_ids", default: [], null: false
    t.string "etag"
    t.datetime "synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["media_target_id"], name: "index_youtube_playlists_on_media_target_id"
    t.index ["playlist_id"], name: "index_youtube_playlists_on_playlist_id", unique: true
  end

  create_table "youtube_video_snapshots", force: :cascade do |t|
    t.bigint "youtube_video_id", null: false
    t.date "captured_on", null: false
    t.string "privacy_status"
    t.bigint "view_count", default: 0, null: false
    t.bigint "like_count", default: 0, null: false
    t.bigint "comment_count", default: 0, null: false
    t.string "title_sha256"
    t.string "description_sha256"
    t.jsonb "playlist_ids", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["captured_on"], name: "index_youtube_video_snapshots_on_captured_on"
    t.index ["youtube_video_id", "captured_on"], name: "index_yt_video_snapshots_on_video_and_date", unique: true
  end

  create_table "youtube_videos", force: :cascade do |t|
    t.string "video_id", null: false
    t.bigint "media_asset_id"
    t.string "channel_id"
    t.string "title"
    t.text "description"
    t.jsonb "tags", default: [], null: false
    t.string "category_id"
    t.string "privacy_status"
    t.string "upload_status"
    t.string "default_language"
    t.string "default_audio_language"
    t.integer "duration_seconds"
    t.datetime "published_at"
    t.bigint "view_count", default: 0, null: false
    t.bigint "like_count", default: 0, null: false
    t.bigint "comment_count", default: 0, null: false
    t.jsonb "playlist_ids", default: [], null: false
    t.string "etag"
    t.jsonb "raw_payload", default: {}, null: false
    t.datetime "synced_at"
    t.datetime "missing_on_youtube_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["media_asset_id"], name: "index_youtube_videos_on_media_asset_id"
    t.index ["privacy_status"], name: "index_youtube_videos_on_privacy_status"
    t.index ["published_at"], name: "index_youtube_videos_on_published_at"
    t.index ["synced_at"], name: "index_youtube_videos_on_synced_at"
    t.index ["video_id"], name: "index_youtube_videos_on_video_id", unique: true
  end

  add_foreign_key "editorial_reviews", "media_assets"
  add_foreign_key "media_asset_chunks", "media_assets"
  add_foreign_key "media_asset_events", "media_assets"
  add_foreign_key "media_asset_versions", "media_assets"
  add_foreign_key "media_assets", "media_assets", column: "duplicate_of_id"
  add_foreign_key "media_assets", "media_assets", column: "superseded_by_id"
  add_foreign_key "media_assets", "media_targets"
  add_foreign_key "panoramic_boundary_events", "panoramic_runs", on_delete: :restrict
  add_foreign_key "panoramic_observations", "media_asset_events"
  add_foreign_key "panoramic_observations", "panoramic_runs"
  add_foreign_key "panoramic_runs", "media_assets"
  add_foreign_key "panoramic_runs", "panoramic_runs", column: "baseline_run_id"
  add_foreign_key "panoramic_runs", "panoramic_runs", column: "parent_run_id"
  add_foreign_key "panoramic_runs", "transcription_jobs"
  add_foreign_key "pipeline_error_occurrences", "media_assets", on_delete: :restrict
  add_foreign_key "pipeline_error_occurrences", "panoramic_runs", on_delete: :restrict
  add_foreign_key "pipeline_error_occurrences", "pipeline_errors", on_delete: :restrict
  add_foreign_key "youtube_playlists", "media_targets", on_delete: :nullify
  add_foreign_key "youtube_video_snapshots", "youtube_videos", on_delete: :cascade
  add_foreign_key "youtube_videos", "media_assets", on_delete: :nullify
end

# Keep the append-only occurrence guard available after db:schema:load.
ActiveRecord::Base.connection.execute <<~SQL
  CREATE OR REPLACE FUNCTION reject_pipeline_error_occurrence_mutation() RETURNS trigger
  LANGUAGE plpgsql AS $$
  BEGIN
    RAISE EXCEPTION 'pipeline_error_occurrences is append-only evidence'
      USING ERRCODE = '55000';
  END;
  $$;

  DROP TRIGGER IF EXISTS pipeline_error_occurrences_append_only ON pipeline_error_occurrences;
  CREATE TRIGGER pipeline_error_occurrences_append_only
  BEFORE UPDATE OR DELETE ON pipeline_error_occurrences
  FOR EACH ROW EXECUTE FUNCTION reject_pipeline_error_occurrence_mutation();
SQL
