# 03. PostgreSQL Schema, ERD, and Data Integrity Audit

This chapter provides a complete, non-truncated catalog of every PostgreSQL table, column, data type, nullability constraint, default value, foreign key, index (B-tree, partial, unique, GIN, HNSW `pgvector`), check constraint, trigger, and view across both the primary database (`media_pipeline_development`) and the Solid Queue database (`media_pipeline_development_queue`).

## Database Overview and Extensions

- **Engine:** PostgreSQL `18.7 (Homebrew)` (`config/database.yml:1-35`).
- **Extensions:** `plpgsql 1.0`, `pg_stat_statements 1.12`, `vector 0.8.7` (`pgvector`).
- **ActiveRecord Encryption Columns:** `0` (`encrypted_attributes == []` across all 17 primary models; secrets live in macOS Keychain and `~/.config/just3ws/` outside PostgreSQL).
- **STI / Polymorphic Columns:** `0` STI tables (`type` column absent on all domain models); self-referential FKs exist on `media_assets` (`duplicate_of_id`, `superseded_by_id`) and `panoramic_runs` (`baseline_run_id`, `parent_run_id`).
- **Triggers:** `0` user-defined triggers in `public` schema.
- **Views:** `pg_stat_statements`, `pg_stat_statements_info` (from `pg_stat_statements` extension); `0` materialized views.

## Automated and Annotated ERDs

- Automated `rails-erd` SVG: `docs/diagrams/rendered/rails-erd.svg` (source: `docs/diagrams/src/rails-erd.mmd`)
- Annotated PostgreSQL ERD SVG: `docs/diagrams/rendered/postgres-erd.svg` (source: `docs/diagrams/src/postgres-erd.mmd`)

## Primary Database Complete Schema (`media_pipeline_development`)

