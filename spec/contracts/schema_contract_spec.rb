# frozen_string_literal: true

require "rails_helper"
require "yaml"
require "json"

RSpec.describe "Schema & Architecture Contracts", type: :request do
  describe "OpenAPI 3.1 Contract" do
    let(:openapi_path) { Rails.root.join("docs/openapi.yaml") }
    let(:public_openapi_path) { Rails.root.join("public/openapi.yaml") }

    it "has valid YAML syntax in docs and public directories" do
      expect(File.exist?(openapi_path)).to be true
      expect(File.exist?(public_openapi_path)).to be true

      spec = YAML.safe_load_file(openapi_path)
      expect(YAML.safe_load_file(public_openapi_path)).to eq(spec)
      expect(spec["openapi"]).to eq("3.1.0")
      expect(spec["info"]["title"]).to eq("Media Publication Pipeline API")
      expect(spec["paths"]).to include("/api/status", "/live/stream", "/operations/scan", "/operations/sync_targets")
    end
  end

  describe "JSON Schema Contract for /api/status" do
    let(:schema_path) { Rails.root.join("docs/schemas/status.schema.json") }
    let(:schema) { JSON.parse(File.read(schema_path)) }

    it "documents every lifecycle state emitted in recent events" do
      states = MediaAsset.aasm.states.map { |state| state.name.to_s }
      json_states = schema.dig("properties", "recent_events", "items", "properties", "status", "enum")
      openapi = YAML.safe_load_file(Rails.root.join("docs/openapi.yaml"))
      openapi_states = openapi.dig("components", "schemas", "RecentEvent", "properties", "status", "enum")

      expect(json_states).to match_array(states)
      expect(openapi_states).to match_array(states)
    end

    it "validates that /api/status response matches the JSON schema structure" do
      get "/api/status"
      expect(response).to have_http_status(:ok)

      data = JSON.parse(response.body)

      # Validate top-level required properties
      schema["required"].each do |required_prop|
        expect(data).to have_key(required_prop), "Missing required property: #{required_prop}"
      end

      # Validate queues properties
      schema["properties"]["queues"]["required"].each do |q|
        expect(data["queues"]).to have_key(q)
        expect(data["queues"][q]).to be_a(Integer)
      end

      # Validate quota properties
      expect(data["quota"]).to have_key("in_cooldown")
      expect([true, false]).to include(data["quota"]["in_cooldown"])

      # Validate telemetry properties
      schema["properties"]["telemetry"]["required"].each do |t|
        expect(data["telemetry"]).to have_key(t)
      end

      expect(data["service"]).to eq("media-pipeline")
      expect(data["port"]).to eq(32000)
    end
  end

  describe "Zero Em Dash Compliance" do
    it "ensures no em dashes exist in app, spec, docs, or config files" do
      files_to_check = Dir.glob(Rails.root.join("{app,config,docs,spec}/**/*.{rb,yml,yaml,md,json,erb}"))
      violations = []

      files_to_check.each do |file|
        next if file.include?("/coverage/") || file.include?("/doc/yard/")
        content = File.read(file)
        if content.include?("\u2014")
          violations << file.sub(Rails.root.to_s, "")
        end
      end

      expect(violations).to be_empty, "Files containing em dashes: #{violations.join(', ')}"
    end
  end
end
