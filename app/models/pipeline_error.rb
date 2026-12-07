# frozen_string_literal: true

require "digest"

class PipelineError < ApplicationRecord
  scope :unresolved, -> { where(resolved_at: nil) }
  scope :recent_first, -> { order(last_seen_at: :desc, id: :desc) }

  belongs_to :media_asset, optional: true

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

    existing = find_by(fingerprint: fp)
    if existing
      existing.update!(attrs.merge(occurrences_count: existing.occurrences_count + 1))
      existing
    else
      create!(attrs.merge(fingerprint: fp, occurrences_count: 1, first_seen_at: now))
    end
  end

  def self.extract_app_backtrace(error)
    root = Rails.root.to_s
    frames = Array(error.backtrace).select { |line| line.include?(root) || line.start_with?("app/", "lib/", "config/") }
    frames = Array(error.backtrace).first(8) if frames.empty?
    frames.first(10).map { |line| line.sub("#{root}/", "") }
  end
end
