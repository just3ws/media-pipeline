# frozen_string_literal: true

require "rails_helper"

RSpec.describe "GraphQL API", type: :request do
  let!(:target) do
    MediaTarget.create!(
      slug: "the-sound-above",
      series_name: "The Sound Above",
      playlist_id: "PLVcmLmfz2uyA",
      archetype: "technical_rewatch"
    )
  end

  let!(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "episode-00.mp4",
      status: "processed",
      title: "Episode 00: Provenance",
      video_id: "abc123vid"
    )
  end

  describe "POST /graphql (pipelineStatus query)" do
    let(:query) do
      <<~GQL
        query GetStatus {
          pipelineStatus {
            service
            port
            host
            queues {
              pending
              processing
              enriched
              quotaWait
              blocked
              failed
              processed
            }
            targets {
              slug
              seriesName
              playlistId
              assetCount
            }
          }
        }
      GQL
    end

    it "returns real-time pipeline status and target breakdown" do
      post "/graphql", params: { query: query }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      data = json.dig("data", "pipelineStatus")

      expect(data["service"]).to eq("media-pipeline")
      expect(data["port"]).to eq(32000)
      expect(data["host"]).to eq("media-pipeline.localhost")
      expect(data.dig("queues", "processed")).to eq(1)
      expect(data.dig("queues", "quotaWait")).to eq(0)
      expect(data["targets"].first["slug"]).to eq("the-sound-above")
      expect(data["targets"].first["assetCount"]).to eq(1)
    end

    it "reports enriched assets waiting for YouTube quota" do
      MediaAsset.create!(media_target: target, filename: "waiting-for-quota.mp4", status: "enriched")
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(true)

      post "/graphql", params: { query: query }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["errors"]).to be_nil
      expect(json.dig("data", "pipelineStatus", "queues", "enriched")).to eq(1)
      expect(json.dig("data", "pipelineStatus", "queues", "quotaWait")).to eq(1)
    end
  end

  describe "POST /graphql (mediaTargets & mediaAssets queries)" do
    let(:query) do
      <<~GQL
        query GetMedia {
          mediaTargets {
            slug
            seriesName
            mediaAssets {
              id
              filename
              status
              title
              videoId
            }
          }
          mediaAsset(id: "#{asset.id}") {
            filename
            title
            status
          }
        }
      GQL
    end

    it "returns media targets with nested assets and single asset lookup" do
      post "/graphql", params: { query: query }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)

      target_data = json.dig("data", "mediaTargets").first
      expect(target_data["slug"]).to eq("the-sound-above")
      expect(target_data["mediaAssets"].first["filename"]).to eq("episode-00.mp4")

      single_asset = json.dig("data", "mediaAsset")
      expect(single_asset["filename"]).to eq("episode-00.mp4")
      expect(single_asset["title"]).to eq("Episode 00: Provenance")
    end
  end

  describe "POST /graphql (Mutations)" do
    describe "triggerScan" do
      let(:mutation) do
        <<~GQL
          mutation {
            triggerScan(input: {}) {
              status
              message
            }
          }
        GQL
      end

      it "dispatches ScanIntakeQueuesJob" do
        expect {
          post "/graphql", params: { query: mutation }
        }.to have_enqueued_job(ScanIntakeQueuesJob)

        expect(response).to have_http_status(:ok)
        json = JSON.parse(response.body)
        expect(json.dig("data", "triggerScan", "status")).to eq("enqueued")
      end
    end

    describe "retryAsset" do
      let!(:failed_asset) do
        MediaAsset.create!(
          media_target: target,
          filename: "failed_upload.mp4",
          status: "failed",
          error_message: "Network reset by peer"
        )
      end

      let(:mutation) do
        <<~GQL
          mutation {
            retryAsset(input: { id: "#{failed_asset.id}" }) {
              success
              errors
              asset {
                id
                status
              }
            }
          }
        GQL
      end

      it "re-queues the asset and dispatches ProcessMediaAssetJob" do
        expect {
          post "/graphql", params: { query: mutation }
        }.to have_enqueued_job(ProcessMediaAssetJob).with(failed_asset.id)

        expect(response).to have_http_status(:ok)
        json = JSON.parse(response.body)
        data = json.dig("data", "retryAsset")

        expect(data["success"]).to be true
        expect(data["errors"]).to be_empty
        expect(data.dig("asset", "status")).to eq("pending")
        expect(failed_asset.reload.status).to eq("pending")
      end
    end
  end
end