```text
=== PRIMARY DB TABLES ===
TABLE ahoy_events (pk=id, cols=8, fks=0, idxs=4, checks=0)
  COL id: bigint null=false default=nil
  COL visit_id: integer null=true default=nil
  COL user_id: integer null=true default=nil
  COL name: character varying null=true default=nil
  COL properties: text null=true default=nil
  COL time: timestamp(6) without time zone null=true default=nil
  COL trace_id: character varying null=true default=nil
  COL span_id: character varying null=true default=nil
  IDX index_ahoy_events_on_name_and_time: cols=["name", "time"] unique=false using=btree where=nil
  IDX index_ahoy_events_on_trace_id: cols=["trace_id"] unique=false using=btree where=nil
  IDX index_ahoy_events_on_user_id: cols=["user_id"] unique=false using=btree where=nil
  IDX index_ahoy_events_on_visit_id: cols=["visit_id"] unique=false using=btree where=nil
TABLE ahoy_visits (pk=id, cols=28, fks=0, idxs=4, checks=0)
  COL id: bigint null=false default=nil
  COL visit_token: character varying null=true default=nil
  COL visitor_token: character varying null=true default=nil
  COL user_id: integer null=true default=nil
  COL ip: character varying null=true default=nil
  COL user_agent: text null=true default=nil
  COL referrer: text null=true default=nil
  COL referring_domain: character varying null=true default=nil
  COL landing_page: text null=true default=nil
  COL browser: character varying null=true default=nil
  COL os: character varying null=true default=nil
  COL device_type: character varying null=true default=nil
  COL country: character varying null=true default=nil
  COL region: character varying null=true default=nil
  COL city: character varying null=true default=nil
  COL latitude: double precision null=true default=nil
  COL longitude: double precision null=true default=nil
  COL utm_source: character varying null=true default=nil
  COL utm_medium: character varying null=true default=nil
  COL utm_term: character varying null=true default=nil
  COL utm_content: character varying null=true default=nil
  COL utm_campaign: character varying null=true default=nil
  COL app_version: character varying null=true default=nil
  COL os_version: character varying null=true default=nil
  COL platform: character varying null=true default=nil
  COL started_at: timestamp(6) without time zone null=true default=nil
  COL trace_id: character varying null=true default=nil
  COL span_id: character varying null=true default=nil
  IDX index_ahoy_visits_on_trace_id: cols=["trace_id"] unique=false using=btree where=nil
  IDX index_ahoy_visits_on_user_id: cols=["user_id"] unique=false using=btree where=nil
  IDX index_ahoy_visits_on_visit_token: cols=["visit_token"] unique=true using=btree where=nil
  IDX index_ahoy_visits_on_visitor_token_and_started_at: cols=["visitor_token", "started_at"] unique=false using=btree where=nil
TABLE ar_internal_metadata (pk=key, cols=4, fks=0, idxs=0, checks=0)
  COL key: character varying null=false default=nil
  COL value: character varying null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
TABLE daily_activity_reports (pk=id, cols=18, fks=0, idxs=4, checks=0)
  COL id: bigint null=false default=nil
  COL report_date: date null=false default=nil
  COL window_started_at: timestamp(6) without time zone null=false default=nil
  COL window_ended_at: timestamp(6) without time zone null=false default=nil
  COL published_count: integer null=false default="0"
  COL failed_count: integer null=false default="0"
  COL blocked_count: integer null=false default="0"
  COL quota_spent_units: integer null=false default="0"
  COL rate_limit_hit_at: timestamp(6) without time zone null=true default=nil
  COL rate_limit_reason: character varying null=true default=nil
  COL status: character varying null=false default="nominal"
  COL summary_markdown: text null=false default=nil
  COL details: jsonb null=false default="{}"
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  COL report_kind: character varying null=false default="daily"
  COL trigger: character varying null=false default="scheduled"
  COL title: character varying null=true default=nil
  IDX index_daily_activity_reports_on_daily_report_date: cols=["report_date"] unique=true using=btree where="((report_kind)::text = 'daily'::text)"
  IDX index_daily_activity_reports_on_kind_and_window_end: cols=["report_kind", "window_ended_at"] unique=false using=btree where=nil
  IDX index_daily_activity_reports_on_status: cols=["status"] unique=false using=btree where=nil
  IDX index_daily_activity_reports_on_window_started_at: cols=["window_started_at"] unique=false using=btree where=nil
TABLE editorial_reviews (pk=id, cols=13, fks=1, idxs=1, checks=5)
  COL id: bigint null=false default=nil
  COL media_asset_id: bigint null=false default=nil
  COL decision: character varying null=false default=nil
  COL recording_quality: character varying null=false default=nil
  COL consent_status: character varying null=false default=nil
  COL rights_status: character varying null=false default=nil
  COL sensitive_content_status: character varying null=false default=nil
  COL metadata_approved: boolean null=false default="false"
  COL reviewer: character varying null=false default=nil
  COL rationale: text null=false default=nil
  COL reviewed_at: timestamp(6) without time zone null=false default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  FK media_asset_id -> media_assets.id (name=fk_rails_233e80adc3, on_delete=)
  IDX index_editorial_reviews_on_media_asset_id: cols=["media_asset_id"] unique=true using=btree where=nil
  CHK editorial_reviews_decision_valid: decision::text = ANY (ARRAY['publish'::character varying, 'publish_short'::character varying, 'hold_for_edit'::character varying, 'private_candidate'::character varying, 'discard_candidate'::character varying]::text[])
  CHK editorial_reviews_recording_quality_valid: recording_quality::text = ANY (ARRAY['complete'::character varying, 'short_form'::character varying, 'incomplete'::character varying]::text[])
  CHK editorial_reviews_consent_status_valid: consent_status::text = ANY (ARRAY['confirmed'::character varying, 'not_applicable'::character varying, 'needs_review'::character varying]::text[])
  CHK editorial_reviews_rights_status_valid: rights_status::text = ANY (ARRAY['cleared'::character varying, 'not_applicable'::character varying, 'needs_review'::character varying]::text[])
  CHK editorial_reviews_sensitive_status_valid: sensitive_content_status::text = ANY (ARRAY['cleared'::character varying, 'needs_edit'::character varying, 'hold'::character varying]::text[])
TABLE media_asset_chunks (pk=id, cols=10, fks=1, idxs=3, checks=0)
  COL id: bigint null=false default=nil
  COL media_asset_id: bigint null=false default=nil
  COL chunk_index: integer null=false default=nil
  COL start_seconds: double precision null=true default=nil
  COL end_seconds: double precision null=true default=nil
  COL content: text null=false default=nil
  COL embedding: vector(768) null=true default=nil
  COL search_vector: tsvector null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  FK media_asset_id -> media_assets.id (name=fk_rails_2bb570c1df, on_delete=)
  IDX index_media_asset_chunks_on_embedding: cols=["embedding"] unique=false using=hnsw where=nil
  IDX index_media_asset_chunks_on_media_asset_id_and_chunk_index: cols=["media_asset_id", "chunk_index"] unique=true using=btree where=nil
  IDX index_media_asset_chunks_on_search_vector: cols=["search_vector"] unique=false using=gin where=nil
TABLE media_asset_events (pk=id, cols=8, fks=1, idxs=1, checks=0)
  COL id: bigint null=false default=nil
  COL media_asset_id: integer null=false default=nil
  COL event_type: character varying null=false default=nil
  COL from_status: character varying null=true default=nil
  COL to_status: character varying null=true default=nil
  COL duration_ms: integer null=true default=nil
  COL details: json null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK media_asset_id -> media_assets.id (name=fk_rails_147d4d8015, on_delete=)
  IDX index_media_asset_events_on_media_asset_id_and_created_at: cols=["media_asset_id", "created_at"] unique=false using=btree where=nil
TABLE media_asset_versions (pk=id, cols=10, fks=1, idxs=1, checks=0)
  COL id: bigint null=false default=nil
  COL media_asset_id: integer null=false default=nil
  COL title: character varying null=true default=nil
  COL description: text null=true default=nil
  COL tags: json null=true default=nil
  COL social_copy: text null=true default=nil
  COL lessons_learned: text null=true default=nil
  COL privacy: character varying null=true default=nil
  COL source: character varying null=true default="manual_edit"
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK media_asset_id -> media_assets.id (name=fk_rails_a9c028816b, on_delete=)
  IDX index_media_asset_versions_on_media_asset_id_and_created_at: cols=["media_asset_id", "created_at"] unique=false using=btree where=nil
TABLE media_assets (pk=id, cols=49, fks=3, idxs=14, checks=0)
  COL id: bigint null=false default=nil
  COL media_target_id: integer null=false default=nil
  COL filename: character varying null=true default=nil
  COL file_path: character varying null=true default=nil
  COL file_size_bytes: bigint null=true default=nil
  COL status: character varying null=true default=nil
  COL title: character varying null=true default=nil
  COL description: text null=true default=nil
  COL tags: json null=true default=nil
  COL privacy: character varying null=true default=nil
  COL video_id: character varying null=true default=nil
  COL youtube_playlist_id: character varying null=true default=nil
  COL error_message: text null=true default=nil
  COL error_context: text null=true default=nil
  COL sidecar_data: json null=true default=nil
  COL transcript_text: text null=true default=nil
  COL transcript_vtt: text null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  COL social_copy: text null=true default=nil
  COL publication_notes: text null=true default=nil
  COL lessons_learned: text null=true default=nil
  COL published_at: timestamp(6) without time zone null=true default=nil
  COL original_filename: character varying null=true default=nil
  COL duration_seconds: double precision null=true default=nil
  COL latitude: numeric(10,6) null=true default=nil
  COL longitude: numeric(10,6) null=true default=nil
  COL altitude: double precision null=true default=nil
  COL recorded_at: timestamp(6) without time zone null=true default=nil
  COL exif_metadata: json null=true default=nil
  COL sync_state: character varying null=true default="pending_verification"
  COL sync_details: json null=true default=nil
  COL embedding: vector(768) null=true default=nil
  COL evergreen: boolean null=false default="false"
  COL youtube_upload_session_url: text null=true default=nil
  COL panoramic_journey_id: uuid null=false default=nil
  COL content_sha256: character varying null=true default=nil
  COL duplicate_of_id: bigint null=true default=nil
  COL cancel_requested_at: timestamp(6) without time zone null=true default=nil
  COL cancel_requested_by: character varying null=true default=nil
  COL cancel_reason: character varying null=true default=nil
  COL editorial_review_required: boolean null=false default="true"
  COL evergreen_candidate: boolean null=false default="false"
  COL evergreen_requested: boolean null=false default="false"
  COL superseded_by_id: bigint null=true default=nil
  COL superseded_reason: character varying null=true default=nil
  COL canonical_slot: character varying null=true default=nil
  COL temporal_provenance: jsonb null=false default="{}"
  COL origin_confidence: integer null=true default=nil
  FK media_target_id -> media_targets.id (name=fk_rails_050143a6f3, on_delete=)
  FK superseded_by_id -> media_assets.id (name=fk_rails_66debdcd42, on_delete=)
  FK duplicate_of_id -> media_assets.id (name=fk_rails_b673e1ef22, on_delete=)
  IDX index_media_assets_on_canonical_slot: cols=["canonical_slot"] unique=false using=btree where=nil
  IDX index_media_assets_on_content_sha256: cols=["content_sha256"] unique=true using=btree where=nil
  IDX index_media_assets_on_duplicate_of_id: cols=["duplicate_of_id"] unique=false using=btree where=nil
  IDX index_media_assets_on_editorial_review_required: cols=["editorial_review_required"] unique=false using=btree where=nil
  IDX index_media_assets_on_embedding: cols=["embedding"] unique=false using=hnsw where=nil
  IDX index_media_assets_on_evergreen: cols=["evergreen"] unique=false using=btree where=nil
  IDX index_media_assets_on_evergreen_candidate: cols=["evergreen_candidate"] unique=false using=btree where=nil
  IDX index_media_assets_on_evergreen_requested: cols=["evergreen_requested"] unique=false using=btree where=nil
  IDX index_media_assets_on_latitude_and_longitude: cols=["latitude", "longitude"] unique=false using=btree where=nil
  IDX index_media_assets_on_media_target_id: cols=["media_target_id"] unique=false using=btree where=nil
  IDX index_media_assets_on_origin_confidence: cols=["origin_confidence"] unique=false using=btree where=nil
  IDX index_media_assets_on_panoramic_journey_id: cols=["panoramic_journey_id"] unique=true using=btree where=nil
  IDX index_media_assets_on_superseded_by_id: cols=["superseded_by_id"] unique=false using=btree where=nil
  IDX index_media_assets_on_sync_state: cols=["sync_state"] unique=false using=btree where=nil
TABLE media_targets (pk=id, cols=24, fks=0, idxs=1, checks=0)
  COL id: bigint null=false default=nil
  COL slug: character varying null=true default=nil
  COL playlist_id: character varying null=true default=nil
  COL series_name: character varying null=true default=nil
  COL archetype: character varying null=true default=nil
  COL category_id: character varying null=true default=nil
  COL default_privacy: character varying null=true default=nil
  COL ephemerality_enabled: boolean null=true default=nil
  COL vault_playlist_id: character varying null=true default=nil
  COL tags: json null=true default=nil
  COL description_template: text null=true default=nil
  COL intro_structure: text null=true default=nil
  COL outro_structure: text null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  COL channel_handle: character varying null=true default=nil
  COL publication_context: text null=true default=nil
  COL media_assets_count: integer null=false default="0"
  COL transcription_prompt: text null=true default=nil
  COL test_only: boolean null=false default="false"
  COL panoramic_flow_id: character varying null=false default="media-publication.v3"
  COL default_audio_language: character varying null=true default=nil
  COL editorial_review_required: boolean null=false default="true"
  COL youtube_contains_synthetic_media: boolean null=false default="false"
  IDX index_media_targets_on_slug: cols=["slug"] unique=true using=btree where=nil
TABLE panoramic_observations (pk=id, cols=27, fks=2, idxs=4, checks=0)
  COL id: bigint null=false default=nil
  COL panoramic_run_id: uuid null=false default=nil
  COL media_asset_event_id: bigint null=true default=nil
  COL journey_id: uuid null=false default=nil
  COL correlation_id: uuid null=false default=nil
  COL checkpoint_id: character varying null=false default=nil
  COL stage: character varying null=false default=nil
  COL component: character varying null=false default=nil
  COL route_id: character varying null=true default=nil
  COL decision: character varying null=true default=nil
  COL reason_code: character varying null=true default=nil
  COL disposition: character varying null=true default=nil
  COL eligible_count: integer null=true default=nil
  COL continued_count: integer null=true default=nil
  COL offramp_count: integer null=true default=nil
  COL outcome: character varying null=false default=nil
  COL attempt: integer null=false default="1"
  COL duration_ms: numeric(14,2) null=true default=nil
  COL queue_wait_ms: numeric(14,2) null=true default=nil
  COL time_since_previous_ms: numeric(14,2) null=true default=nil
  COL handoff_latency_ms: numeric(14,2) null=true default=nil
  COL observed_at: timestamp(6) without time zone null=false default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  COL workflow_context: jsonb null=false default="{}"
  COL gate_id: character varying null=true default=nil
  COL code_location: jsonb null=false default="{}"
  FK panoramic_run_id -> panoramic_runs.id (name=fk_rails_dd4bbd8639, on_delete=)
  FK media_asset_event_id -> media_asset_events.id (name=fk_rails_e3b670a5ea, on_delete=)
  IDX index_panoramic_observations_on_checkpoint_and_time: cols=["checkpoint_id", "observed_at"] unique=false using=btree where=nil
  IDX index_panoramic_observations_on_journey_and_time: cols=["journey_id", "observed_at"] unique=false using=btree where=nil
  IDX index_panoramic_observations_on_media_asset_event_id: cols=["media_asset_event_id"] unique=true using=btree where=nil
  IDX index_panoramic_observations_on_panoramic_run_id: cols=["panoramic_run_id"] unique=false using=btree where=nil
TABLE panoramic_runs (pk=id, cols=23, fks=4, idxs=6, checks=0)
  COL id: uuid null=false default=nil
  COL media_asset_id: bigint null=true default=nil
  COL journey_id: uuid null=false default=nil
  COL correlation_id: uuid null=false default=nil
  COL workflow_id: character varying null=false default=nil
  COL flow_id: character varying null=false default=nil
  COL contract_version: integer null=false default=nil
  COL run_class: character varying null=false default="operational"
  COL intent_id: character varying null=false default=nil
  COL actor_kind: character varying null=false default=nil
  COL trigger: character varying null=false default=nil
  COL fixture_key: character varying null=true default=nil
  COL code_revision: character varying null=true default=nil
  COL baseline_run_id: uuid null=true default=nil
  COL status: character varying null=false default="running"
  COL started_at: timestamp(6) without time zone null=false default=nil
  COL completed_at: timestamp(6) without time zone null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  COL path_duration_ms: numeric(14,2) null=true default=nil
  COL transcription_job_id: bigint null=true default=nil
  COL parent_run_id: uuid null=true default=nil
  COL parent_checkpoint_id: character varying null=true default=nil
  FK media_asset_id -> media_assets.id (name=fk_rails_42d85af0c2, on_delete=)
  FK baseline_run_id -> panoramic_runs.id (name=fk_rails_48e8bdc8b6, on_delete=)
  FK transcription_job_id -> transcription_jobs.id (name=fk_rails_89401b92e0, on_delete=)
  FK parent_run_id -> panoramic_runs.id (name=fk_rails_a23c58c8ea, on_delete=)
  IDX index_panoramic_runs_on_class_and_start: cols=["run_class", "started_at"] unique=false using=btree where=nil
  IDX index_panoramic_runs_on_journey_and_start: cols=["journey_id", "started_at"] unique=false using=btree where=nil
  IDX index_panoramic_runs_on_media_asset_id: cols=["media_asset_id"] unique=false using=btree where=nil
  IDX index_panoramic_runs_on_parent_run_id: cols=["parent_run_id"] unique=false using=btree where=nil
  IDX index_panoramic_runs_on_transcription_job_id: cols=["transcription_job_id"] unique=false using=btree where=nil
  IDX index_panoramic_runs_on_workflow_and_start: cols=["workflow_id", "flow_id", "started_at"] unique=false using=btree where=nil
TABLE panoramic_slo_evaluations (pk=id, cols=16, fks=0, idxs=1, checks=0)
  COL id: bigint null=false default=nil
  COL policy_id: character varying null=false default=nil
  COL policy_version: integer null=false default=nil
  COL workflow_id: character varying null=false default=nil
  COL flow_id: character varying null=false default=nil
  COL checkpoint_id: character varying null=true default=nil
  COL window_started_at: timestamp(6) without time zone null=false default=nil
  COL window_ended_at: timestamp(6) without time zone null=false default=nil
  COL state: character varying null=false default=nil
  COL sample_count: integer null=false default="0"
  COL observed_value: numeric(14,4) null=true default=nil
  COL target_value: numeric(14,4) null=true default=nil
  COL details: json null=false default="{}"
  COL alerted_at: timestamp(6) without time zone null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  IDX index_panoramic_slo_evaluations_on_policy_window: cols=["policy_id", "policy_version", "window_started_at", "window_ended_at"] unique=true using=btree where=nil
TABLE pipeline_errors (pk=id, cols=26, fks=0, idxs=7, checks=0)
  COL id: bigint null=false default=nil
  COL fingerprint: character varying null=false default=nil
  COL exception_class: character varying null=false default=nil
  COL message: text null=false default=nil
  COL app_backtrace: jsonb null=false default="[]"
  COL source: character varying null=false default="application"
  COL severity: character varying null=false default="error"
  COL handled: boolean null=false default="false"
  COL occurrences_count: integer null=false default="1"
  COL first_seen_at: timestamp(6) without time zone null=false default=nil
  COL last_seen_at: timestamp(6) without time zone null=false default=nil
  COL resolved_at: timestamp(6) without time zone null=true default=nil
  COL last_trace_id: character varying null=true default=nil
  COL last_span_id: character varying null=true default=nil
  COL panoramic_run_id: character varying null=true default=nil
  COL panoramic_journey_id: character varying null=true default=nil
  COL panoramic_correlation_id: character varying null=true default=nil
  COL panoramic_flow_id: character varying null=true default=nil
  COL panoramic_point_id: character varying null=true default=nil
  COL panoramic_stage: character varying null=true default=nil
  COL media_asset_id: bigint null=true default=nil
  COL last_context: jsonb null=false default="{}"
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  COL panoramic_last_gate_id: character varying null=true default=nil
  COL panoramic_last_gate_decision: character varying null=true default=nil
  IDX index_pipeline_errors_on_fingerprint: cols=["fingerprint"] unique=true using=btree where=nil
  IDX index_pipeline_errors_on_last_seen_at: cols=["last_seen_at"] unique=false using=btree where=nil
  IDX index_pipeline_errors_on_media_asset_id: cols=["media_asset_id"] unique=false using=btree where=nil
  IDX index_pipeline_errors_on_panoramic_journey_id: cols=["panoramic_journey_id"] unique=false using=btree where=nil
  IDX index_pipeline_errors_on_panoramic_last_gate_id: cols=["panoramic_last_gate_id"] unique=false using=btree where=nil
  IDX index_pipeline_errors_on_panoramic_run_id: cols=["panoramic_run_id"] unique=false using=btree where=nil
  IDX index_pipeline_errors_on_resolved_at: cols=["resolved_at"] unique=false using=btree where=nil
TABLE schema_migrations (pk=version, cols=1, fks=0, idxs=0, checks=0)
  COL version: character varying null=false default=nil
TABLE transcription_jobs (pk=id, cols=27, fks=0, idxs=3, checks=0)
  COL id: bigint null=false default=nil
  COL source_kind: character varying null=false default="url"
  COL source_url: character varying null=true default=nil
  COL source_filename: character varying null=true default=nil
  COL local_scratch_path: character varying null=true default=nil
  COL title: character varying null=true default=nil
  COL fetched_description: text null=true default=nil
  COL training_guidance: text null=true default=nil
  COL tags: jsonb null=false default="[]"
  COL whisper_profile: character varying null=false default="max-accuracy"
  COL diarize: boolean null=false default="false"
  COL summarize: boolean null=false default="false"
  COL archive_mode: character varying null=false default="none"
  COL status: character varying null=false default="queued"
  COL transcript_text: text null=true default=nil
  COL transcript_vtt: text null=true default=nil
  COL summary_md: text null=true default=nil
  COL drive_audio_file_id: character varying null=true default=nil
  COL drive_audio_url: character varying null=true default=nil
  COL drive_video_file_id: character varying null=true default=nil
  COL drive_video_url: character varying null=true default=nil
  COL panoramic_run_id: uuid null=true default=nil
  COL error_message: text null=true default=nil
  COL started_at: timestamp(6) without time zone null=true default=nil
  COL completed_at: timestamp(6) without time zone null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  IDX index_transcription_jobs_on_created_at: cols=["created_at"] unique=false using=btree where=nil
  IDX index_transcription_jobs_on_panoramic_run_id: cols=["panoramic_run_id"] unique=false using=btree where=nil
  IDX index_transcription_jobs_on_status: cols=["status"] unique=false using=btree where=nil
TABLE youtube_playlists (pk=id, cols=12, fks=1, idxs=2, checks=0)
  COL id: bigint null=false default=nil
  COL playlist_id: character varying null=false default=nil
  COL media_target_id: bigint null=true default=nil
  COL title: character varying null=true default=nil
  COL description: text null=true default=nil
  COL privacy_status: character varying null=true default=nil
  COL item_count: integer null=false default="0"
  COL video_ids: jsonb null=false default="[]"
  COL etag: character varying null=true default=nil
  COL synced_at: timestamp(6) without time zone null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  FK media_target_id -> media_targets.id (name=fk_rails_88b52d4e23, on_delete=nullify)
  IDX index_youtube_playlists_on_media_target_id: cols=["media_target_id"] unique=false using=btree where=nil
  IDX index_youtube_playlists_on_playlist_id: cols=["playlist_id"] unique=true using=btree where=nil
TABLE youtube_video_snapshots (pk=id, cols=12, fks=1, idxs=2, checks=0)
  COL id: bigint null=false default=nil
  COL youtube_video_id: bigint null=false default=nil
  COL captured_on: date null=false default=nil
  COL privacy_status: character varying null=true default=nil
  COL view_count: bigint null=false default="0"
  COL like_count: bigint null=false default="0"
  COL comment_count: bigint null=false default="0"
  COL title_sha256: character varying null=true default=nil
  COL description_sha256: character varying null=true default=nil
  COL playlist_ids: jsonb null=false default="[]"
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  FK youtube_video_id -> youtube_videos.id (name=fk_rails_68ed74107d, on_delete=cascade)
  IDX index_youtube_video_snapshots_on_captured_on: cols=["captured_on"] unique=false using=btree where=nil
  IDX index_yt_video_snapshots_on_video_and_date: cols=["youtube_video_id", "captured_on"] unique=true using=btree where=nil
TABLE youtube_videos (pk=id, cols=24, fks=1, idxs=5, checks=0)
  COL id: bigint null=false default=nil
  COL video_id: character varying null=false default=nil
  COL media_asset_id: bigint null=true default=nil
  COL channel_id: character varying null=true default=nil
  COL title: character varying null=true default=nil
  COL description: text null=true default=nil
  COL tags: jsonb null=false default="[]"
  COL category_id: character varying null=true default=nil
  COL privacy_status: character varying null=true default=nil
  COL upload_status: character varying null=true default=nil
  COL default_language: character varying null=true default=nil
  COL default_audio_language: character varying null=true default=nil
  COL duration_seconds: integer null=true default=nil
  COL published_at: timestamp(6) without time zone null=true default=nil
  COL view_count: bigint null=false default="0"
  COL like_count: bigint null=false default="0"
  COL comment_count: bigint null=false default="0"
  COL playlist_ids: jsonb null=false default="[]"
  COL etag: character varying null=true default=nil
  COL raw_payload: jsonb null=false default="{}"
  COL synced_at: timestamp(6) without time zone null=true default=nil
  COL missing_on_youtube_at: timestamp(6) without time zone null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  FK media_asset_id -> media_assets.id (name=fk_rails_421c28fb94, on_delete=nullify)
  IDX index_youtube_videos_on_media_asset_id: cols=["media_asset_id"] unique=false using=btree where=nil
  IDX index_youtube_videos_on_privacy_status: cols=["privacy_status"] unique=false using=btree where=nil
  IDX index_youtube_videos_on_published_at: cols=["published_at"] unique=false using=btree where=nil
  IDX index_youtube_videos_on_synced_at: cols=["synced_at"] unique=false using=btree where=nil
  IDX index_youtube_videos_on_video_id: cols=["video_id"] unique=true using=btree where=nil
=== TRIGGERS & VIEWS (PRIMARY) ===
  VIEW {"table_name" => "pg_stat_statements_info"}
  VIEW {"table_name" => "pg_stat_statements"}
```

