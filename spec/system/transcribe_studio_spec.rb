# frozen_string_literal: true

require "rails_helper"

Capybara.register_driver :headless_chrome_clean do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  options.add_argument("--headless=new")
  options.add_argument("--no-sandbox")
  options.add_argument("--disable-gpu")
  options.add_argument("--window-size=1400,900")
  driver = Capybara::Selenium::Driver.new(app, browser: :chrome, options: options)
  driver.define_singleton_method(:reset!) { browser.navigate.to("about:blank") }
  driver
end

RSpec.describe "Transcribe Studio & Version Lineage Browser Flow", type: :system do
  before do
    driven_by :headless_chrome_clean
  end

  it "loads the Transcribe tab, runs preflight, queues a job, displays Panoramic gates, and saves transcript corrections" do
    allow(PipelineStatusService).to receive(:staged_card_payloads).and_return([])
    allow_any_instance_of(LiveStreamController).to receive(:stream) { |ctrl| ctrl.head :no_content }
    allow(TranscriptionPreflightService).to receive(:preflight).and_return({
      title: "Alan Watts - Seeing Through the Net",
      description: "A classic lecture on perception and non-duality.",
      training_guidance: "Alan Watts, Vedanta, non-duality, perception",
      tags: ["Alan Watts", "Philosophy", "Non-Duality"],
      suggestion_source: "local_llm"
    })
    allow(TranscribeMediaJob).to receive(:perform_later)

    visit root_path
    find('[data-testid="transcribe-tab-btn"]').click
    expect(page).to have_selector('[data-testid="transcribe-pane"]', visible: :visible)

    find('[data-testid="zt-source-url"]').set("https://www.youtube.com/watch?v=watts123")
    find('[data-testid="zt-preflight-btn"]').click

    expect(find('[data-testid="zt-status-msg"]')).to have_text("Preflight ready")
    expect(page).to have_field("zt-title", with: "Alan Watts - Seeing Through the Net")
    expect(page).to have_field("zt-description", with: "A classic lecture on perception and non-duality.")
    expect(page).to have_field("zt-guidance", with: "Alan Watts, Vedanta, non-duality, perception")
    expect(page).to have_field("zt-tags", with: "Alan Watts, Philosophy, Non-Duality")

    select("Audio only (.m4a for commute)", from: "zt-archive-mode")
    find('[data-testid="zt-submit-btn"]').click

    expect(page).to have_selector('[data-testid="zt-job-card"]', text: "Alan Watts - Seeing Through the Net")
    expect(page).to have_selector('[data-testid="zt-inspector"]', visible: :visible)

    job = TranscriptionJob.last
    expect(job.archive_mode).to eq("audio_only")

    run = PanoramicRun.create!(
      transcription_job: job,
      journey_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      workflow_id: "media-transcription",
      flow_id: "ztranscribe.v1",
      contract_version: 1,
      run_class: "operational",
      intent_id: "cockpit_transcribe",
      actor_kind: "operator",
      trigger: "cockpit_ui",
      status: "completed",
      started_at: Time.current,
      completed_at: Time.current
    )
    PanoramicObservation.create!(
      panoramic_run: run,
      journey_id: run.journey_id,
      correlation_id: run.correlation_id,
      checkpoint_id: "canonical_transcription.raw",
      stage: "inference",
      component: "ztranscribe",
      outcome: "continue",
      disposition: "continued",
      duration_ms: 420,
      workflow_context: { "origin" => { "component" => "ztranscribe" }, "gate_history" => [] },
      observed_at: Time.current
    )
    job.update!(
      status: "completed",
      panoramic_run_id: run.id,
      transcript_text: "Initial draft transcript.",
      drive_audio_url: "https://drive.google.com/file/d/DRV123/view"
    )

    find('[data-testid="zt-refresh-btn"]').click
    find("[data-testid=\"zt-job-card\"][data-job-id=\"#{job.id}\"]").click

    expect(page).to have_selector('[data-testid="zt-gate-chip"][data-checkpoint-id="canonical_transcription.raw"]', text: "420ms")
    expect(page).to have_link("Google Drive Audio (.m4a)", href: "https://drive.google.com/file/d/DRV123/view")

    find('[data-testid="zt-inspector-transcript"]').set("Corrected Alan Watts transcript.")
    find('[data-testid="zt-save-btn"]').click
    expect(find('[data-testid="zt-save-msg"]')).to have_text("Saved.")
    expect(job.reload.transcript_text).to eq("Corrected Alan Watts transcript.")

    logs = page.driver.browser.logs.get(:browser)
    expect(logs.select { |l| l.level == "SEVERE" }).to be_empty
  end

  it "renders Version Lineage on media_assets#show for superseded and canonical assets" do
    target = MediaTarget.create!(slug: "lineage-ui-#{SecureRandom.hex(3)}", series_name: "Lineage Test", playlist_id: "PL_LINEAGE")
    canonical = MediaAsset.create!(
      media_target: target, filename: "new.mp4", status: :processed,
      video_id: "NEW123", title: "Canonical Cut", privacy: "public",
      canonical_slot: "lineage-test/ep-01"
    )
    legacy = MediaAsset.create!(
      media_target: target, filename: "old.mp4", status: :processed,
      video_id: "OLD123", title: "[Archived] Old Cut", privacy: "unlisted",
      superseded_by: canonical, superseded_reason: "archived",
      canonical_slot: "lineage-test/ep-01"
    )

    visit media_asset_path(legacy)
    find("summary", text: "Recovery, reprocessing & record controls").click
    expect(page).to have_selector('[data-testid="version-lineage-card"]')
    expect(page).to have_selector('[data-testid="lineage-slot"]', text: "lineage-test/ep-01")
    expect(page).to have_selector('[data-testid="lineage-superseded-link"]', text: "[Archived]")

    visit media_asset_path(canonical)
    find("summary", text: "Recovery, reprocessing & record controls").click
    expect(page).to have_selector('[data-testid="version-lineage-card"]')
    expect(page).to have_link("asset ##{legacy.id}: [Archived] Old Cut")
  end
end
