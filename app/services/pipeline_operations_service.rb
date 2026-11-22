# frozen_string_literal: true

class PipelineOperationsService
  class << self
    def queue_report
      counts = {
        staged: count_staged,
        hydrating: MediaAsset.where(status: :hydrating).count,
        pending: MediaAsset.where(status: :pending).count,
        processing: MediaAsset.where(status: :processing).count,
        enriched: MediaAsset.where(status: :enriched).count,
        publishing: MediaAsset.where(status: :publishing).count,
        blocked: MediaAsset.where(status: :blocked).count,
        failed: MediaAsset.where(status: :failed).count,
        processed: MediaAsset.where(status: :processed).count
      }

      failed_assets = MediaAsset.includes(:media_target).where(status: :failed).order(updated_at: :desc).map do |asset|
        strategy = determine_recovery_strategy(asset)
        {
          id: asset.id,
          filename: asset.filename,
          target_slug: asset.media_target&.slug,
          error_message: asset.error_message,
          duration_seconds: asset.duration_seconds,
          has_upload_session: asset.youtube_upload_session_url.present?,
          has_transcripts: asset.transcript_text.present? && asset.transcript_vtt.present?,
          recovery_strategy: strategy,
          suggested_command: suggested_command_for_failed(asset, strategy),
          updated_at: asset.updated_at
        }
      end

      blocked_assets = MediaAsset.includes(:media_target).where(status: :blocked).order(updated_at: :desc).map do |asset|
        category = categorize_blocked_reason(asset.error_message)
        {
          id: asset.id,
          filename: asset.filename,
          target_slug: asset.media_target&.slug,
          error_message: asset.error_message,
          reason_category: category,
          suggested_command: suggested_command_for_blocked(asset, category),
          updated_at: asset.updated_at
        }
      end

      workers = SolidQueue::Process.where(kind: "Worker").order(last_heartbeat_at: :desc).map do |worker|
        {
          id: worker.id,
          name: worker.name,
          queues: worker.metadata.to_h.fetch("queues", "").split(","),
          last_heartbeat_at: worker.last_heartbeat_at,
          alive: worker.last_heartbeat_at.present? && worker.last_heartbeat_at > 2.minutes.ago
        }
      end

      {
        counts: counts,
        failed: failed_assets,
        blocked: blocked_assets,
        workers: workers
      }
    end

    def retry_asset(identifier, force: false, from_scratch: false)
      asset = find_asset(identifier)
      raise ArgumentError, "Could not find asset matching '#{identifier}'." unless asset
      raise ArgumentError, "Resolve the requested cancellation before retrying." if asset.cancel_requested_at.present?
      raise ArgumentError, "Asset ##{asset.id} (#{asset.filename}) is already processed." if asset.processed?

      if from_scratch
        return rehydrate_from_scratch!(asset, force: force)
      end

      if asset.failed?
        retry_failed_asset(asset, force: force)
      elsif asset.enriched?
        dispatch_enriched_asset(asset)
      elsif asset.blocked?
        retry_blocked_asset(asset, force: force)
      elsif asset.pending?
        dispatch_pending_asset(asset)
      else
        raise ArgumentError, "Asset ##{asset.id} (#{asset.filename}) is in status '#{asset.status}' and cannot be retried."
      end
    end

    def retry_all_failed(force: false)
      results = []
      MediaAsset.where(status: :failed).find_each do |asset|
        res = retry_asset(asset.id, force: force)
        results << res
      rescue StandardError => e
        results << { status: :error, asset_id: asset.id, filename: asset.filename, error: e.message }
      end
      { total_retried: results.count { |r| r[:status] != :error }, results: results }
    end

    def resume_publishing
      PipelineConfigService.lane_queues.each do |queue_name|
        SolidQueue::Queue.find_by_name(queue_name)&.resume
      end
      PublishDispatchJob.perform_later
      { status: :resumed, queues: PipelineConfigService.lane_queues }
    end

    private

    def find_asset(identifier)
      if identifier.to_s.match?(/^\d+$/)
        MediaAsset.find_by(id: identifier)
      else
        MediaAsset.find_by(filename: identifier)
      end
    end

    def determine_recovery_strategy(asset)
      if asset.youtube_upload_session_url.present?
        :resume_upload
      elsif asset.transcript_text.present? && asset.transcript_vtt.present?
        :dispatch_publish
      else
        :rehydrate
      end
    end

    def categorize_blocked_reason(error_message)
      msg = error_message.to_s
      if msg.match?(/Title review required/i)
        :title_review
      elsif msg.match?(/Editorial review required/i)
        :editorial_review
      elsif msg.match?(/Content identity review required|fingerprint/i)
        :duplicate_conflict
      elsif msg.match?(/quota/i)
        :quota
      else
        :other
      end
    end

    def suggested_command_for_failed(asset, strategy)
      case strategy
      when :resume_upload
        "mp retry #{asset.id} (resumes YouTube chunk upload)"
      when :dispatch_publish
        "mp retry #{asset.id} (publishes pre-transcribed asset)"
      else
        "mp retry #{asset.id} (re-hydrates and re-runs ingestion)"
      end
    end

    def suggested_command_for_blocked(asset, category)
      case category
      when :title_review
        "mp titles review (or mp retry #{asset.id} --force)"
      when :editorial_review
        "Complete editorial review in the cockpit (/media_assets/#{asset.id})"
      when :duplicate_conflict
        "mp inventory inspect #{asset.id} (or mp retry #{asset.id} --force)"
      when :quota
        "mp retry #{asset.id} (wait for 2:00 AM CT quota reset)"
      else
        "mp retry #{asset.id} --force"
      end
    end

    def retry_failed_asset(asset, force: false)
      strategy = determine_recovery_strategy(asset)

      case strategy
      when :resume_upload, :dispatch_publish
        asset.with_lock do
          asset.transition_queue_dir!("enriched")
          cleanup_failure_sidecars!(asset)
          asset.update!(status: :enriched, error_message: nil, error_context: nil)
          asset.record_event!("publication_retry_enqueued", from_status: "failed", to_status: "enriched", details: {
            "strategy" => strategy.to_s,
            "session_url_present" => asset.youtube_upload_session_url.present?
          })
          PublishMediaAssetJob.perform_later(asset.id)
        end
        { status: :publish_resumed, asset: asset, message: "Resumed publication from existing upload session/metadata." }
      else
        rehydrate_from_scratch!(asset, force: force)
      end
    end

    def dispatch_enriched_asset(asset)
      PublishMediaAssetJob.perform_later(asset.id)
      { status: :publish_dispatched, asset: asset, message: "Enqueued publication for enriched asset." }
    end

    def dispatch_pending_asset(asset)
      ProcessMediaAssetJob.perform_later(asset.id)
      { status: :process_enqueued, asset: asset, message: "Enqueued processing for pending asset." }
    end

    def retry_blocked_asset(asset, force: false)
      category = categorize_blocked_reason(asset.error_message)

      case category
      when :title_review
        raise ArgumentError, "Asset ##{asset.id} requires editorial title review. Run 'mp titles review' or pass force: true." unless force

        asset.transition_queue_dir!("enriched")
        cleanup_failure_sidecars!(asset)
        asset.update!(status: :enriched, error_message: nil, error_context: nil)
        PublishMediaAssetJob.perform_later(asset.id)
        { status: :publish_dispatched, asset: asset, message: "Forced publication past title review hold." }
      when :editorial_review
        raise ArgumentError, "Asset ##{asset.id} requires a completed editorial review in the cockpit; force retry cannot bypass this gate."
      when :duplicate_conflict
        raise ArgumentError, "Asset ##{asset.id} requires content identity review. Run 'mp inventory inspect #{asset.id}' or pass force: true." unless force

        asset.restore_to_pending!
        asset.update!(status: :pending, error_message: nil, error_context: nil)
        ScanIntakeQueuesJob.perform_later
        { status: :requeued_to_pending, asset: asset, message: "Forced duplicate review into pending queue." }
      when :quota
        if YoutubeQuotaService.in_cooldown? || !YoutubeQuotaService.can_afford?(:publish)
          raise ArgumentError, "YouTube quota is still exhausted or in cooldown until 2:00 AM CT." unless force
        end
        asset.transition_queue_dir!("enriched")
        cleanup_failure_sidecars!(asset)
        asset.update!(status: :enriched, error_message: nil, error_context: nil)
        PublishMediaAssetJob.perform_later(asset.id)
        { status: :publish_dispatched, asset: asset, message: "Resumed publication after quota availability." }
      else
        raise ArgumentError, "Asset ##{asset.id} is blocked: #{asset.error_message}. Pass force: true to retry." unless force

        asset.restore_to_pending!
        asset.update!(status: :pending, error_message: nil, error_context: nil)
        ScanIntakeQueuesJob.perform_later
        { status: :requeued_to_pending, asset: asset, message: "Forced blocked asset into pending queue." }
      end
    end

    def cleanup_failure_sidecars!(asset)
      return unless asset.file_path.present?

      base_target_dir = File.dirname(File.dirname(asset.file_path))
      FileUtils.rm_f(File.join(base_target_dir, "failed", "#{asset.filename}.error.log"))
      FileUtils.rm_f(File.join(base_target_dir, "failed", "#{asset.filename}.state.json"))
      FileUtils.rm_f(File.join(base_target_dir, "blocked", "#{asset.filename}.blocked.json"))
      FileUtils.rm_f(File.join(base_target_dir, "blocked", "#{asset.filename}.state.json"))
    rescue StandardError => e
      Rails.logger.warn("cleanup_failure_sidecars! error for asset #{asset.id}: #{e.message}")
    end

    def rehydrate_from_scratch!(asset, force: false)
      source_path = find_physical_source(asset)
      raise ArgumentError, "Physical file not found for #{asset.filename}." unless source_path && File.exist?(source_path)

      asset.update_column(:youtube_upload_session_url, nil) if force
      MediaRecoveryService.new.queue_hydration!(asset.id, path: source_path)
      { status: :hydration_queued, asset: asset, message: "Queued asset for on-demand hydration and pipeline processing." }
    end

    def find_physical_source(asset)
      return asset.file_path if asset.file_path.present? && File.exist?(asset.file_path)

      bases = [PipelineConfigService.local_base, PipelineConfigService.cloud_base].compact.map { |p| File.realpath(p) rescue p }.uniq
      bases.each do |base|
        %w[pending corrupt staged failed].each do |stage|
          candidate = File.join(base, asset.media_target.slug, stage, asset.filename)
          return candidate if File.exist?(candidate)
        end
      end
      nil
    end

    def count_staged
      bases = [PipelineConfigService.local_base, PipelineConfigService.cloud_base].compact.map { |p| File.realpath(p) rescue p }.uniq
      staged_count = 0
      MediaTarget.find_each do |target|
        bases.each do |base|
          staged_dir = File.join(base, target.slug, "staged")
          next unless Dir.exist?(staged_dir)

          staged_count += Dir.glob(File.join(staged_dir, "*.{mp4,mov,m4v,mkv}")).count
        end
      end
      staged_count
    end
  end
end
