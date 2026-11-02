# frozen_string_literal: true

class PanoramicRunQueryService
  RUN_ID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

  class << self
    def fetch(run_id)
      raise ArgumentError, "Invalid Panoramic run ID" unless run_id.to_s.match?(RUN_ID_FORMAT)

      start_event = MediaAssetEvent
        .where(event_type: "panoramic_trail_started")
        .where("details -> 'pv' ->> 'run_id' = ?", run_id.to_s)
        .includes(media_asset: :media_target)
        .first
      raise ActiveRecord::RecordNotFound, "Panoramic run not found" unless start_event

      asset = start_event.media_asset
      events = asset.media_asset_events
        .where("details -> 'pv' ->> 'run_id' = ?", run_id.to_s)
        .order(:created_at, :id)
        .to_a
      points = events.filter_map do |event|
        pv = event.details.to_h["pv"]
        pv.present? ? pv.merge("event_id" => event.id, "created_at" => event.created_at, "duration_ms" => event.duration_ms) : nil
      end
      derive_checkpoint_durations!(points)

      {
        run_id: run_id.to_s,
        run: PanoramicRun.find_by(id: run_id),
        start_event: start_event,
        asset: asset,
        metadata: start_event.details.to_h.fetch("pv", {}),
        events: events,
        points: points
      }
    end

    def recent(limit: 100, workflow_id: nil, flow_id: nil, run_class: nil)
      starts = MediaAssetEvent.where(event_type: "panoramic_trail_started").includes(media_asset: :media_target)
      starts = starts.where("details -> 'pv' ->> 'workflow_id' = ?", workflow_id) if workflow_id.present?
      starts = starts.where("details -> 'pv' ->> 'flow_id' = ?", flow_id) if flow_id.present?
      starts = starts.where("details -> 'pv' ->> 'run_class' = ?", run_class) if run_class.present?
      starts.order(created_at: :desc, id: :desc).limit(limit)
    end

    private

    def derive_checkpoint_durations!(points)
      open_points = Hash.new { |hash, key| hash[key] = [] }
      points.each do |point|
        key = [point["stage"], point["point_id"]]
        if point["outcome"] == "entry"
          open_points[key] << point
        elsif point["duration_ms"].blank? && (entry = open_points[key].pop)
          point["duration_ms"] = ((point["created_at"] - entry["created_at"]) * 1000).round(2)
        end
      end
    end
  end
end
