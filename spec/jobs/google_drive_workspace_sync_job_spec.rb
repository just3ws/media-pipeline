# frozen_string_literal: true

require "rails_helper"

RSpec.describe GoogleDriveWorkspaceSyncJob, type: :job do
  it "enqueues on the default queue off the hot media lanes" do
    expect(described_class.new.queue_name).to eq("default")
  end

  it "delegates to GoogleDriveWorkspaceService#sync_cloud_workspace!" do
    service = instance_double(GoogleDriveWorkspaceService)
    allow(GoogleDriveWorkspaceService).to receive(:new).and_return(service)
    expect(service).to receive(:sync_cloud_workspace!).with(poll_mutations: true).and_return({
      status: "cloud_synced",
      enriched_drive_files: 30,
      mutations_applied: []
    })

    result = described_class.perform_now
    expect(result[:status]).to eq("cloud_synced")
    expect(result[:enriched_drive_files]).to eq(30)
  end

  it "passes through local_only status when Drive OAuth is not authorized" do
    service = instance_double(GoogleDriveWorkspaceService)
    allow(GoogleDriveWorkspaceService).to receive(:new).and_return(service)
    expect(service).to receive(:sync_cloud_workspace!).with(poll_mutations: false).and_return({
      status: "local_only",
      local_sync: { cards_written: 31 }
    })

    result = described_class.perform_now(poll_mutations: false)
    expect(result[:status]).to eq("local_only")
  end

  it "enqueues a retry on transient Errno::EDEADLK FileProvider locks" do
    service = instance_double(GoogleDriveWorkspaceService)
    allow(GoogleDriveWorkspaceService).to receive(:new).and_return(service)
    allow(service).to receive(:sync_cloud_workspace!).and_raise(Errno::EDEADLK, "Resource deadlock avoided")

    expect {
      described_class.perform_now
    }.to have_enqueued_job(described_class)
  end
end
