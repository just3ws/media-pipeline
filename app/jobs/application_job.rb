# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  around_perform do |job, block|
    start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status = "completed"
    error = nil
    begin
      PanoramicTrailService.with_job_context(job, &block)
    rescue SignalException => e
      status = "interrupted"
      error = "signal:#{e.signo}"
      begin
      if PipelineConfigService.lane_queues.include?(job.queue_name)
        asset = MediaAsset.find_by(id: job.arguments.first)
        if asset
          asset.record_event!("worker_interrupted", details: { "signal" => e.signo, "reason_code" => "worker_interrupted" })
          run_id = PanoramicTrailService.latest_run_id(asset)
          if run_id
            PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id,
              point_id: "lifecycle.worker_interrupt", stage: "intake", component: "worker",
              outcome: "interrupted", details: { "reason_code" => "worker_interrupted" })
          end
        end
      end
      rescue StandardError => evidence_error
        Rails.logger.error("Interrupted job evidence unavailable: #{evidence_error.class}")
      end
      # Preserve the supervisor shutdown contract and the durable upload session.
      raise
    rescue StandardError => e
      status = "failed"
      error = "#{e.class}: #{e.message.to_s.gsub(/\s+/, ' ').slice(0, 120)}"
      raise
    ensure
      duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time) * 1000.0).round(2)
      span = OpenTelemetry::Trace.current_span
      trace_id = span&.context&.valid? ? span.context.hex_trace_id : nil
      span_id = span&.context&.valid? ? span.context.hex_span_id : nil

      fields = [
        "type:job",
        "time:#{Time.now.utc.iso8601}",
        "job:#{job.class.name}",
        "job_id:#{job.job_id}",
        "queue:#{job.queue_name}",
        "status:#{status}",
        "duration_ms:#{duration_ms}"
      ]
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
          "duration_ms" => duration_ms
        }.merge(error ? { "error.message" => error } : {})
      )
    end
  end
end
