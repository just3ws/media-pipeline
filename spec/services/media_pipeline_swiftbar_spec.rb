# frozen_string_literal: true

require "spec_helper"
require "open3"

RSpec.describe "Media Pipeline SwiftBar integration" do
  let(:script_path) { File.expand_path("../../bin/just3ws-media-pipeline-swiftbar", __dir__) }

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
  end
end
