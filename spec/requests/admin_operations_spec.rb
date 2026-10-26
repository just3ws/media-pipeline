# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Operations", type: :request do
  describe "GET /admin/operations" do
    it "renders the process health and operational cockpit successfully" do
      get "/admin/operations"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Process Health &amp; Operational Cockpit")
      expect(response.body).to include("Platform Daemons")
      expect(response.body).to include("Solid Queue Concurrency Engine")
    end
  end

  describe "GET /admin" do
    it "redirects to /admin/operations" do
      get "/admin"
      expect(response).to redirect_to("/admin/operations")
    end
  end

  describe "POST /admin/operations/stage_drive" do
    it "executes candidate staging and redirects" do
      allow(CloudStagingService).to receive(:sync_candidates).and_return([])
      post admin_stage_drive_path
      expect(response).to redirect_to(admin_operations_path)
      follow_redirect!
      expect(flash[:notice]).to be_present
    end
  end

  describe "POST /admin/operations/sweep_corrupt" do
    it "executes quarantine sweep and redirects" do
      post admin_sweep_corrupt_path
      expect(response).to redirect_to(admin_operations_path)
      follow_redirect!
      expect(flash[:notice]).to include("Quarantine sweep completed")
    end
  end

  describe "POST /admin/operations/sweep_ephemerality" do
    it "executes ephemerality horizon and playlist deduplication sweep" do
      allow(EphemeralitySweepJob).to receive(:perform_now).and_return(1)
      post admin_sweep_ephemerality_path
      expect(response).to redirect_to(admin_operations_path)
      follow_redirect!
      expect(flash[:notice]).to include("Ephemerality horizon and playlist deduplication sweep executed")
    end
  end

  describe "POST /admin/operations/clear_failed_jobs" do
    it "discards stale failed Solid Queue executions and redirects" do
      post admin_clear_failed_jobs_path
      expect(response).to redirect_to(admin_operations_path)
      follow_redirect!
      expect(flash[:notice]).to include("Discarded")
    end
  end

  describe "POST /admin/operations/rotate_logs" do
    it "executes log rotation and redirects" do
      post admin_rotate_logs_path
      expect(response).to redirect_to(admin_operations_path)
      follow_redirect!
      expect(flash[:notice]).to be_present
    end
  end

  describe "POST /admin/operations/run_doctor" do
    it "executes doctor diagnostics and redirects" do
      post admin_run_doctor_path
      expect(response).to redirect_to(admin_operations_path)
      follow_redirect!
      expect(flash[:notice]).to include("Service doctor verification complete")
    end
  end
end
