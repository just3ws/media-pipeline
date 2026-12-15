# 05. API, Event, Strong Parameters, and Job Contracts

This chapter documents every HTTP route, GraphQL endpoint, `ActionController::Parameters` strong-parameter rule, webhook/CSRF boundary, and Solid Queue background job contract across `media-pipeline` and `Ztranscribe::Engine`.

## Strong Parameters Matrix (By Controller Action)

| Controller & Action | Source Line | Required Key | Permitted Scalars / Nested Structures |
| :--- | :--- | :--- | :--- |
| `MediaAssetsController#update` (`media_asset_params`) | `app/controllers/media_assets_controller.rb:468-488` | `:media_asset` | `:title`, `:description`, `:privacy`, `:evergreen_candidate`, `:media_target_id`, `:social_copy`, `:publication_notes`, `:lessons_learned`, `:transcript_text`, `:published_at`, `:tags_list`, `tags: []` |
| `MediaAssetsController#complete_editorial_review` (`editorial_review_params`) | `app/controllers/media_assets_controller.rb:490-493` | `:editorial_review` | `:decision`, `:recording_quality`, `:consent_status`, `:rights_status`, `:sensitive_content_status`, `:metadata_approved`, `:rationale` |
| `MediaAssetsController#bypass_publication_guard` (`guard_override_params`) | `app/controllers/media_assets_controller.rb:495-497` | `:guard` (fetch default) | `:rule`, `:rationale` |
| `EpisodeSourcesController#add_code_file` | `app/controllers/episode_sources_controller.rb:70` | `:code_file` | `:expected_snapshot_id`, `:path`, `:start_line`, `:end_line` |
| `EpisodeSourcesController#content_review` | `app/controllers/episode_sources_controller.rb:87` | `:content_review` | `:content_sha256`, `:decision`, `:hold_code` |
| `EpisodeSourcesController#review` | `app/controllers/episode_sources_controller.rb:104` | `:review` | `:expected_snapshot_id`, `:decision`, `:visibility`, `:rights`, `:consent`, `:hold_code` |
| `EpisodeWorkbenchController#create` | `app/controllers/episode_workbench_controller.rb:14` | `:workbench` | `:question`, `:seed`, `:topics`, `:limit`, `:include_source_ids`, `:exclude_source_ids`, `kinds: []` |
| `EpisodeWorkbenchController#review` | `app/controllers/episode_workbench_controller.rb:58` | `:review` | `:result_sha256`, `:decision` |
| `EpisodeWorkbenchController#review_package` | `app/controllers/episode_workbench_controller.rb:94` | `:review` | `:package_sha256`, `:decision`, `:review_type`, `:claim_id`, `:confirmed` |
| `EpisodeWorkbenchController#revise_package` | `app/controllers/episode_workbench_controller.rb:141` | `:revision` | `:package_sha256`, `:article_content`, `:script_content` |
| `GraphqlController#execute` | `app/controllers/graphql_controller.rb:4-9` | CSRF skipped | `:query`, `:variables`, `:operationName` (type-checked by `MediaPipelineSchema`) |
| `OperationsController` (CLI/API deck) | `app/controllers/operations_controller.rb:4-203` | CSRF skipped on selected actions | `:id`, `:date`, `:filename`, `:file_path`, `:target_slug` |

## Complete Controller Action and Parameter Introspection

