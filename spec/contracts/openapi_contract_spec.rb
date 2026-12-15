# frozen_string_literal: true

require "rails_helper"
require "yaml"
require "json_schemer"

RSpec.describe "OpenAPI 3.1 Contract Parity", type: :request do
  let(:spec_path) { Rails.root.join("docs/openapi.yaml") }
  let(:openapi) { YAML.safe_load_file(spec_path, aliases: true) }

  it "declares valid OpenAPI 3.1 metadata and non-empty paths" do
    expect(openapi["openapi"]).to start_with("3.")
    expect(openapi["paths"]).to be_a(Hash)
    expect(openapi["paths"].keys).to include(
      "/api/status",
      "/api/capabilities",
      "/api/datalake",
      "/api/drift",
      "/api/plan",
      "/api/taxonomy",
      "/api/timeline",
      "/api/palette"
    )
  end

  it "matches every documented OpenAPI path to a live Rails or Engine route" do
    route_paths = Rails.application.routes.routes.map { |r| r.path.spec.to_s.sub(/\(\.:format\)\z/, "") }
    ztranscribe_paths = Ztranscribe::Engine.routes.routes.map { |r| "/ztranscribe#{r.path.spec.to_s.sub(/\(\.:format\)\z/, "")}" }
    all_routes = route_paths + ztranscribe_paths

    openapi.fetch("paths").each_key do |oa_path|
      rails_pattern = oa_path.gsub(/\{(\w+)\}/, ':\1')
      expect(all_routes).to include(rails_pattern), "OpenAPI path #{oa_path} (expected #{rails_pattern}) not found in Rails routes"
    end
  end

  it "validates /api/capabilities JSON response against json_schemer contract" do
    get "/api/capabilities"
    expect(response).to have_http_status(:ok)
    body = JSON.parse(response.body)

    schema = {
      "type" => "object",
      "required" => %w[schema_version service platform_version cli_commands mcp_tools],
      "properties" => {
        "schema_version" => { "type" => "string" },
        "service" => { "type" => "string" },
        "cli_commands" => { "type" => "array" },
        "mcp_tools" => { "type" => "array" }
      }
    }
    errors = JSONSchemer.schema(schema).validate(body).to_a
    expect(errors).to be_empty, "Capabilities payload failed schema validation: #{errors.inspect}"
  end
end
