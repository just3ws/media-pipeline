# frozen_string_literal: true

class PanoramicStagedPathService
  def self.report
    roots = PipelineConfigService.unique_intake_roots.map { |root| File.expand_path(root) }
    PipelineStatusService.staged_card_payloads.map do |card|
      target = card.fetch(:target_slug)
      path = File.expand_path(card.fetch(:file_path))
      expected_suffix = File.join(target, "staged", card.fetch(:filename))
      matched_root = roots.find do |root|
        path.start_with?("#{root}#{File::SEPARATOR}") && path.end_with?(expected_suffix)
      end
      {
        "filename" => card.fetch(:filename),
        "target_slug" => target,
        "logical_boundary_uri" => "maildir://#{target}/staged/#{card.fetch(:filename)}",
        "physical_path_verified" => matched_root.present? && File.file?(path),
        "configured_root_match" => matched_root.present?,
        "file_exists" => File.file?(path),
        "bytes" => card.fetch(:size_bytes),
        "duplicate_name_candidate" => MediaContentIdentityService.duplicate_copy_filename?(card.fetch(:filename)),
        "duplicate_content_state" => "not_hash_verified",
        "recorded_at" => card[:recorded_at],
        "catalog_identity" => nil,
        "journey_id" => nil,
        "next_flow_id" => "media-publication.v3",
        "next_trigger" => "staged_promoted",
        "next_expected_boundary" => "intake.handoff_to_hydration",
        "promotion_observed" => false
      }
    end
  end
end
