# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  attr_accessor :panoramic_envelope

  def serialize
    envelope = defined?(PanoramicTrailService) ? PanoramicTrailService.current_handoff_envelope : {}
    data = super
    data["panoramic_envelope"] = envelope if envelope.present?
    data
  end

  def deserialize(job_data)
    super
    self.panoramic_envelope = job_data["panoramic_envelope"] || {}
  end

  around_perform do |job, block|
    start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status = "completed"
    error = nil
    flow_meta = defined?(PanoramicFlowPillar) ? PanoramicFlowPillar.flow_for_job(job.class.name) : nil
    boundary_uri = "solid_queue://#{job.queue_name}/#{job.class.name}"

    begin
      PanoramicFlowPillar.with_pillar(
        surface: "solid_queue",
        boundary_uri: boundary_uri,
        flow_id: flow_meta&.dig(:flow_id),
        actor_kind: "worker",
        trigger: job.class.name,
        run_id: job.panoramic_envelope.to_h["run_id"]
      ) do
        PanoramicTrailService.with_job_context(job, &block)
      end
    rescue SignalException => e
      status = "interrupted"
      error = "signal:#{e.signo}"
      record_signal_interruption(job, e)
      # Preserve the supervisor shutdown contract and the durable upload session.
      raise
    rescue StandardError => e
      status = "failed"
      error = "#{e.class}: #{e.message.to_s.gsub(/\s+/, ' ').slice(0, 120)}"
      raise
    ensure
      emit_job_completion_telemetry(job, start_time, status, error, flow_meta)
    end
  end

  private

  def record_signal_interruption(job, signal_error)
    return unless PipelineConfigService.lane_queues.include?(job.queue_name)

    asset = MediaAsset.find_by(id: job.arguments.first)
    return unless asset

    asset.record_event!("worker_interrupted", details: { "signal" => signal_error.signo, "reason_code" => "worker_interrupted" })
    run_id = PanoramicTrailService.latest_run_id(asset)
    return unless run_id

    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "lifecycle.worker_interrupt",
      stage: "intake",
      component: "worker",
      outcome: "interrupted",
      boundary_uri: "solid_queue://#{job.queue_name}/#{job.class.name}",
      details: { "reason_code" => "worker_interrupted" }
    )
  rescue StandardError => evidence_error
    Rails.logger.error("Interrupted job evidence unavailable: #{evidence_error.class}")
  end

  def emit_job_completion_telemetry(job, start_time, status, error, flow_meta)
    duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time) * 1000.0).round(2)
    span = OpenTelemetry::Trace.current_span
    trace_id = span&.context&.valid? ? span.context.hex_trace_id : nil
    span_id = span&.context&.valid? ? span.context.hex_span_id : nil
    env = job.panoramic_envelope.to_h

    fields = [
      "type:job",
      "time:#{Time.now.utc.iso8601}",
      "job:#{job.class.name}",
      "job_id:#{job.job_id}",
      "queue:#{job.queue_name}",
      "status:#{status}",
      "duration_ms:#{duration_ms}"
    ]
    fields << "flow_id:#{flow_meta[:flow_id]}" if flow_meta
    fields << "causation_id:#{env['causation_id']}" if env["causation_id"].present?
    fields << "args:#{job.arguments.to_json}" if job.arguments.present?
    fields << "error:#{error}" if error
    fields << "trace_id:#{trace_id}" if trace_id
    fields << "span_id:#{span_id}" if span_id

    Rails.logger.info fields.join("\t")
    OtelMetricsService.emit_log(
      severity: status == "failed" ? "ERROR" : "INFO",
      body: "Job #{job.class.name} #{status} in #{duration_ms}ms",
      attributes: {
        "job.name" => job.class.name,
        "job.id" => job.job_id.to_s,
        "job.queue" => job.queue_name.to_s,
        "job.status" => status,
        "pv.pillar.flow_id" => flow_meta&.dig(:flow_id).to_s,
        "pv.causation_id" => env["causation_id"].to_s,
        "duration_ms" => duration_ms
      }.compact_blank.merge(error ? { "error.message" => error } : {})
    )
  end
end
