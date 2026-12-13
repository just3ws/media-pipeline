# frozen_string_literal: true

require "securerandom"

class TemporalProvenanceService
  EVIDENCE_WEIGHTS = {
    "original_hardware_exif" => 95,
    "canonical_archive" => 90,
    "schedule_match" => 88,
    "transcript_context" => 75,
    "sequence_inference" => 60,
    "archive_date" => 55,
    "reupload_exif" => 20
  }.freeze

  class << self
    def record_claim!(asset, kind:, start_at:, end_at: nil, source:, note: nil, milestone: nil)
      kind_key = kind.to_s
      weight = EVIDENCE_WEIGHTS.fetch(kind_key) do
        raise ArgumentError, "Unknown temporal evidence kind: #{kind_key}"
      end

      start_utc = coerce_utc(start_at)
      raise ArgumentError, "start_at must be a valid timestamp" unless start_utc

      end_utc = end_at.present? ? coerce_utc(end_at) : infer_end_at(asset, start_utc)
      provenance = (asset.temporal_provenance || {}).deep_dup
      claims = Array(provenance["claims"])
      milestones = Array(provenance["lineage_milestones"])

      claims << {
        "id" => SecureRandom.uuid,
        "kind" => kind_key,
        "weight" => weight,
        "start_at" => start_utc.iso8601,
        "end_at" => end_utc.iso8601,
        "source" => source.to_s,
        "note" => note.presence,
        "recorded_at" => Time.current.utc.iso8601
      }.compact

      if milestone.is_a?(Hash) && milestone[:at].present?
        milestones << {
          "kind" => milestone[:kind].to_s,
          "at" => coerce_utc(milestone[:at])&.iso8601 || milestone[:at].to_s,
          "label" => milestone[:label].to_s,
          "detail" => milestone[:detail].presence
        }.compact
      end

      resolved = resolve_claims(claims, asset: asset)
      provenance["claims"] = claims
      provenance["lineage_milestones"] = milestones.uniq { |m| [m["kind"], m["at"], m["label"]] }
      provenance["resolved"] = resolved

      asset.update!(
        temporal_provenance: provenance,
        origin_confidence: resolved["confidence"]
      )
      provenance
    end

    def resolve_claims(claims, asset: nil)
      return nil if claims.blank?

      sorted = claims.sort_by { |c| [-c["weight"].to_i, c["recorded_at"].to_s] }
      primary = sorted.first
      primary_start = Time.iso8601(primary["start_at"])
      primary_end = Time.iso8601(primary["end_at"])
      confidence = primary["weight"].to_f

      # Corroborating independent claims that overlap the primary window compound confidence toward 100.
      seen_kinds = Set.new([primary["kind"]])
      sorted.drop(1).each do |claim|
        next if seen_kinds.include?(claim["kind"])
        next if claim["weight"].to_i <= EVIDENCE_WEIGHTS["reupload_exif"]

        c_start = Time.iso8601(claim["start_at"])
        c_end = Time.iso8601(claim["end_at"])
        next unless windows_overlap?(primary_start, primary_end, c_start, c_end)

        seen_kinds << claim["kind"]
        confidence += (100.0 - confidence) * 0.45
        primary_start = [primary_start, c_start].max
        primary_end = [primary_end, c_end].min if c_end >= primary_start
      end

      superseded_exif = primary["kind"] != "reupload_exif" && (
        claims.any? { |c| c["kind"] == "reupload_exif" } ||
        (asset&.recorded_at.present? && (asset.recorded_at.utc - primary_start).abs > 1.day)
      )

      {
        "start_at" => primary_start.iso8601,
        "end_at" => primary_end.iso8601,
        "confidence" => confidence.round.clamp(1, 100),
        "primary_kind" => primary["kind"],
        "primary_source" => primary["source"],
        "superseded_exif" => superseded_exif
      }
    end

    private

    def coerce_utc(value)
      return value.utc if value.respond_to?(:utc)

      Time.zone.parse(value.to_s)&.utc
    rescue ArgumentError
      nil
    end

    def infer_end_at(asset, start_utc)
      dur = asset&.duration_seconds.to_f
      dur.positive? ? start_utc + dur.seconds : start_utc
    end

    def windows_overlap?(a_start, a_end, b_start, b_end)
      a_start <= b_end && b_start <= a_end
    end
  end
end