```text
=== app/controllers/admin/operations_controller.rb ===
  L4: class OperationsController < ApplicationController
  L5: def index
  L11: def stage_drive
  L21: def sweep_corrupt
  L26: def sweep_ephemerality
  L31: def publish_next
  L37: def clear_failed_jobs
  L46: def rotate_logs
  L57: def run_doctor
=== app/controllers/ahoy_dashboard_controller.rb ===
  L3: class AhoyDashboardController < ApplicationController
  L4: def index
  L31: @filter_trace_id = params[:trace_id].presence
  L32: @filter_visit_token = params[:visit_token].presence
=== app/controllers/api_controller.rb ===
  L3: class ApiController < ApplicationController
  L4: def status
  L8: def capabilities
  L12: def datalake
  L13: limit = params[:limit].present? ? params[:limit].to_i : 20
  L17: def drift
  L18: limit = params[:limit].present? ? params[:limit].to_i : 50
  L19: render json: PipelineInquiryService.drift(target: params[:target].presence, limit: limit)
  L22: def plan
  L23: include_captions = params[:include_captions].nil? ? true : ActiveModel::Type::Boolean.new.cast(params[:include_captions])
  L24: render json: PipelineInquiryService.plan(include_captions: include_captions, target: params[:target].presence)
  L27: def taxonomy
  L31: def youtube_requests
  L32: limit = params[:limit].present? ? [params[:limit].to_i, 100].min : 25
  L34: days = params[:days].present? ? [params[:days].to_i, 90].min : 7
  L36: operation = params[:operation].presence
  L37: error_only = ActiveModel::Type::Boolean.new.cast(params[:errors] || params[:error_only])
  L53: def reports
  L54: limit = params[:limit].present? ? [params[:limit].to_i, 90].min : 14
  L62: def report_detail
  L63: target_date = if params[:date].present?
  L64: Date.parse(params[:date].to_s) rescue Date.current
  L72: def report_compare
  L73: ids = Array(params[:ids]).flat_map { |v| v.to_s.split(",") }.map(&:strip).reject(&:blank?)
=== app/controllers/application_controller.rb ===
  L1: class ApplicationController < ActionController::Base
  L8: before_action :attach_ahoy_otel_context
  L9: after_action :track_cockpit_page_view
  L13: def attach_ahoy_otel_context
  L28: def track_cockpit_page_view
=== app/controllers/backlog_controller.rb ===
  L3: class BacklogController < ApplicationController
  L4: def index
  L5: @label_filter = params[:label].presence
=== app/controllers/dashboard_controller.rb ===
  L3: class DashboardController < ApplicationController
  L4: def index
  L102: def calculate_audit_score
  L110: def load_recurring_schedules
  L125: def load_delayed_release_assets
  L142: def load_pending_queue_assets
=== app/controllers/episode_sources_controller.rb ===
  L3: class EpisodeSourcesController < ApplicationController
  L6: def index
  L16: @status = %w[candidate held approved removed all].include?(params[:status]) ? params[:status] : "candidate"
  L17: @kind = params[:kind].to_s
  L18: @page = [params[:page].to_i, 1].max
  L22: if params[:search].present?
  L23: needle = params[:search].strip.downcase
  L37: def show
  L41: entry["source_id"] == params[:id] && entry["eligibility"] == "approved" && entry["visibility"] == "public"
  L55: def retrieve
  L57: source_id: params[:id], catalog: EpisodeSourceCatalogStore.read
  L60: redirect_to episode_source_path(params[:id]), notice: "Content was pattern-screened and stored for human review. No-pattern results are not privacy clearance."
  L69: def add_code_file
  L70: input = params.require(:code_file).permit(:expected_snapshot_id, :path, :start_line, :end_line)
  L72: repository_source_id: params[:id], path: input[:path],
  L80: redirect_to episode_source_path(params[:id]), alert: "File candidate was not added (#{result.error_code || "invalid_code_locator"})."
  L83: redirect_to episode_source_path(params[:id]), alert: "File candidate was not added (invalid_code_locator)."
  L86: def content_review
  L87: input = params.require(:content_review).permit(:content_sha256, :decision, :hold_code)
  L89: source_id: params[:id],
  L95: redirect_to episode_source_path(params[:id]), notice: "Content review recorded as local_operator for this exact content hash."
  L97: redirect_to episode_source_path(params[:id]), alert: "Content review was not saved (#{result.error_code || "review_failed"})."
  L100: redirect_to episode_source_path(params[:id]), alert: "Content review was not saved (invalid_review)."
  L103: def review
  L104: review_input = params.require(:review).permit(:expected_snapshot_id, :decision, :visibility, :rights, :consent, :hold_code)
  L106: source_id: params[:id],
  L118: redirect_to episode_sources_path(status: params[:status].presence || "candidate"), alert: "Source review was not saved (#{result.error_code || "review_failed"}). Refresh the catalog and try again."
  L126: def current_catalog_source
  L128: source = catalog.fetch("sources").find { |entry| entry["source_id"] == params[:id] }
=== app/controllers/episode_workbench_controller.rb ===
  L7: class EpisodeWorkbenchController < ApplicationController
  L8: def index
  L13: def create
  L14: input = params.require(:workbench).permit(:question, :seed, :topics, :limit, :include_source_ids, :exclude_source_ids, kinds: [])
  L47: def show_run
  L48: @run = EpisodeResearchRunStore.new.read(params[:id])
  L57: def review
  L58: input = params.require(:review).permit(:result_sha256, :decision)
  L60: run_id: params[:id], expected_result_sha256: input[:result_sha256], decision: input[:decision]
  L66: redirect_to episode_workbench_run_path(params[:id]), notice: notice
  L68: redirect_to episode_workbench_run_path(params[:id]), alert: "Candidate review was not saved (stale_or_invalid_review)."
  L71: redirect_to episode_workbench_run_path(params[:id]), alert: "Candidate review was not saved (invalid_review)."
  L74: def create_package
  L75: result = EpisodePackageDraftService.new.build(run_id: params[:id])
  L80: redirect_to episode_workbench_run_path(params[:id]), alert: "Package draft held (#{result.error_code})."
  L84: def show_package
  L85: @record = EpisodePackageDraftStore.new.read(params[:id])
  L93: def review_package
  L94: input = params.require(:review).permit(:package_sha256, :decision, :review_type, :claim_id, :confirmed)
  L97: package_id: params[:id], expected_package_sha256: input[:package_sha256]
  L100: redirect_to episode_workbench_package_path(params[:id]),
  L103: redirect_to episode_workbench_package_path(params[:id]),
  L112: package_id: params[:id],
  L118: package_id: params[:id], expected_package_sha256: input[:package_sha256],
  L124: updated = store.read(params[:id])
  L132: redirect_to episode_workbench_package_path(params[:id]), notice: notice
  L134: redirect_to episode_workbench_package_path(params[:id]), alert: "Package review was not saved (stale_or_invalid_review)."
  L137: redirect_to episode_workbench_package_path(params[:id]), alert: "Package review was not saved (invalid_review)."
  L140: def revise_package
  L141: input = params.require(:revision).permit(:package_sha256, :article_content, :script_content)
  L143: package_id: params[:id], expected_package_sha256: input[:package_sha256],
  L147: redirect_to episode_workbench_package_path(params[:id]),
  L150: redirect_to episode_workbench_package_path(params[:id]),
  L154: redirect_to episode_workbench_package_path(params[:id]), alert: "Revision was not saved (invalid_revision)."
  L159: def load_page_data
  L172: def default_attempt
  L177: def catalog_sources(source_ids)
=== app/controllers/errors_controller.rb ===
  L3: class ErrorsController < ApplicationController
  L4: def index
  L5: @show_resolved = params[:status] == "resolved"
  L12: def resolve
  L13: error = PipelineError.find(params[:id])
  L18: def reopen
  L19: error = PipelineError.find(params[:id])
=== app/controllers/graphql_controller.rb ===
  L3: class GraphqlController < ApplicationController
  L4: skip_before_action :verify_authenticity_token
  L6: def execute
  L7: variables = prepare_variables(params[:variables])
  L8: query = params[:query]
  L9: operation_name = params[:operationName]
  L24: def prepare_variables(variables_param)
  L43: def handle_error_in_development(e)
=== app/controllers/intelligence_controller.rb ===
  L3: class IntelligenceController < ApplicationController
  L4: def search
  L5: query = params[:q].presence || params[:query]
  L6: limit = (params[:limit] || 15).to_i
  L7: target_id = params[:target_id].presence
  L17: def timeline
  L18: topics = params[:topics].presence || params[:q].presence || params[:query]
  L21: target_id: params[:target_id].presence,
  L22: target_slug: params[:target].presence,
  L23: from: params[:from].presence,
  L24: to: params[:to].presence,
  L25: max_distance: params[:max_distance].presence,
  L26: limit: (params[:limit] || TranscriptTimelineService::DEFAULT_LIMIT).to_i,
  L27: include_overlaps: params[:include_overlaps].to_s == "true"
  L32: def palette
  L33: q = params[:q].to_s.strip
  L46: def ask
  L47: question = params[:q].presence || params[:question]
  L48: target_id = params[:target_id].presence
  L65: def palette_assets(query)
  L94: def palette_targets(query)
  L110: def palette_moments(query)
=== app/controllers/live_stream_controller.rb ===
  L3: class LiveStreamController < ApplicationController
  L6: def stream
=== app/controllers/media_assets_controller.rb ===
  L6: class MediaAssetsController < ApplicationController
  L7: before_action :set_media_asset, only: [:recover_interruption, :reprocess, :cancel, :complete_cancel_after_upload, :restore, :show, :edit, :update, :propagate, :verify_sync, :set_privacy, :mark_duplicate, :toggle_evergreen, :complete_editorial_review, :mike_said_so_override, :bypass_publication_guard, :sync_captions, :sync_playlist, :refresh_stats, :reveal_source, :thumbnail, :screencap, :refresh_screencaps]
  L9: def recover_interruption
  L16: def reprocess
  L17: @media_asset.reprocess_by_operator!(stage: params.fetch(:stage, "metadata"))
  L23: def cancel
  L30: def restore
  L37: def complete_cancel_after_upload
  L44: def index
  L46: @scope = @scope.where(status: params[:status]) if params[:status].present?
  L48: if params[:target].present?
  L49: target = MediaTarget.find_by(slug: params[:target])
  L53: if params[:search].present?
  L54: search = params[:search].strip
  L62: @scope = @scope.where.not(transcript_text: [nil, ""]) if params[:transcript] == "present"
  L63: @scope = @scope.where(transcript_text: [nil, ""]) if params[:transcript] == "missing"
  L64: if params[:transcript] == "unverified"
  L67: @scope = @scope.where(evergreen_candidate: true, evergreen: false) if params[:evergreen] == "candidate"
  L68: @scope = @scope.where(evergreen: true) if params[:evergreen] == "pinned"
  L91: def show
  L112: def bypass_publication_guard
  L115: rule: guard_override_params.fetch(:rule, ""),
  L116: rationale: guard_override_params.fetch(:rationale, "")
  L123: def edit
  L127: def complete_editorial_review
  L134: def mike_said_so_override
  L136: confirmation: params[:confirmation],
  L137: rationale: params[:rationale],
  L138: operator: params[:operator].presence || "mike@just3ws.com",
  L140: scope: params[:scope].presence || "all"
  L147: def update
  L155: commit_action = params[:commit_action].presence || (params[:commit]&.include?("Push") ? "save_and_push" : "save_local")
  L193: def propagate
  L209: def verify_sync
  L220: def set_privacy
  L221: new_privacy = params[:privacy].to_s.downcase
  L242: def mark_duplicate
  L243: canonical_asset = MediaAsset.find_by(id: params[:canonical_asset_id], media_target_id: @media_asset.media_target_id)
  L257: def toggle_evergreen
  L258: target_state = params.key?(:evergreen) ? ActiveModel::Type::Boolean.new.cast(params[:evergreen]) : !@media_asset.evergreen?
  L278: def sync_captions
  L298: def sync_playlist
  L305: target_playlist = params[:playlist_id].presence || @media_asset.youtube_playlist_id.presence || @media_asset.media_target&.playlist_id
  L320: def refresh_stats
  L340: def reveal_source
  L368: def jump
  L369: target_id = params[:id].to_i
  L373: redirect_back fallback_location: media_assets_path, alert: "Media asset ##{params[:id]} not found."
  L377: def thumbnail
  L382: def screencap
  L383: slot = params[:slot].to_i
  L397: def refresh_screencaps
  L413: def render_cached_frame(filename, timestamp_seconds)
  L417: FileUtils.rm_f(frame_path) if params[:refresh].present? || (File.file?(frame_path) && File.size(frame_path).zero?)
  L439: def source_location_roots
  L445: def nearest_existing_source_directory(path, allowed_root)
  L458: def resolved_source_location_within_root?(path, allowed_root)
  L464: def set_media_asset
  L465: @media_asset = MediaAsset.find(params[:id])
  L468: def media_asset_params
  L469: p = params.require(:media_asset).permit(
  L490: def editorial_review_params
  L491: params.require(:editorial_review).permit(:decision, :recording_quality, :consent_status,
  L495: def guard_override_params
  L496: params.fetch(:guard, ActionController::Parameters.new).permit(:rule, :rationale)
  L499: def youtube_metadata_changed?(prev)
  L506: def generate_tsv(records)
=== app/controllers/operations_controller.rb ===
  L3: class OperationsController < ApplicationController
  L4: skip_before_action :verify_authenticity_token, only: [
  L10: def scan
  L18: def pause
  L28: def resume
  L38: def generate_report
  L39: target_date = if params[:date].present?
  L40: Date.parse(params[:date].to_s) rescue Date.current
  L51: def sync_datalake
  L64: def requeue
  L65: asset = MediaAsset.find(params[:id])
  L97: def requeue_all_failed
  L114: def enqueue_staged
  L116: filename: params[:filename],
  L117: file_path: params[:file_path],
  L118: target_slug: params[:target_slug]
  L131: def enqueue_all_staged
  L132: result = StagingPromotionService.promote_all(target_slug: params[:target_slug])
  L145: def staged_report
  L147: filename: params[:filename],
  L148: file_path: params[:file_path],
  L149: target_slug: params[:target_slug]
  L158: def asset_report
  L159: asset = MediaAsset.includes(:media_target, :media_asset_events).find(params[:id])
  L195: def sync_targets
  L203: def verify_all_sync
=== app/controllers/panoramic_controller.rb ===
  L3: class PanoramicController < ApplicationController
  L6: def index
  L18: def compare
  L20: return unless params[:baseline_run_id].present? && params[:candidate_run_id].present?
  L23: baseline_run_id: params[:baseline_run_id],
  L24: candidate_run_id: params[:candidate_run_id]
  L34: def diagram
  L35: requested_id = params[:flow_id].presence || params[:flow].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
  L47: def ztranscribe
  L60: def atlas
  L68: def flow_bpmn
  L69: requested_id = params[:flow_id].presence || params[:flow].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
  L78: def diagram_svg
  L79: requested_id = params[:flow_id].presence || params[:flow].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
  L81: nested = ActiveModel::Type::Boolean.new.cast(params[:nested]) || false
  L86: def ztranscribe_diagram_svg
  L91: def run_diagram_svg
  L92: run_id = params[:run_id].to_s
  L98: nested = ActiveModel::Type::Boolean.new.cast(params[:nested]) || false
  L103: def show
  L104: @run_id = params[:run_id].to_s
  L149: def started_flow_id
  L153: def checkpoint_conformance(points, definition)
  L176: def run_status
  L193: def derive_checkpoint_durations!(points)
=== app/controllers/reports_controller.rb ===
  L5: class ReportsController < ApplicationController
  L6: def index
  L8: scope = scope.where(report_kind: params[:kind]) if DailyActivityReport::REPORT_KINDS.include?(params[:kind])
  L9: scope = scope.where(status: params[:status]) if DailyActivityReport::STATUSES.include?(params[:status])
  L10: scope = scope.where(trigger: params[:trigger]) if DailyActivityReport::TRIGGERS.include?(params[:trigger])
  L11: if params[:q].present?
  L12: term = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].strip)}%"
  L26: def show
  L27: @report = if params[:id].to_s.match?(/\A\d+\z/)
  L28: DailyActivityReport.find(params[:id])
  L30: DailyActivityReport.daily.find_by!(report_date: Date.parse(params[:id].to_s))
  L52: def exceptions
  L53: @report = if params[:report_id].present?
  L54: DailyActivityReport.find(params[:report_id])
  L63: def compare
  L65: ids = Array(params[:ids]).flat_map { |v| v.to_s.split(",") }.map(&:strip).reject(&:blank?)
  L70: elsif @available_reports.size >= 2 && params[:ids].blank?
  L83: def generate
  L86: series_slug = params[:series_slug].presence
  L88: report = case params[:preset].to_s
  L106: started_at = zone.parse(params[:started_at].to_s)
  L107: ended_at = zone.parse(params[:ended_at].to_s)
  L114: target_date = params[:date].present? ? Date.parse(params[:date].to_s) : Date.current
  L121: def mark_patreon_published
  L122: PatreonCompanionPostService.mark_published!(params[:file_name], patreon_url: params[:patreon_url])
  L123: redirect_back fallback_location: reports_path, notice: "Marked Patreon draft #{File.basename(params[:file_name].to_s)} as published."
  L128: def destroy
  L129: report = DailyActivityReport.find(params[:id])
  L140: def build_csv(report)
=== app/controllers/transcriptions_controller.rb ===
  L5: class TranscriptionsController < ApplicationController
  L6: def index
  L11: def preflight
  L12: if params[:file].present?
  L13: result = TranscriptionPreflightService.preflight(file_path: params[:file].tempfile.path)
  L14: elsif params[:source_url].present?
  L15: result = TranscriptionPreflightService.preflight(source_url: params[:source_url].to_s.strip)
  L16: elsif params[:description].present?
  L18: title: params[:title].to_s,
  L19: description: params[:description].to_s
  L20: ).merge(title: params[:title].to_s, description: params[:description].to_s)
  L30: def create
  L43: def show
  L44: job_record = TranscriptionJob.find(params[:id])
  L48: def update
  L49: job_record = TranscriptionJob.find(params[:id])
  L51: updates[:transcript_text] = params[:transcript_text] if params.key?(:transcript_text)
  L52: updates[:tags] = parse_tags(params[:tags]) if params.key?(:tags)
  L53: updates[:title] = params[:title] if params.key?(:title)
  L60: def build_create_attrs
  L61: uploaded = params[:file]
  L67: source_url: source_kind == "url" ? params[:source_url].to_s.strip : nil,
  L70: title: params[:title].presence,
  L71: fetched_description: params[:fetched_description].presence,
  L72: training_guidance: params[:training_guidance].presence,
  L73: tags: parse_tags(params[:tags]),
  L74: whisper_profile: params[:whisper_profile].presence || "max-accuracy",
  L75: diarize: ActiveModel::Type::Boolean.new.cast(params[:diarize]) || false,
  L76: summarize: ActiveModel::Type::Boolean.new.cast(params[:summarize]) || false,
  L77: archive_mode: params[:archive_mode].presence || "none"
  L81: def save_temp_upload(uploaded)
  L90: def parse_tags(raw)
  L98: def serialize_job(job_record, include_transcript: false)
=== engines/ztranscribe/app/controllers/ztranscribe/api/v1/transcriptions_controller.rb ===
  L6: class TranscriptionsController < ApplicationController
  L9: def show_by_source
  L10: source_id = params[:source_id].to_s
  L59: def serialize_run(run)
  L63: params_hash = run.run_params.to_h
=== engines/ztranscribe/app/controllers/ztranscribe/application_controller.rb ===
  L4: class ApplicationController < ::ApplicationController
=== engines/ztranscribe/app/controllers/ztranscribe/transcriptions_controller.rb ===
  L9: class TranscriptionsController < ApplicationController
  L10: before_action :load_source, only: %i[
  L15: def index
  L16: @source_query = params[:source_id].to_s.strip
  L20: @running = @sources.any?(&:in_flight?) && params[:live] != "0"
  L35: def create_known_term
  L36: canonical = params[:canonical].to_s.strip
  L37: heard = params[:heard].to_s.strip
  L43: category = KnownTerm::CATEGORIES.include?(params[:category]) ? params[:category] : "jargon"
  L44: tags = params[:tags].to_s.split(",").map(&:strip).reject(&:empty?)
  L50: def show_by_source
  L51: source_id = params[:source_id].to_s.strip
  L59: primer_text: params[:primer_text],
  L60: tags: params[:tags]
  L64: def create
  L65: url = params[:url].to_s.strip
  L76: source_updates[:primer_text] = params[:primer_text].to_s.strip if params[:primer_text].present?
  L77: source_tags = params[:tags].to_s.split(",").map(&:strip).reject(&:empty?).uniq
  L91: def show
  L96: @stage = MediaSource::STAGE_ORDER.include?(params[:stage]) ? params[:stage] : "raw"
  L100: @stage_corrections = (@stage == "cleaned" && run&.run_params) ? Array(run.run_params["corrections"]) : []
  L101: @running = @source.in_flight? && params[:live] != "0"
  L105: @error_log = (params[:debug] && @pipeline_error) ? worker_log_tail(@pipeline_error[:id]) : nil
  L116: def learn_term
  L117: heard = params[:heard].to_s.strip
  L118: canonical = params[:canonical].to_s.strip.presence || heard
  L119: category = KnownTerm::CATEGORIES.include?(params[:category]) ? params[:category] : "jargon"
  L120: tags = params[:tags].to_s.split(",").map(&:strip).reject(&:empty?)
  L123: redirect_to transcription_path(@source.id, stage: params[:stage].presence || "raw")
  L126: def triage_doubts
  L159: def save_distilled
  L163: text = params[:content].to_s
  L173: def promote
  L206: def cancel
  L213: def retry
  L219: def update_primer
  L220: tags = params[:tags].to_s.split(",").map(&:strip).reject(&:empty?)
  L221: @source.update!(primer_text: params[:primer_text].to_s.strip, tags: tags)
  L222: if params[:rerun].present?
  L232: def map_speaker
  L233: key = params[:speaker_key].to_s.strip
  L234: name = params[:speaker_name].to_s.strip
  L243: def extract_moment
  L246: "start_sec" => params[:start_sec].to_i,
  L247: "end_sec" => params[:end_sec].to_i,
  L248: "kind" => params[:kind],
  L249: "title" => params[:title]
  L255: fingerprint: Digest::MD5.hexdigest("extract_moment-#{@source.id}-#{params[:start_sec]}-#{params[:end_sec]}")
  L257: flash[:notice] = "Extraction queued for #{params[:title]}"
  L261: def purge
  L273: def load_source
  L274: @source = MediaSource.includes(:pipeline_runs).find_by(id: params[:id])
  L278: def safe_subsystem_health
  L284: def requeue_ingest(source)
  L298: def source_jobs(id)
  L303: def retention_dir(source)
  L308: def purge_dir(dir, id)
  L317: def pipeline_error
  L338: def load_doubts
  L354: def worker_log_tail(job_id = nil, lines: 80)
  L368: def capture_metadata(url)
  L381: def upsert_source(info)
  L407: def read_artifact(run)
```