## Queue Database Complete Schema (`media_pipeline_development_queue`)

```text
=== QUEUE DB TABLES ===
TABLE ar_internal_metadata (pk=key, cols=4, fks=0, idxs=0)
  COL key: character varying null=false default=nil
  COL value: character varying null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
TABLE schema_migrations (pk=version, cols=1, fks=0, idxs=0)
  COL version: character varying null=false default=nil
TABLE solid_queue_batch_executions (pk=id, cols=4, fks=2, idxs=2)
  COL id: bigint null=false default=nil
  COL job_id: bigint null=false default=nil
  COL batch_id: bigint null=false default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK batch_id -> solid_queue_batches.id (on_delete=cascade)
  FK job_id -> solid_queue_jobs.id (on_delete=cascade)
  IDX index_solid_queue_batch_executions_on_batch_id: cols=["batch_id"] unique=false where=nil
  IDX index_solid_queue_batch_executions_on_job_id: cols=["job_id"] unique=true where=nil
TABLE solid_queue_batches (pk=id, cols=15, fks=0, idxs=2)
  COL id: bigint null=false default=nil
  COL active_job_batch_id: character varying null=true default=nil
  COL description: character varying null=true default=nil
  COL on_finish: text null=true default=nil
  COL on_success: text null=true default=nil
  COL on_failure: text null=true default=nil
  COL metadata: text null=true default=nil
  COL total_jobs: integer null=false default="0"
  COL completed_jobs: integer null=false default="0"
  COL failed_jobs: integer null=false default="0"
  COL enqueued_at: timestamp(6) without time zone null=true default=nil
  COL finished_at: timestamp(6) without time zone null=true default=nil
  COL failed_at: timestamp(6) without time zone null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  IDX index_solid_queue_batches_on_active_job_batch_id: cols=["active_job_batch_id"] unique=true where=nil
  IDX index_solid_queue_batches_on_finished_at: cols=["finished_at"] unique=false where=nil
TABLE solid_queue_blocked_executions (pk=id, cols=7, fks=1, idxs=3)
  COL id: bigint null=false default=nil
  COL job_id: bigint null=false default=nil
  COL queue_name: character varying null=false default=nil
  COL priority: integer null=false default="0"
  COL concurrency_key: character varying null=false default=nil
  COL expires_at: timestamp(6) without time zone null=false default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK job_id -> solid_queue_jobs.id (on_delete=cascade)
  IDX index_solid_queue_blocked_executions_for_maintenance: cols=["expires_at", "concurrency_key"] unique=false where=nil
  IDX index_solid_queue_blocked_executions_for_release: cols=["concurrency_key", "priority", "job_id"] unique=false where=nil
  IDX index_solid_queue_blocked_executions_on_job_id: cols=["job_id"] unique=true where=nil
TABLE solid_queue_claimed_executions (pk=id, cols=4, fks=1, idxs=2)
  COL id: bigint null=false default=nil
  COL job_id: bigint null=false default=nil
  COL process_id: bigint null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK job_id -> solid_queue_jobs.id (on_delete=cascade)
  IDX index_solid_queue_claimed_executions_on_job_id: cols=["job_id"] unique=true where=nil
  IDX index_solid_queue_claimed_executions_on_process_id_and_job_id: cols=["process_id", "job_id"] unique=false where=nil
TABLE solid_queue_failed_executions (pk=id, cols=4, fks=1, idxs=1)
  COL id: bigint null=false default=nil
  COL job_id: bigint null=false default=nil
  COL error: text null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK job_id -> solid_queue_jobs.id (on_delete=cascade)
  IDX index_solid_queue_failed_executions_on_job_id: cols=["job_id"] unique=true where=nil
TABLE solid_queue_jobs (pk=id, cols=12, fks=0, idxs=6)
  COL id: bigint null=false default=nil
  COL queue_name: character varying null=false default=nil
  COL class_name: character varying null=false default=nil
  COL arguments: text null=true default=nil
  COL priority: integer null=false default="0"
  COL active_job_id: character varying null=true default=nil
  COL scheduled_at: timestamp(6) without time zone null=true default=nil
  COL finished_at: timestamp(6) without time zone null=true default=nil
  COL concurrency_key: character varying null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  COL batch_id: bigint null=true default=nil
  IDX index_solid_queue_jobs_for_alerting: cols=["scheduled_at", "finished_at"] unique=false where=nil
  IDX index_solid_queue_jobs_for_filtering: cols=["queue_name", "finished_at"] unique=false where=nil
  IDX index_solid_queue_jobs_on_active_job_id: cols=["active_job_id"] unique=false where=nil
  IDX index_solid_queue_jobs_on_batch_id: cols=["batch_id"] unique=false where=nil
  IDX index_solid_queue_jobs_on_class_name: cols=["class_name"] unique=false where=nil
  IDX index_solid_queue_jobs_on_finished_at: cols=["finished_at"] unique=false where=nil
TABLE solid_queue_pauses (pk=id, cols=3, fks=0, idxs=1)
  COL id: bigint null=false default=nil
  COL queue_name: character varying null=false default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  IDX index_solid_queue_pauses_on_queue_name: cols=["queue_name"] unique=true where=nil
TABLE solid_queue_processes (pk=id, cols=9, fks=0, idxs=3)
  COL id: bigint null=false default=nil
  COL kind: character varying null=false default=nil
  COL last_heartbeat_at: timestamp(6) without time zone null=false default=nil
  COL supervisor_id: bigint null=true default=nil
  COL pid: integer null=false default=nil
  COL hostname: character varying null=true default=nil
  COL metadata: text null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL name: character varying null=false default=nil
  IDX index_solid_queue_processes_on_last_heartbeat_at: cols=["last_heartbeat_at"] unique=false where=nil
  IDX index_solid_queue_processes_on_name_and_supervisor_id: cols=["name", "supervisor_id"] unique=true where=nil
  IDX index_solid_queue_processes_on_supervisor_id: cols=["supervisor_id"] unique=false where=nil
TABLE solid_queue_ready_executions (pk=id, cols=5, fks=1, idxs=3)
  COL id: bigint null=false default=nil
  COL job_id: bigint null=false default=nil
  COL queue_name: character varying null=false default=nil
  COL priority: integer null=false default="0"
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK job_id -> solid_queue_jobs.id (on_delete=cascade)
  IDX index_solid_queue_poll_all: cols=["priority", "job_id"] unique=false where=nil
  IDX index_solid_queue_poll_by_queue: cols=["queue_name", "priority", "job_id"] unique=false where=nil
  IDX index_solid_queue_ready_executions_on_job_id: cols=["job_id"] unique=true where=nil
TABLE solid_queue_recurring_executions (pk=id, cols=5, fks=1, idxs=2)
  COL id: bigint null=false default=nil
  COL job_id: bigint null=false default=nil
  COL task_key: character varying null=false default=nil
  COL run_at: timestamp(6) without time zone null=false default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK job_id -> solid_queue_jobs.id (on_delete=cascade)
  IDX index_solid_queue_recurring_executions_on_job_id: cols=["job_id"] unique=true where=nil
  IDX index_solid_queue_recurring_executions_on_task_key_and_run_at: cols=["task_key", "run_at"] unique=true where=nil
TABLE solid_queue_recurring_tasks (pk=id, cols=12, fks=0, idxs=2)
  COL id: bigint null=false default=nil
  COL key: character varying null=false default=nil
  COL schedule: character varying null=false default=nil
  COL command: character varying(2048) null=true default=nil
  COL class_name: character varying null=true default=nil
  COL arguments: text null=true default=nil
  COL queue_name: character varying null=true default=nil
  COL priority: integer null=true default="0"
  COL static: boolean null=false default="true"
  COL description: text null=true default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  IDX index_solid_queue_recurring_tasks_on_key: cols=["key"] unique=true where=nil
  IDX index_solid_queue_recurring_tasks_on_static: cols=["static"] unique=false where=nil
TABLE solid_queue_scheduled_executions (pk=id, cols=6, fks=1, idxs=2)
  COL id: bigint null=false default=nil
  COL job_id: bigint null=false default=nil
  COL queue_name: character varying null=false default=nil
  COL priority: integer null=false default="0"
  COL scheduled_at: timestamp(6) without time zone null=false default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  FK job_id -> solid_queue_jobs.id (on_delete=cascade)
  IDX index_solid_queue_dispatch_all: cols=["scheduled_at", "priority", "job_id"] unique=false where=nil
  IDX index_solid_queue_scheduled_executions_on_job_id: cols=["job_id"] unique=true where=nil
TABLE solid_queue_semaphores (pk=id, cols=6, fks=0, idxs=3)
  COL id: bigint null=false default=nil
  COL key: character varying null=false default=nil
  COL value: integer null=false default="1"
  COL expires_at: timestamp(6) without time zone null=false default=nil
  COL created_at: timestamp(6) without time zone null=false default=nil
  COL updated_at: timestamp(6) without time zone null=false default=nil
  IDX index_solid_queue_semaphores_on_expires_at: cols=["expires_at"] unique=false where=nil
  IDX index_solid_queue_semaphores_on_key: cols=["key"] unique=true where=nil
  IDX index_solid_queue_semaphores_on_key_and_value: cols=["key", "value"] unique=false where=nil
```

