# frozen_string_literal: true

require "rails_helper"

RSpec.describe "GraphQL Schema & Endpoint Contract", type: :request do
  it "matches the tracked docs/schema.graphql SDL with zero drift" do
    tracked_sdl = Rails.root.join("docs/schema.graphql").read
    expect(MediaPipelineSchema.to_definition).to eq(tracked_sdl)
  end

  it "enforces query depth, complexity, and token safety limits" do
    expect(MediaPipelineSchema.max_depth).to eq(15)
    expect(MediaPipelineSchema.max_complexity).to eq(250)
    expect(MediaPipelineSchema.max_query_string_tokens).to eq(5000)
  end

  it "resolves concrete object types for Relay/union resolution" do
    expect(MediaPipelineSchema.resolve_type(nil, MediaAsset.new, nil).first).to eq(Types::MediaAssetType)
    expect(MediaPipelineSchema.resolve_type(nil, MediaTarget.new, nil).first).to eq(Types::MediaTargetType)
  end

  it "executes read-only pipelineStatus, dataloader associations, and cross-context queries via POST /graphql" do
    post "/graphql", params: {
      query: <<~GQL
        {
          pipelineStatus { service port queues { pending processed failed } }
          mediaTargets { slug }
          mediaAssets(limit: 5) {
            id
            status
            mediaTarget { slug }
            editorialReview { decision }
            youtubeVideo { videoId viewCount }
            latestPanoramicRun { id flowId status }
          }
          panoramicRuns(limit: 5) { id flowId status }
          proofCertificate
        }
      GQL
    }
    expect(response).to have_http_status(:ok)
    body = JSON.parse(response.body)
    expect(body["errors"]).to be_nil
    expect(body.dig("data", "pipelineStatus", "service")).to eq("media-pipeline")
    expect(body.dig("data", "proofCertificate", "status")).to eq("PROVED")
  end
end