## GraphQL Schema Contract (`app/graphql/`)

- **Endpoint:** `POST /graphql` (`config/routes.rb:31`), GraphiQL IDE at `/graphiql` in development (`config/routes.rb:2-4`).
- **Schema:** `MediaPipelineSchema` (`app/graphql/media_pipeline_schema.rb`).
- **Types:** `QueryType`, `MutationType`, `MediaAssetType`, `MediaTargetType`, `PipelineStatusType`, `QueueMetricsType`, `NodeType`.
- **Mutations:** `RetryAsset`, `SyncTargets`, `TriggerScan`, `UpdateMediaAsset` (`app/graphql/mutations/`).

## Complete HTTP Routes Table (`bin/rails routes`)

```text
Routes for application:
                                  Prefix Verb     URI Pattern                                              Controller#Action
                          graphiql_rails          /graphiql                                                GraphiQL::Rails::Engine {graphql_path: "/graphql"}
                                 pg_hero          /pghero                                                  PgHero::Engine
                          ahoy_dashboard GET      /ahoy(.:format)                                          ahoy_dashboard#index
                               analytics GET      /analytics(.:format)                                     redirect(301, /ahoy)
                                 backlog GET      /backlog(.:format)                                       backlog#index
                        admin_operations GET      /admin/operations(.:format)                              admin/operations#index
                       admin_stage_drive POST     /admin/operations/stage_drive(.:format)                  admin/operations#stage_drive
                     admin_sweep_corrupt POST     /admin/operations/sweep_corrupt(.:format)                admin/operations#sweep_corrupt
                admin_sweep_ephemerality POST     /admin/operations/sweep_ephemerality(.:format)           admin/operations#sweep_ephemerality
                      admin_publish_next POST     /admin/operations/publish_next(.:format)                 admin/operations#publish_next
                 admin_clear_failed_jobs POST     /admin/operations/clear_failed_jobs(.:format)            admin/operations#clear_failed_jobs
                       admin_rotate_logs POST     /admin/operations/rotate_logs(.:format)                  admin/operations#rotate_logs
                        admin_run_doctor POST     /admin/operations/run_doctor(.:format)                   admin/operations#run_doctor
                                   admin GET      /admin(.:format)                                         redirect(301, /admin/operations)
                           resolve_error POST     /errors/:id/resolve(.:format)                            errors#resolve
                            reopen_error POST     /errors/:id/reopen(.:format)                             errors#reopen
                                  errors GET      /errors(.:format)                                        errors#index
                                 graphql POST     /graphql(.:format)                                       graphql#execute
                             jobs_failed GET      /jobs/failed(.:format)                                   redirect(301, /jobs/failed/jobs)
                    mission_control_jobs          /jobs                                                    MissionControl::Jobs::Engine
                             ztranscribe          /ztranscribe                                             Ztranscribe::Engine
                               panoramic GET      /panoramic(.:format)                                     panoramic#index
                   panoramic_diagram_svg GET      /panoramic/diagram.svg(.:format)                         panoramic#diagram_svg {format: :svg}
                       panoramic_diagram GET      /panoramic/diagram(.:format)                             panoramic#diagram
                         panoramic_atlas GET      /panoramic/atlas(.:format)                               panoramic#atlas
       panoramic_ztranscribe_diagram_svg GET      /panoramic/ztranscribe/diagram.svg(.:format)             panoramic#ztranscribe_diagram_svg {format: :svg}
                   panoramic_ztranscribe GET      /panoramic/ztranscribe(.:format)                         panoramic#ztranscribe
                     panoramic_flow_bpmn GET      /panoramic/flow.bpmn(.:format)                           panoramic#flow_bpmn
                       panoramic_compare GET      /panoramic/compare(.:format)                             panoramic#compare
               panoramic_run_diagram_svg GET      /panoramic/:run_id/diagram.svg(.:format)                 panoramic#run_diagram_svg {format: :svg}
                           panoramic_run GET      /panoramic/:run_id(.:format)                             panoramic#show
                preflight_transcriptions POST     /transcriptions/preflight(.:format)                      transcriptions#preflight
                          transcriptions GET      /transcriptions(.:format)                                transcriptions#index
                                         POST     /transcriptions(.:format)                                transcriptions#create
                           transcription GET      /transcriptions/:id(.:format)                            transcriptions#show
                                         PATCH    /transcriptions/:id(.:format)                            transcriptions#update
                                         PUT      /transcriptions/:id(.:format)                            transcriptions#update
        recover_interruption_media_asset POST     /media_assets/:id/recover_interruption(.:format)         media_assets#recover_interruption
                   reprocess_media_asset POST     /media_assets/:id/reprocess(.:format)                    media_assets#reprocess
                      cancel_media_asset POST     /media_assets/:id/cancel(.:format)                       media_assets#cancel
complete_cancel_after_upload_media_asset POST     /media_assets/:id/complete_cancel_after_upload(.:format) media_assets#complete_cancel_after_upload
                     restore_media_asset POST     /media_assets/:id/restore(.:format)                      media_assets#restore
                   propagate_media_asset POST     /media_assets/:id/propagate(.:format)                    media_assets#propagate
                 verify_sync_media_asset POST     /media_assets/:id/verify_sync(.:format)                  media_assets#verify_sync
                 set_privacy_media_asset POST     /media_assets/:id/set_privacy(.:format)                  media_assets#set_privacy
              mark_duplicate_media_asset POST     /media_assets/:id/mark_duplicate(.:format)               media_assets#mark_duplicate
            toggle_evergreen_media_asset POST     /media_assets/:id/toggle_evergreen(.:format)             media_assets#toggle_evergreen
   complete_editorial_review_media_asset POST     /media_assets/:id/complete_editorial_review(.:format)    media_assets#complete_editorial_review
       mike_said_so_override_media_asset POST     /media_assets/:id/mike_said_so_override(.:format)        media_assets#mike_said_so_override
    bypass_publication_guard_media_asset POST     /media_assets/:id/bypass_publication_guard(.:format)     media_assets#bypass_publication_guard
               sync_captions_media_asset POST     /media_assets/:id/sync_captions(.:format)                media_assets#sync_captions
               sync_playlist_media_asset POST     /media_assets/:id/sync_playlist(.:format)                media_assets#sync_playlist
               refresh_stats_media_asset POST     /media_assets/:id/refresh_stats(.:format)                media_assets#refresh_stats
               reveal_source_media_asset POST     /media_assets/:id/reveal_source(.:format)                media_assets#reveal_source
                   thumbnail_media_asset GET      /media_assets/:id/thumbnail(.:format)                    media_assets#thumbnail
                   screencap_media_asset GET      /media_assets/:id/screencap(.:format)                    media_assets#screencap
          refresh_screencaps_media_asset POST     /media_assets/:id/refresh_screencaps(.:format)           media_assets#refresh_screencaps
                       jump_media_assets GET      /media_assets/jump(.:format)                             media_assets#jump
                            media_assets GET      /media_assets(.:format)                                  media_assets#index
                        edit_media_asset GET      /media_assets/:id/edit(.:format)                         media_assets#edit
                             media_asset GET      /media_assets/:id(.:format)                              media_assets#show
                                         PATCH    /media_assets/:id(.:format)                              media_assets#update
                                         PUT      /media_assets/:id(.:format)                              media_assets#update
                   review_episode_source POST     /episode_sources/:id/review(.:format)                    episode_sources#review
                 retrieve_episode_source POST     /episode_sources/:id/retrieve(.:format)                  episode_sources#retrieve
            add_code_file_episode_source POST     /episode_sources/:id/add_code_file(.:format)             episode_sources#add_code_file
           content_review_episode_source POST     /episode_sources/:id/content_review(.:format)            episode_sources#content_review
                         episode_sources GET      /episode_sources(.:format)                               episode_sources#index
                          episode_source GET      /episode_sources/:id(.:format)                           episode_sources#show
                       episode_workbench GET      /episode_workbench(.:format)                             episode_workbench#index
              research_episode_workbench POST     /episode_workbench/research(.:format)                    episode_workbench#create
                   episode_workbench_run GET      /episode_workbench/runs/:id(.:format)                    episode_workbench#show_run
            review_episode_workbench_run POST     /episode_workbench/runs/:id/review(.:format)             episode_workbench#review
             draft_episode_workbench_run POST     /episode_workbench/runs/:id/package(.:format)            episode_workbench#create_package
               episode_workbench_package GET      /episode_workbench/packages/:id(.:format)                episode_workbench#show_package
        review_episode_workbench_package POST     /episode_workbench/packages/:id/review(.:format)         episode_workbench#review_package
        revise_episode_workbench_package POST     /episode_workbench/packages/:id/revise(.:format)         episode_workbench#revise_package
                             live_stream GET      /live/stream(.:format)                                   live_stream#stream
                              api_status GET      /api/status(.:format)                                    api#status
                        api_capabilities GET      /api/capabilities(.:format)                              api#capabilities
                            api_datalake GET      /api/datalake(.:format)                                  api#datalake
                               api_drift GET      /api/drift(.:format)                                     api#drift
                                api_plan GET      /api/plan(.:format)                                      api#plan
                            api_taxonomy GET      /api/taxonomy(.:format)                                  api#taxonomy
                                         GET      /.well-known/media-pipeline-capabilities.json(.:format)  api#capabilities
                    api_youtube_requests GET      /api/youtube_requests(.:format)                          api#youtube_requests
                             api_reports GET      /api/reports(.:format)                                   api#reports
                     api_reports_compare GET      /api/reports/compare(.:format)                           api#report_compare
                                         GET      /api/reports/:date(.:format)                             api#report_detail
                              api_search GET      /api/search(.:format)                                    intelligence#search
                            api_timeline GET      /api/timeline(.:format)                                  intelligence#timeline
                             api_palette GET      /api/palette(.:format)                                   intelligence#palette
                                 api_ask GET|POST /api/ask(.:format)                                       intelligence#ask
                         operations_scan POST     /operations/scan(.:format)                               operations#scan
                        operations_pause POST     /operations/pause(.:format)                              operations#pause
                       operations_resume POST     /operations/resume(.:format)                             operations#resume
              operations_generate_report POST     /operations/generate_report(.:format)                    operations#generate_report
                      operations_requeue POST     /operations/requeue/:id(.:format)                        operations#requeue
           operations_requeue_all_failed POST     /operations/requeue_all_failed(.:format)                 operations#requeue_all_failed
               operations_enqueue_staged POST     /operations/enqueue_staged(.:format)                     operations#enqueue_staged
           operations_enqueue_all_staged POST     /operations/enqueue_all_staged(.:format)                 operations#enqueue_all_staged
                operations_staged_report GET      /operations/staged_report(.:format)                      operations#staged_report
                 operations_asset_report GET      /operations/asset_report/:id(.:format)                   operations#asset_report
                 operations_sync_targets POST     /operations/sync_targets(.:format)                       operations#sync_targets
                operations_sync_datalake POST     /operations/sync_datalake(.:format)                      operations#sync_datalake
              operations_verify_all_sync POST     /operations/verify_all_sync(.:format)                    operations#verify_all_sync
                      rails_health_check GET      /up(.:format)                                            rails/health#show
                         compare_reports GET      /reports/compare(.:format)                               reports#compare
                      exceptions_reports GET      /reports/exceptions(.:format)                            reports#exceptions
                        generate_reports POST     /reports/generate(.:format)                              reports#generate
          mark_patreon_published_reports POST     /reports/mark_patreon_published(.:format)                reports#mark_patreon_published
                                 reports GET      /reports(.:format)                                       reports#index
                                  report GET      /reports/:id(.:format)                                   reports#show
                                         DELETE   /reports/:id(.:format)                                   reports#destroy
                                    root GET      /                                                        dashboard#index
                             ahoy_engine          /ahoy                                                    Ahoy::Engine
        turbo_recede_historical_location GET      /recede_historical_location(.:format)                    turbo/native/navigation#recede
        turbo_resume_historical_location GET      /resume_historical_location(.:format)                    turbo/native/navigation#resume
       turbo_refresh_historical_location GET      /refresh_historical_location(.:format)                   turbo/native/navigation#refresh

Routes for GraphiQL::Rails::Engine:
Prefix Verb URI Pattern Controller#Action
       GET  /           graphiql/rails/editors#show

Routes for PgHero::Engine:
                   Prefix Verb URI Pattern                                      Controller#Action
                    space GET  (/:database)/space(.:format)                     pg_hero/home#space
           relation_space GET  (/:database)/space/:relation(.:format)           pg_hero/home#relation_space
              index_bloat GET  (/:database)/index_bloat(.:format)               pg_hero/home#index_bloat
             live_queries GET  (/:database)/live_queries(.:format)              pg_hero/home#live_queries
                  queries GET  (/:database)/queries(.:format)                   pg_hero/home#queries
               show_query GET  (/:database)/queries/:query_hash(.:format)       pg_hero/home#show_query
                   system GET  (/:database)/system(.:format)                    pg_hero/home#system
                cpu_usage GET  (/:database)/cpu_usage(.:format)                 pg_hero/home#cpu_usage
         connection_stats GET  (/:database)/connection_stats(.:format)          pg_hero/home#connection_stats
    replication_lag_stats GET  (/:database)/replication_lag_stats(.:format)     pg_hero/home#replication_lag_stats
               load_stats GET  (/:database)/load_stats(.:format)                pg_hero/home#load_stats
         free_space_stats GET  (/:database)/free_space_stats(.:format)          pg_hero/home#free_space_stats
                  explain GET  (/:database)/explain(.:format)                   pg_hero/home#explain
                     tune GET  (/:database)/tune(.:format)                      pg_hero/home#tune
              connections GET  (/:database)/connections(.:format)               pg_hero/home#connections
              maintenance GET  (/:database)/maintenance(.:format)               pg_hero/home#maintenance
                     kill POST (/:database)/kill(.:format)                      pg_hero/home#kill
kill_long_running_queries POST (/:database)/kill_long_running_queries(.:format) pg_hero/home#kill_long_running_queries
                 kill_all POST (/:database)/kill_all(.:format)                  pg_hero/home#kill_all
       enable_query_stats POST (/:database)/enable_query_stats(.:format)        pg_hero/home#enable_query_stats
                          POST (/:database)/explain(.:format)                   pg_hero/home#explain
        reset_query_stats POST (/:database)/reset_query_stats(.:format)         pg_hero/home#reset_query_stats
             system_stats GET  (/:database)/system_stats(.:format)              redirect(301, system)
              query_stats GET  (/:database)/query_stats(.:format)               redirect(301, queries)
                     root GET  /(:database)(.:format)                           pg_hero/home#index

Routes for MissionControl::Jobs::Engine:
                     Prefix Verb   URI Pattern                                                    Controller#Action
    application_queue_pause DELETE /applications/:application_id/queues/:queue_id/pause(.:format) mission_control/jobs/queues/pauses#destroy
                            POST   /applications/:application_id/queues/:queue_id/pause(.:format) mission_control/jobs/queues/pauses#create
         application_queues GET    /applications/:application_id/queues(.:format)                 mission_control/jobs/queues#index
          application_queue GET    /applications/:application_id/queues/:id(.:format)             mission_control/jobs/queues#show
      application_job_retry POST   /applications/:application_id/jobs/:job_id/retry(.:format)     mission_control/jobs/retries#create
    application_job_discard POST   /applications/:application_id/jobs/:job_id/discard(.:format)   mission_control/jobs/discards#create
   application_job_dispatch POST   /applications/:application_id/jobs/:job_id/dispatch(.:format)  mission_control/jobs/dispatches#create
   application_bulk_retries POST   /applications/:application_id/jobs/bulk_retries(.:format)      mission_control/jobs/bulk_retries#create
  application_bulk_discards POST   /applications/:application_id/jobs/bulk_discards(.:format)     mission_control/jobs/bulk_discards#create
            application_job GET    /applications/:application_id/jobs/:id(.:format)               mission_control/jobs/jobs#show
           application_jobs GET    /applications/:application_id/:status/jobs(.:format)           mission_control/jobs/jobs#index
        application_workers GET    /applications/:application_id/workers(.:format)                mission_control/jobs/workers#index
         application_worker GET    /applications/:application_id/workers/:id(.:format)            mission_control/jobs/workers#show
application_recurring_tasks GET    /applications/:application_id/recurring_tasks(.:format)        mission_control/jobs/recurring_tasks#index
 application_recurring_task GET    /applications/:application_id/recurring_tasks/:id(.:format)    mission_control/jobs/recurring_tasks#show
                            PATCH  /applications/:application_id/recurring_tasks/:id(.:format)    mission_control/jobs/recurring_tasks#update
                            PUT    /applications/:application_id/recurring_tasks/:id(.:format)    mission_control/jobs/recurring_tasks#update
        application_batches GET    /applications/:application_id/batches(.:format)                mission_control/jobs/batches#index
          application_batch GET    /applications/:application_id/batches/:id(.:format)            mission_control/jobs/batches#show
                     queues GET    /queues(.:format)                                              mission_control/jobs/queues#index
                      queue GET    /queues/:id(.:format)                                          mission_control/jobs/queues#show
                        job GET    /jobs/:id(.:format)                                            mission_control/jobs/jobs#show
                       jobs GET    /:status/jobs(.:format)                                        mission_control/jobs/jobs#index
                       root GET    /                                                              mission_control/jobs/queues#index

Routes for Ztranscribe::Engine:
                      Prefix Verb   URI Pattern                                        Controller#Action
                        root GET    /                                                  ztranscribe/transcriptions#index
              transcriptions GET    /transcriptions(.:format)                          ztranscribe/transcriptions#index
                             POST   /transcriptions(.:format)                          ztranscribe/transcriptions#create
                 known_terms POST   /known_terms(.:format)                             ztranscribe/transcriptions#create_known_term
     transcription_by_source GET    /transcriptions/source/:source_id(.:format)        ztranscribe/transcriptions#show_by_source
               transcription GET    /transcriptions/:id(.:format)                      ztranscribe/transcriptions#show
   transcription_known_terms POST   /transcriptions/:id/known_terms(.:format)          ztranscribe/transcriptions#learn_term
        transcription_triage POST   /transcriptions/:id/triage(.:format)               ztranscribe/transcriptions#triage_doubts
     transcription_distilled POST   /transcriptions/:id/distilled(.:format)            ztranscribe/transcriptions#save_distilled
       transcription_promote POST   /transcriptions/:id/promote(.:format)              ztranscribe/transcriptions#promote
        transcription_cancel POST   /transcriptions/:id/cancel(.:format)               ztranscribe/transcriptions#cancel
         transcription_retry POST   /transcriptions/:id/retry(.:format)                ztranscribe/transcriptions#retry
        transcription_primer POST   /transcriptions/:id/primer(.:format)               ztranscribe/transcriptions#update_primer
       transcription_speaker POST   /transcriptions/:id/speaker(.:format)              ztranscribe/transcriptions#map_speaker
transcription_extract_moment POST   /transcriptions/:id/extract_moment(.:format)       ztranscribe/transcriptions#extract_moment
         transcription_purge DELETE /transcriptions/:id(.:format)                      ztranscribe/transcriptions#purge
 api_v1_transcription_source GET    /api/v1/transcriptions/source/:source_id(.:format) ztranscribe/api/v1/transcriptions#show_by_source

Routes for Ahoy::Engine:
Prefix Verb URI Pattern       Controller#Action
visits POST /visits(.:format) ahoy/visits#create
events POST /events(.:format) ahoy/events#create
```