## PostgreSQL Runtime Telemetry and Query Health (Read-Only)

Read-only snapshot from `pg_stat_user_tables`, `pg_stat_user_indexes`, `pg_stat_statements`, and `pg_locks`:

- **Sequential Scan Hotspot 1 (`media_assets.status`):** `media_assets` recorded `2,217,418` sequential scans vs `1,931,687` index scans. Four of the top 15 `pg_stat_statements` queries filter `WHERE media_assets.status = $1 ORDER BY updated_at`, and `status` currently has no B-tree index.
- **Sequential Scan Hotspot 2 (`media_asset_events.event_type`):** `4,129` calls averaging `24.43ms` (`100.87s` total) filter `WHERE media_asset_events.event_type = $1` without an index on `event_type`.
- **Unused Indexes (`idx_scan = 0`):** 37 indexes currently show `0` scans since stats reset, notably `media_assets.index_media_assets_on_embedding` (`1,968 kB`), `panoramic_observations.index_panoramic_observations_on_journey_and_time` (`1,448 kB`), and `panoramic_observations.index_panoramic_observations_on_media_asset_event_id` (`528 kB`).
- **Dead Tuples & Locks:** Low dead-tuple pressure (`youtube_videos`: `189`, `panoramic_runs`: `64`, `media_assets`: `55`, `pipeline_errors`: `48`); only routine `AccessShareLock` / `ExclusiveLock` observed during read-only inspection.

