# frozen_string_literal: true

require "digest"

class PipelineError < ApplicationRecord
  UUID_REGEX = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i

  scope :unresolved, -> { where(resolved_at: nil) }
  scope :recent_first, -> { order(last_seen_at: :desc, id: :desc) }

  belongs_to :media_asset, optional: true
  has_many :pipeline_error_occurrences, dependent: :restrict_with_exception

  validates :fingerprint, :exception_class, :message, :source, :severity, :first_seen_at, :last_seen_at, presence: true

  def resolved?
    resolved_at.present?
  end

  def resolve!
    update!(resolved_at: Time.current)
  end

  def reopen!
    update!(resolved_at: nil)
  end

  def jaeger_trace_url
    return nil if last_trace_id.blank?

    "#{PipelineConfigService.jaeger_url}/trace/#{last_trace_id}"
  end

  def self.compute_fingerprint(exception_class:, app_backtrace:, source:, last_gate_id: nil)
    top_frame = Array(app_backtrace).first.to_s
    Digest::SHA256.hexdigest([exception_class.to_s, top_frame, source.to_s, last_gate_id.to_s].join("|"))
  end

  def self.record_occurrence!(error:, handled:, severity:, source:, trace_meta: {}, panoramic: {}, context: {})
    now = Time.current
    app_frames = extract_app_backtrace(error)
    fp = compute_fingerprint(
      exception_class: error.class.name,
      app_backtrace: app_frames,
      source: source,
      last_gate_id: panoramic[:last_gate_id]
    )
    msg = error.message.to_s.encode("UTF-8", invalid: :replace, undef: :replace, replace: "").truncate(2000)

    attrs = {
      exception_class: error.class.name,
      message: msg.presence || error.class.name,
      app_backtrace: app_frames,
      source: source.to_s.truncate(120),
      severity: severity.to_s,
      handled: ActiveModel::Type::Boolean.new.cast(handled),
      last_seen_at: now,
      resolved_at: nil,
      last_trace_id: trace_meta[:trace_id],
      last_span_id: trace_meta[:span_id],
      panoramic_run_id: panoramic[:run_id],
      panoramic_journey_id: panoramic[:journey_id],
      panoramic_correlation_id: panoramic[:correlation_id],
      panoramic_flow_id: panoramic[:flow_id],
      panoramic_point_id: panoramic[:point_id],
      panoramic_stage: panoramic[:stage],
      panoramic_last_gate_id: panoramic[:last_gate_id],
      panoramic_last_gate_decision: panoramic[:last_gate_decision],
      media_asset_id: panoramic[:media_asset_id],
      last_context: context
    }

    transaction do
      existing = find_by(fingerprint: fp)
      record = if existing
        existing.update!(attrs.merge(occurrences_count: existing.occurrences_count + 1))
        existing
      else
        create!(attrs.merge(fingerprint: fp, occurrences_count: 1, first_seen_at: now))
      end

      persist_occurrence_row!(
        record: record, error: error, now: now,
        trace_meta: trace_meta, panoramic: panoramic, context: context
      )
      record
    end
  end

  def self.persist_occurrence_row!(record:, error:, now:, trace_meta:, panoramic:, context:)
    err_uuid = valid_uuid(panoramic[:error_id]) || SecureRandom.uuid
    return if PipelineErrorOccurrence.exists?(error_uuid: err_uuid)

    safe_uri = PanoramicTrailService.sanitize_boundary_uri(panoramic[:boundary_uri]) ||
      "pg://pipeline_error_occurrences/#{err_uuid}"
    asset_id = panoramic[:media_asset_id]
    asset_id = nil if asset_id.present? && !MediaAsset.exists?(id: asset_id)

    PipelineErrorOccurrence.create!(
      pipeline_error: record,
      media_asset_id: asset_id,
      error_uuid: err_uuid,
      panoramic_run_id: valid_uuid(panoramic[:run_id]),
      panoramic_journey_id: valid_uuid(panoramic[:journey_id]),
      paired_ingress_id: valid_uuid(panoramic[:paired_ingress_id] || panoramic[:ingress_id]),
      causation_id: valid_uuid(panoramic[:causation_id]),
      flow_id: panoramic[:flow_id],
      checkpoint_id: panoramic[:point_id],
      stage: panoramic[:stage],
      boundary_uri: safe_uri,
      code_location: extract_top_code_location(error),
      trace_id: trace_meta[:trace_id],
      span_id: trace_meta[:span_id],
      occurred_at: now,
      context: context
    )
  end
  private_class_method :persist_occurrence_row!

  def self.valid_uuid(candidate)
    str = candidate.to_s
    str.match?(UUID_REGEX) ? str : nil
  end
  private_class_method :valid_uuid

  def self.extract_top_code_location(error)
    location = Array(error.backtrace_locations).find do |candidate|
      candidate.absolute_path.to_s.start_with?("#{Rails.root}/app/", "#{Rails.root}/lib/")
    end
    return {} unless location

    {
      "path" => location.absolute_path.delete_prefix("#{Rails.root}/"),
      "method" => location.label,
      "line" => location.lineno
    }
  end
  private_class_method :extract_top_code_location

  def self.extract_app_backtrace(error)
    root = Rails.root.to_s
    frames = Array(error.backtrace).select { |line| line.include?(root) || line.start_with?("app/", "lib/", "config/") }
    frames = Array(error.backtrace).first(8) if frames.empty?
    frames.first(10).map { |line| line.sub("#{root}/", "") }
  end
end