## Solid Queue Jobs, Concurrency Limits, and Retry Policies

- **`HydrateMediaAssetJob`** (`app/jobs/hydrate_media_asset_job.rb:10-11`): `queue_as :media_hydrate`, `limits_concurrency to: 1, key: hydrate_concurrency_key, duration: 1.hour`.
- **`EnrichMediaAssetJob`** (`app/jobs/enrich_media_asset_job.rb`): `queue_as :media_processing`, serialized enrich lane.
- **`PublishMediaAssetJob`** (`app/jobs/publish_media_asset_job.rb:8-11`): `queue_as :media_publish`, `limits_concurrency to: 1, key: publish_concurrency_key, duration: 1.hour`, `retry_on StandardError, wait: :polynomially_longer, attempts: 3`.
- **`GoogleDriveWorkspaceSyncJob`** (`app/jobs/google_drive_workspace_sync_job.rb:7-11`): `queue_as :default`, `retry_on Errno::EDEADLK, Errno::ETIMEDOUT, wait: :polynomially_longer, attempts: 4`.
- **`ScanIntakeQueuesJob`** (`app/jobs/scan_intake_queues_job.rb:8-9`): `queue_as :default`, `limits_concurrency to: 1, key: scan_concurrency_key`.
- **`SiteVideoMetadataSyncJob`** (`app/jobs/site_video_metadata_sync_job.rb:7-8`): `queue_as :default`, `limits_concurrency to: 1, duration: 45.minutes`.
- **`YoutubeMetadataDriftBatchJob`** (`app/jobs/youtube_metadata_drift_batch_job.rb:8-9`): `queue_as :default`, `limits_concurrency to: 1, duration: 30.minutes`.
- **`ClipMontageExtractJob`** (`app/jobs/clip_montage_extract_job.rb:12-13`): `queue_as :default`, `limits_concurrency to: 1, duration: 1.hour`.
- **`TranscribeMediaJob`** (`app/jobs/transcribe_media_job.rb:11`): `queue_as :media_processing`.
- **Default Queue Jobs:** `PublishDispatchJob`, `EpisodeDailyCycleJob`, `YoutubeDatalakeSyncJob`, `DailyActivityReportJob`, `EphemeralitySweepJob`, `MaintenanceVacuumJob`, `AhoyRetentionJob`, `PanoramicSloEvaluationJob`, `PatreonActivityDigestJob`, `PrePublishMetadataSweepJob`, `ValidateSyncStateJob`, `YoutubeEmbeddableBackfillJob`, `IndexMediaAssetsJob`.

