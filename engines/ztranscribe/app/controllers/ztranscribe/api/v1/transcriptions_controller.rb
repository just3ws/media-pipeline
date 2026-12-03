# frozen_string_literal: true

module Ztranscribe
  module Api
    module V1
      class TranscriptionsController < ApplicationController
        skip_forgery_protection

        def show_by_source
          source_id = params[:source_id].to_s
          unless source_id.match?(/\A[a-zA-Z0-9_-]{6,255}\z/)
            return render json: { status: "error", error: "invalid_source_id" }, status: :bad_request
          end

          source = MediaSource.includes(:pipeline_runs, :panoramic_correlations)
                              .where(source_id: source_id)
                              .order(created_at: :desc)
                              .first
          return render json: { status: "not_found", source_id: source_id }, status: :not_found unless source

          runs = source.pipeline_runs
                       .select { |run| run.chunk_index.nil? }
                       .sort_by { |run| [run.started_at || run.created_at, run.created_at] }
          current_stage = MediaSource::STAGE_ORDER.reverse.find do |stage|
            runs.any? { |run| run.stage == stage && run.status == "done" }
          end
          correlations = source.panoramic_correlations.order(:created_at).map do |corr|
            {
              journey_id: corr.journey_id,
              run_id: corr.run_id,
              correlation_id: corr.correlation_id,
              workflow_id: corr.workflow_id,
              flow_id: corr.flow_id,
              panoramic_started_at: corr.panoramic_started_at,
              created_at: corr.created_at
            }
          end

          render json: {
            status: "ok",
            source: {
              id: source.id,
              source_id: source.source_id,
              title: source.title,
              duration_sec: source.duration_sec,
              ingest_status: source.ingest_status,
              current_stage: current_stage,
              in_flight: source.in_flight?,
              raw_progress: source.raw_progress,
              updated_at: source.updated_at,
              panoramic_correlations: correlations
            },
            stages: runs.map { |run| serialize_run(run) }
          }
        end

        private

        def serialize_run(run)
          duration_ms = if run.started_at && run.finished_at
                          ((run.finished_at - run.started_at) * 1000).round
          end
          params_hash = run.run_params.to_h
          {
            id: run.id,
            stage: run.stage,
            status: run.status,
            chunk_index: run.chunk_index,
            started_at: run.started_at,
            finished_at: run.finished_at,
            duration_ms: duration_ms,
            panoramic_journey_id: params_hash["panoramic_journey_id"],
            panoramic_run_id: run.panoramic_run_id || params_hash["panoramic_run_id"],
            panoramic_correlation_id: params_hash["panoramic_correlation_id"],
            panoramic_workflow_id: params_hash["panoramic_workflow_id"],
            panoramic_flow_id: params_hash["panoramic_flow_id"],
            trace_id: params_hash["trace_id"],
            span_id: params_hash["span_id"]
          }
        end
      end
    end
  end
end
