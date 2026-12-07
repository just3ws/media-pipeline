# frozen_string_literal: true

# GoogleDriveWorkspaceSyncJob refreshes mobile episode cards, channel README/HTML
# cockpit, NotebookLM anthologies, and (when Drive OAuth is authorized) the
# remote Google Docs Cockpit, Command Sheet, and Drive v3 metadata once daily.
class GoogleDriveWorkspaceSyncJob < ApplicationJob
  queue_as :default

  # Apple FileProvider / Google Drive can transiently lock synced files (e.g. README.md)
  # during morning sync/eviction windows, raising Errno::EDEADLK on rb_sysopen.
  retry_on Errno::EDEADLK, Errno::ETIMEDOUT, wait: :polynomially_longer, attempts: 4

  def perform(poll_mutations: true)
    result = GoogleDriveWorkspaceService.new.sync_cloud_workspace!(poll_mutations: poll_mutations)
    Rails.logger.info(
      "[GoogleDriveWorkspaceSyncJob] status=#{result[:status]} " \
      "enriched=#{result[:enriched_drive_files] || 0} " \
      "mutations=#{result[:mutations_applied]&.size || 0}"
    )
    result
  end
end