### Recurring Schedule (`config/recurring.yml`)

```yaml
# config/recurring.yml
# Recurring tasks configuration for Solid Queue

development:
  scan_intake_queues:
    class: ScanIntakeQueuesJob
    schedule: every 1 minute
  publish_dispatch:
    class: PublishDispatchJob
    schedule: every 2 minutes
  ephemerality_sweep:
    class: EphemeralitySweepJob
    schedule: every 6 hours
  daily_database_backup:
    command: "DatabaseBackupService.perform('development')"
    schedule: every day at 3am
  maintenance_vacuum:
    class: MaintenanceVacuumJob
    schedule: every sunday at 3am
  ahoy_retention:
    class: AhoyRetentionJob
    schedule: every day at 4am
  panoramic_slo_evaluation:
    class: PanoramicSloEvaluationJob
    schedule: every 5 minutes
  daily_activity_report:
    class: DailyActivityReportJob
    schedule: every day at 6am
  google_drive_workspace_sync:
    class: GoogleDriveWorkspaceSyncJob
    schedule: every day at 6:30am America/Chicago
  youtube_datalake_sync:
    class: YoutubeDatalakeSyncJob
    schedule: every day at 2:15am America/Chicago
  youtube_metadata_drift_batch:
    class: YoutubeMetadataDriftBatchJob
    schedule: every day at 3:30am America/Chicago
  site_video_metadata_sync:
    class: SiteVideoMetadataSyncJob
    schedule: every day at 3:45am America/Chicago
  youtube_embeddable_backfill:
    class: YoutubeEmbeddableBackfillJob
    schedule: every day at 4:05am America/Chicago
  weekly_activity_rollup:
    class: DailyActivityReportJob
    args: [null, { mode: "weekly" }]
    schedule: every sunday at 7am America/Chicago
  patreon_activity_digest:
    class: PatreonActivityDigestJob
    schedule: every month on the 1st at 8am America/Chicago
  ramblin_aimblin_episode_cycle:
    class: EpisodeDailyCycleJob
    schedule: every 13 hours
  clip_montage_extract_cycle:
    class: ClipMontageExtractJob
    schedule: every day at 5am America/Chicago
  pre_publish_metadata_sweep:
    class: PrePublishMetadataSweepJob
    schedule: every 15 minutes

production:
  clear_solid_queue_finished_jobs:
    command: "SolidQueue::Job.clear_finished_in_batches(sleep_between_batches: 0.3)"
    schedule: every hour at minute 12
  scan_intake_queues:
    class: ScanIntakeQueuesJob
    schedule: every 2 minutes
  publish_dispatch:
    class: PublishDispatchJob
    schedule: every 2 minutes
  ephemerality_sweep:
    class: EphemeralitySweepJob
    schedule: every 6 hours
  daily_database_backup:
    command: "DatabaseBackupService.perform('production')"
    schedule: every day at 3am
  maintenance_vacuum:
    class: MaintenanceVacuumJob
    schedule: every sunday at 3am
  ahoy_retention:
    class: AhoyRetentionJob
    schedule: every day at 4am
  panoramic_slo_evaluation:
    class: PanoramicSloEvaluationJob
    schedule: every 5 minutes
  daily_activity_report:
    class: DailyActivityReportJob
    schedule: every day at 6am
  google_drive_workspace_sync:
    class: GoogleDriveWorkspaceSyncJob
    schedule: every day at 6:30am America/Chicago
  youtube_datalake_sync:
    class: YoutubeDatalakeSyncJob
    schedule: every day at 2:15am America/Chicago
  youtube_metadata_drift_batch:
    class: YoutubeMetadataDriftBatchJob
    schedule: every day at 3:30am America/Chicago
  site_video_metadata_sync:
    class: SiteVideoMetadataSyncJob
    schedule: every day at 3:45am America/Chicago
  youtube_embeddable_backfill:
    class: YoutubeEmbeddableBackfillJob
    schedule: every day at 4:05am America/Chicago
  weekly_activity_rollup:
    class: DailyActivityReportJob
    args: [null, { mode: "weekly" }]
    schedule: every sunday at 7am America/Chicago
  patreon_activity_digest:
    class: PatreonActivityDigestJob
    schedule: every month on the 1st at 8am America/Chicago
  ramblin_aimblin_episode_cycle:
    class: EpisodeDailyCycleJob
    schedule: every 13 hours
  clip_montage_extract_cycle:
    class: ClipMontageExtractJob
    schedule: every day at 5am America/Chicago
  pre_publish_metadata_sweep:
    class: PrePublishMetadataSweepJob
    schedule: every 15 minutes
```