```text
=== PG_STAT_USER_TABLES ===
  media_assets: seq_scan=2217418 idx_scan=1931687 live=591 dead=55
  media_targets: seq_scan=497998 idx_scan=765592 live=0 dead=1
  media_asset_events: seq_scan=94808 idx_scan=1285255 live=48227 dead=2
  daily_activity_reports: seq_scan=20280 idx_scan=0 live=9 dead=2
  youtube_videos: seq_scan=877 idx_scan=65819 live=892 dead=189
  youtube_playlists: seq_scan=226 idx_scan=904 live=43 dead=30
  panoramic_observations: seq_scan=198 idx_scan=14550 live=22193 dead=0
  media_asset_versions: seq_scan=118 idx_scan=170 live=1559 dead=0
  ahoy_visits: seq_scan=99 idx_scan=0 live=85 dead=0
  panoramic_runs: seq_scan=48 idx_scan=17672 live=509 dead=64
  ahoy_events: seq_scan=43 idx_scan=4 live=253 dead=0
  pipeline_errors: seq_scan=36 idx_scan=107 live=27 dead=48
  editorial_reviews: seq_scan=36 idx_scan=866 live=1 dead=1
  panoramic_slo_evaluations: seq_scan=13 idx_scan=45 live=0 dead=0
  media_asset_chunks: seq_scan=9 idx_scan=113 live=5384 dead=24
  ar_internal_metadata: seq_scan=8 idx_scan=4 live=0 dead=0
  transcription_jobs: seq_scan=8 idx_scan=55 live=0 dead=0
  schema_migrations: seq_scan=8 idx_scan=47 live=4 dead=0
  youtube_video_snapshots: seq_scan=8 idx_scan=15819 live=14065 dead=0
=== UNUSED INDEXES (idx_scan = 0) ===
  ahoy_events.ahoy_events_pkey (scans=0, size=16 kB)
  ahoy_events.index_ahoy_events_on_trace_id (scans=0, size=16 kB)
  ahoy_events.index_ahoy_events_on_user_id (scans=0, size=16 kB)
  ahoy_events.index_ahoy_events_on_visit_id (scans=0, size=16 kB)
  ahoy_visits.ahoy_visits_pkey (scans=0, size=16 kB)
  ahoy_visits.index_ahoy_visits_on_trace_id (scans=0, size=16 kB)
  ahoy_visits.index_ahoy_visits_on_user_id (scans=0, size=16 kB)
  ahoy_visits.index_ahoy_visits_on_visit_token (scans=0, size=16 kB)
  ahoy_visits.index_ahoy_visits_on_visitor_token_and_started_at (scans=0, size=16 kB)
  daily_activity_reports.daily_activity_reports_pkey (scans=0, size=16 kB)
  daily_activity_reports.index_daily_activity_reports_on_daily_report_date (scans=0, size=16 kB)
  daily_activity_reports.index_daily_activity_reports_on_kind_and_window_end (scans=0, size=16 kB)
  daily_activity_reports.index_daily_activity_reports_on_status (scans=0, size=16 kB)
  daily_activity_reports.index_daily_activity_reports_on_window_started_at (scans=0, size=16 kB)
  editorial_reviews.editorial_reviews_pkey (scans=0, size=16 kB)
  media_asset_versions.media_asset_versions_pkey (scans=0, size=56 kB)
  media_assets.index_media_assets_on_editorial_review_required (scans=0, size=16 kB)
  media_assets.index_media_assets_on_embedding (scans=0, size=1968 kB)
  media_assets.index_media_assets_on_latitude_and_longitude (scans=0, size=56 kB)
  media_assets.index_media_assets_on_panoramic_journey_id (scans=0, size=56 kB)
  panoramic_observations.index_panoramic_observations_on_journey_and_time (scans=0, size=1448 kB)
  panoramic_observations.index_panoramic_observations_on_media_asset_event_id (scans=0, size=528 kB)
  panoramic_runs.index_panoramic_runs_on_class_and_start (scans=0, size=40 kB)
  panoramic_runs.index_panoramic_runs_on_journey_and_start (scans=0, size=48 kB)
  panoramic_runs.index_panoramic_runs_on_parent_run_id (scans=0, size=16 kB)
  panoramic_runs.index_panoramic_runs_on_transcription_job_id (scans=0, size=16 kB)
  panoramic_runs.index_panoramic_runs_on_workflow_and_start (scans=0, size=56 kB)
  panoramic_slo_evaluations.panoramic_slo_evaluations_pkey (scans=0, size=8192 bytes)
  pipeline_errors.index_pipeline_errors_on_last_seen_at (scans=0, size=16 kB)
  pipeline_errors.index_pipeline_errors_on_media_asset_id (scans=0, size=16 kB)
  pipeline_errors.index_pipeline_errors_on_panoramic_journey_id (scans=0, size=16 kB)
  pipeline_errors.index_pipeline_errors_on_panoramic_last_gate_id (scans=0, size=16 kB)
  pipeline_errors.index_pipeline_errors_on_panoramic_run_id (scans=0, size=16 kB)
  transcription_jobs.index_transcription_jobs_on_panoramic_run_id (scans=0, size=8192 bytes)
  transcription_jobs.index_transcription_jobs_on_status (scans=0, size=8192 bytes)
  transcription_jobs.transcription_jobs_pkey (scans=0, size=8192 bytes)
  youtube_playlists.index_youtube_playlists_on_media_target_id (scans=0, size=16 kB)
=== PG_STAT_STATEMENTS TOP 15 ===
  calls=274434 mean=17.79ms total=4881604.24ms | SELECT "media_asset_events".* FROM "media_asset_events" WHERE "media_asset_events"."media_asset_id" IN ($1 /*,
  calls=467751 mean=1.43ms total=668573.74ms | SELECT "media_asset_events".* FROM "media_asset_events" WHERE "media_asset_events"."media_asset_id" = $1 ORDER
  calls=97454 mean=4.15ms total=404068.2ms | SELECT "media_assets".* FROM "media_assets" WHERE "media_assets"."status" = $1 ORDER BY "media_assets"."update
  calls=97455 mean=3.3ms total=321942.63ms | SELECT "media_assets".* FROM "media_assets" ORDER BY "media_assets"."updated_at" DESC LIMIT $1
  calls=30163 mean=6.5ms total=196077.07ms | SELECT "media_assets".* FROM "media_assets" WHERE "media_assets"."status" = $1 ORDER BY "media_assets"."update
  calls=30179 mean=5.42ms total=163520.85ms | SELECT "media_assets".* FROM "media_assets" ORDER BY "media_assets"."updated_at" DESC LIMIT $1
  calls=1541880 mean=0.08ms total=118725.88ms | SELECT "media_assets".* FROM "media_assets" WHERE "media_assets"."media_target_id" = $1 AND "media_assets"."st
  calls=4129 mean=24.43ms total=100874.58ms | SELECT "media_asset_events".* FROM "media_asset_events" WHERE "media_asset_events"."event_type" = $1 AND (deta
  calls=127619 mean=0.78ms total=99908.96ms | SELECT COUNT(*) AS "count_all", "media_assets"."status" AS "media_assets_status" FROM "media_assets" GROUP BY
  calls=194942 mean=0.45ms total=87425.3ms | SELECT "media_assets".* FROM "media_assets" WHERE "media_assets"."status" = $1 ORDER BY "media_assets"."update
  calls=127562 mean=0.59ms total=75595.44ms | SELECT COUNT(*) FROM "media_assets" WHERE "media_assets"."content_sha256" IS NOT NULL
  calls=25841 mean=2.59ms total=66953.84ms | SELECT DISTINCT ON (media_asset_id) media_asset_events.* FROM "media_asset_events" WHERE "media_asset_events".
  calls=127562 mean=0.46ms total=58672.81ms | SELECT COUNT(*) FROM "media_assets" WHERE "media_assets"."content_sha256" IS NULL AND "media_assets"."duplicat
  calls=60339 mean=0.83ms total=49994.69ms | SELECT "media_assets".* FROM "media_assets" WHERE "media_assets"."status" = $1 ORDER BY "media_assets"."update
  calls=471492 mean=0.09ms total=41416.05ms | SELECT "media_assets".* FROM "media_assets" WHERE "media_assets"."media_target_id" = $1 AND "media_assets"."st
=== PG_LOCKS SUMMARY ===
  mode=AccessShareLock granted=true count=1
  mode=ExclusiveLock granted=true count=1
=== ACTIVERECORD CALLBACKS ===
MODEL Ahoy::Event:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL Ahoy::Visit:
  validate: before:cant_modify_encrypted_attributes_when_frozen, before:validate_associated_records_for_events
  save: around:around_save_collection_association
MODEL DailyActivityReport:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL EditorialReview:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL MediaAsset:
  validate: before:cant_modify_encrypted_attributes_when_frozen, before:aasm_validate_states, before:validate_associated_records_for_superseded_assets, before:validate_associated_records_for_media_asset_events, before:validate_associated_records_for_media_asset_versions, before:validate_associated_records_for_chunks, before:#<Proc:0x000000010f6ecc00 /Users/mike/.local/share/mise/installs/ruby/4.0.10/lib/ruby/gems/4.0.0/gems/neighbor-1.2.0/lib/neighbor/model.rb:42>
  save: around:around_save_collection_association
MODEL MediaAssetChunk:
  validate: before:cant_modify_encrypted_attributes_when_frozen, before:#<Proc:0x000000010f723368 /Users/mike/.local/share/mise/installs/ruby/4.0.10/lib/ruby/gems/4.0.0/gems/neighbor-1.2.0/lib/neighbor/model.rb:42>
MODEL MediaAssetEvent:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL MediaAssetVersion:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL MediaTarget:
  validate: before:cant_modify_encrypted_attributes_when_frozen, before:validate_associated_records_for_media_assets
  save: around:around_save_collection_association
MODEL PanoramicObservation:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL PanoramicRun:
  validate: before:cant_modify_encrypted_attributes_when_frozen, before:validate_associated_records_for_child_runs, before:validate_associated_records_for_baseline_dependents, before:validate_associated_records_for_panoramic_observations
  save: around:around_save_collection_association
MODEL PanoramicSloEvaluation:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL PipelineError:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL TranscriptionJob:
  validate: before:cant_modify_encrypted_attributes_when_frozen, before:source_present
MODEL YoutubePlaylist:
  validate: before:cant_modify_encrypted_attributes_when_frozen
MODEL YoutubeVideo:
  validate: before:cant_modify_encrypted_attributes_when_frozen, before:validate_associated_records_for_snapshots
  save: around:around_save_collection_association
MODEL YoutubeVideoSnapshot:
  validate: before:cant_modify_encrypted_attributes_when_frozen
```
