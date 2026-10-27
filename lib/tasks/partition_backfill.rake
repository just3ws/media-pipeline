# frozen_string_literal: true

namespace :pipeline do
  desc "Partition media assets into enrich vs publish lanes and migrate Maildir queues"
  task partition_backfill: :environment do
    puts "==> Starting pipeline:partition_backfill..."
    unblocked = YoutubeQuotaService.unblock_expired_assets!
    puts "    Unblocked #{unblocked} asset(s) from legacy blocked state." if unblocked.positive?

    # 1. Backfill transcribed pending or legacy blocked assets into enriched buffer
    transcribed_count = 0
    MediaAsset.where(status: [:pending, :blocked]).find_each do |asset|
      next unless asset.transcript_text.present? && asset.transcript_vtt.present?

      asset.transition_queue_dir!("enriched")
      asset.update!(status: :enriched, error_message: nil)
      asset.record_event!("backfilled_to_enriched", from_status: asset.status, to_status: "enriched")
      transcribed_count += 1
      puts "    [Enriched] Asset #{asset.id} (#{asset.filename}) -> status :enriched"
    end
    puts "    Partitioned #{transcribed_count} transcribed asset(s) to :enriched."

    # 2. Backfill filesystem enriched/ maildir from pending/ if sidecars show transcription
    intake_roots = PipelineConfigService.intake_roots.select do |d|
      Dir.exist?(d) && Dir.children(d)
    rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT
      false
    end

    intake_roots.each do |root|
      MediaTarget.find_each do |target|
        pending_dir = File.join(root, target.slug, "pending")
        next unless Dir.exist?(pending_dir)

        Dir.glob(File.join(pending_dir, "*.{mp4,mov,m4v,mkv}")).each do |vpath|
          fname = File.basename(vpath)
          asset = MediaAsset.find_by(media_target: target, filename: fname)
          next unless asset&.enriched?

          asset.transition_queue_dir!("enriched")
        end
      end
    end

    puts "==> Pipeline partition backfill complete."
    puts "    MediaAsset breakdown: #{MediaAsset.group(:status).count}"
  end
end
