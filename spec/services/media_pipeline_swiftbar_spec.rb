# frozen_string_literal: true

require "spec_helper"
require "open3"
require "net/http"
require "stringio"
require_relative "../../app/services/pipeline_config_service"

RSpec.describe "Media Pipeline SwiftBar integration" do
  let(:script_path) { File.expand_path("../../bin/just3ws-media-pipeline-swiftbar", __dir__) }

  def render_menu(quota: {}, **payload)
    response = instance_double(Net::HTTPOK, code: "200", body: JSON.generate(payload.merge(quota: quota)))
    http = instance_double(Net::HTTP)
    allow(Net::HTTP).to receive(:new).and_return(http)
    allow(http).to receive(:open_timeout=)
    allow(http).to receive(:read_timeout=)
    allow(http).to receive(:request).and_return(response)
    allow(Open3).to receive(:capture3).and_return(["200", "", instance_double(Process::Status, success?: true)])
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with(PipelineConfigService.corrupt_ledger).and_return(false)

    output = StringIO.new
    original_stdout = $stdout
    begin
      $stdout = output
      load(script_path, true)
    ensure
      $stdout = original_stdout
    end
    output.string
  end

  it "renders current ownership, asset counts, hold reasons, and asset inspection links" do
    menu = render_menu(
      targets: [{ slug: "errata", series_name: "Errata", asset_count: 2, playlist_id: "playlist" }],
      queues: { blocked: 1, failed: 1 },
      queue_items: { failed: [{ id: 42, target_slug: "errata", filename: "clip.mp4", error_message: "Failed" }] }
    )

    expect(menu).to include("Patreon Creator Hub | href=https://patreon.com/just3ws")
    expect(menu).to include("Errata (2 assets)", "Blocked (Operator or Quota Hold): 1", "Enriching (ztranscribe)")
    expect(menu).to include("href=#{PipelineConfigService.public_url}/media_assets/42")
    expect(menu).to include("Scan Intake Queues")
  end

  it "uses the configured publish reserve rather than the historical quota threshold" do
    allow(PipelineConfigService).to receive(:publish_unit_cost).and_return(501)

    expect(render_menu(quota: { remaining_units: 501 })).to include("YouTube Quota: READY")
    expect(render_menu(quota: { remaining_units: 500 })).to include("YouTube Quota: LOW")
  end

  it "reports exhausted video inserts even with endpoint quota remaining" do
    menu = render_menu(quota: { remaining_units: 9000, video_insert_calls_remaining: 0 })

    expect(menu).to include("YouTube Quota: VIDEO INSERT LIMIT (9000 endpoint units left)")
    expect(menu).not_to include("YouTube Quota: READY")
  end

  it "surfaces site context availability when the pipeline service is offline" do
    env = {
      "MEDIA_PIPELINE_INTERNAL_URL" => "http://127.0.0.1:1",
      "MEDIA_PIPELINE_PUBLIC_URL" => "http://127.0.0.1:1",
      "JUST3WS_SITE_URL" => "http://127.0.0.1:1"
    }

    stdout, _stderr, status = Open3.capture3(env, script_path)

    expect(status.success?).to be(true)
    expect(stdout).to include("just3ws Site Context: UNAVAILABLE")
    expect(stdout).to include("Site Context & Publication Surface")
    expect(stdout).to include("Context Lookup: UNAVAILABLE")
    expect(stdout).to include("Status API unavailable at http://127.0.0.1:1")
    expect(stdout).to include("Open Pipeline Cockpit | href=http://127.0.0.1:1")
    expect(stdout).not_to include("Start Server")
  end
end
