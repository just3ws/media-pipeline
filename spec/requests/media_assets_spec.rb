# frozen_string_literal: true

require "rails_helper"

RSpec.describe "MediaAssets", type: :request do
  let(:target) do
    MediaTarget.create!(
      slug: "test-series",
      series_name: "Test Series",
      playlist_id: "PLTest123"
    )
  end

  let!(:asset) do
    MediaAsset.create!(editorial_review_required: false,
      media_target: target,
      filename: "test_recording.mp4",
      status: "processed",
      title: "Initial Title",
      description: "Initial description",
      video_id: "yt_123456",
      social_copy: "Check out this talk on YouTube!",
      lessons_learned: "Microphone gain was set too high."
    )
  end

  before do
    allow(SiteSyncService).to receive(:sync_asset!)
  end

  describe "GET /media_assets" do
    it "renders the assets index page successfully" do
      get media_assets_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Initial Title")
      expect(response.body).to include("test_recording.mp4")
    end

    it "exports assets in TSV format" do
      get media_assets_path(format: :tsv)
      expect(response).to have_http_status(:ok)
      expect(response.content_type).to include("text/tab-separated-values")
      expect(response.body).to include("ID\tSTATUS\tTARGET\tVIDEO_ID\tUPDATED_AT\tTITLE\tLESSONS_LEARNED\tSOCIAL_COPY")
      expect(response.body).to include("test-series\tyt_123456")
      expect(response.body).to include("Microphone gain was set too high.")
    end
  end

  describe "GET /media_assets/:id" do
    it "renders the show view with details" do
      MediaAsset.create!(editorial_review_required: false, media_target: target, filename: "canonical_recording.mp4", status: "processed", title: "Canonical recording")

      get media_asset_path(asset)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Initial Title")
      expect(response.body).to include("Microphone gain was set too high.")
      expect(response.body).to include("Check out this talk on YouTube!")
      expect(response.body).to include("Mark private and link as duplicate")
      expect(response.body).to include("canonical_recording.mp4")
    end

    it "shows the active guards and the missing-transcription bypass only when it is the sole blocker" do
      held_asset = MediaAsset.create!(editorial_review_required: false, media_target: target,
        filename: "silent_video.mp4", file_path: "/tmp/silent_video.mp4", status: "failed",
        error_message: "Transcription required")

      get media_asset_path(held_asset)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Publication guards", "Transcript and caption requirement", "Bypass transcription check and publish without captions")
    end

    it "keeps the no-audio bypass unavailable while editorial review is uncleared" do
      held_asset = MediaAsset.create!(editorial_review_required: true, media_target: target,
        filename: "code_camp_silent.mp4", file_path: "/tmp/code_camp_silent.mp4", status: "failed",
        error_message: "ffmpeg audio extraction failed: no stream")

      get media_asset_path(held_asset)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Audio stream unavailable", "Transcript and caption requirement", "Editorial review required")
      expect(response.body).not_to include("Bypass no-audio and transcription checks")
    end
  end

  describe "GET /media_assets/:id/edit" do
    it "renders the edit form with pipeline state banner and action choices" do
      get edit_media_asset_path(asset)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Edit Media Record")
      expect(response.body).to include("Pipeline Status: processed")
      expect(response.body).to include("Save Local Record Only")
      expect(response.body).to include("Save &amp; Push to YouTube Now")
      expect(response.body).to include("Initial Title")
    end
  end

  describe "PATCH /media_assets/:id" do
    it "updates metadata locally without calling YouTube when save_local is chosen" do
      expect(YoutubeClient).not_to receive(:new)

      patch media_asset_path(asset), params: {
        commit_action: "save_local",
        media_asset: {
          title: "Updated Title Locally",
          social_copy: "New broadcast blurb",
          lessons_learned: "Fixed the mic level."
        }
      }

      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(response.body).to include("Updated Title Locally")
      expect(response.body).to include("YouTube video yt_123456 was not updated")

      asset.reload
      expect(asset.title).to eq("Updated Title Locally")
      expect(asset.social_copy).to eq("New broadcast blurb")
      expect(asset.lessons_learned).to eq("Fixed the mic level.")
    end

    it "pushes metadata updates to YouTube when save_and_push is chosen" do
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:update_video).with("yt_123456", any_args).and_return({ "id" => "yt_123456" })

      patch media_asset_path(asset), params: {
        commit_action: "save_and_push",
        media_asset: {
          title: "Pushed to YouTube Title",
          social_copy: "New broadcast blurb"
        }
      }

      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(response.body).to include("Pushed to YouTube Title")
      expect(response.body).to include("Propagated updates to YouTube")

      asset.reload
      expect(asset.title).to eq("Pushed to YouTube Title")
    end

    it "saves pre-flight metadata on an unprocessed asset without attempting YouTube sync" do
      pending_asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: "VID_20261026_090000.mp4",
        status: "pending"
      )

      expect(YoutubeClient).not_to receive(:new)

      patch media_asset_path(pending_asset), params: {
        commit_action: "save_local",
        media_asset: {
          title: "Custom Pre-Flight Title",
          description: "Custom pre-flight description notes."
        }
      }

      expect(response).to redirect_to(media_asset_path(pending_asset))
      follow_redirect!
      expect(response.body).to include("Custom Pre-Flight Title")
      expect(response.body).to include("Saved pre-flight metadata")

      pending_asset.reload
      expect(pending_asset.title).to eq("Custom Pre-Flight Title")
      expect(pending_asset.description).to eq("Custom pre-flight description notes.")
    end
  end

  describe "POST /media_assets/:id/propagate" do
    it "calls YoutubeClient and redirects with success message" do
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:update_video).with("yt_123456", any_args).and_return({ "id" => "yt_123456" })

      post propagate_media_asset_path(asset)
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("Successfully propagated")
    end
  end

  describe "POST /media_assets/:id/set_privacy" do
    it "updates privacy locally and syncs to YouTube" do
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:update_video).with("yt_123456", hash_including("status" => { "privacyStatus" => "private" })).and_return({ "id" => "yt_123456", "status" => { "privacyStatus" => "private" } })

      post set_privacy_media_asset_path(asset), params: { privacy: "private" }
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("YouTube confirmed PRIVATE visibility")

      asset.reload
      expect(asset.privacy).to eq("private")
    end

    it "rejects invalid privacy options" do
      post set_privacy_media_asset_path(asset), params: { privacy: "invalid_status" }
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:alert]).to include("Invalid privacy setting")
    end
  end

  describe "POST /media_assets/:id/mark_duplicate" do
    before do
      allow(PanoramicTrailService).to receive(:ensure_run!).and_return(nil)
    end

    let!(:canonical_asset) do
      MediaAsset.create!(editorial_review_required: false, media_target: target, filename: "canonical_recording.mp4", status: "processed",
        title: "Canonical recording", video_id: "yt_canonical")
    end

    it "confirms YouTube privacy before linking and retracting the duplicate" do
      asset.update!(privacy: "public", evergreen: true)
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:set_video_privacy).with("yt_123456", "private").ordered do
        expect(MediaAsset.find(asset.id).status).to eq("processed")
        expect(MediaAsset.find(asset.id).privacy).to eq("public")
        { "id" => "yt_123456", "status" => { "privacyStatus" => "private" } }
      end
      expect(SiteSyncService).to receive(:sync_asset!).with(satisfy { |record| record.id == asset.id && record.duplicate? && record.privacy == "private" }).ordered

      post mark_duplicate_media_asset_path(asset), params: { canonical_asset_id: canonical_asset.id }

      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("private on YouTube and linked as a duplicate")

      asset.reload
      expect(asset).to be_duplicate
      expect(asset.duplicate_of).to eq(canonical_asset)
      expect(asset.privacy).to eq("private")
      expect(asset.evergreen).to be(false)
      event = asset.media_asset_events.find_by!(event_type: "duplicate_marked_by_operator")
      expect(event.details).to include("canonical_asset_id" => canonical_asset.id, "source" => "dashboard",
        "privacy" => "private", "remote_privacy_confirmed" => true)
    end

    it "leaves local state unchanged unless YouTube confirms private visibility" do
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:set_video_privacy).with("yt_123456", "private")
        .and_return({ "id" => "yt_123456", "status" => { "privacyStatus" => "public" } })
      expect(SiteSyncService).not_to receive(:sync_asset!)

      post mark_duplicate_media_asset_path(asset), params: { canonical_asset_id: canonical_asset.id }

      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:alert]).to include("YouTube did not confirm")
      asset.reload
      expect(asset).to be_processed
      expect(asset.privacy).not_to eq("private")
      expect(asset.duplicate_of_id).to be_nil
      expect(asset.media_asset_events.where(event_type: "duplicate_marked_by_operator")).to be_empty
    end

    it "rejects a canonical asset from another target" do
      other_target = MediaTarget.create!(slug: "other-series", series_name: "Other Series", playlist_id: "PLOther123")
      other_asset = MediaAsset.create!(editorial_review_required: false, media_target: other_target, filename: "other.mp4", status: "processed")
      expect(YoutubeClient).not_to receive(:new)

      post mark_duplicate_media_asset_path(asset), params: { canonical_asset_id: other_asset.id }

      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:alert]).to include("canonical asset from this target")
      asset.reload
      expect(asset).to be_processed
      expect(asset.duplicate_of_id).to be_nil
    end

    it "marks an unpublished duplicate locally without creating a YouTube client" do
      unpublished = MediaAsset.create!(editorial_review_required: false, media_target: target, filename: "unpublished-copy.mp4", status: "blocked")
      expect(YoutubeClient).not_to receive(:new)
      expect(SiteSyncService).not_to receive(:sync_asset!)

      post mark_duplicate_media_asset_path(unpublished), params: { canonical_asset_id: canonical_asset.id }

      expect(response).to redirect_to(media_asset_path(unpublished))
      follow_redirect!
      expect(flash[:notice]).to include("No YouTube video is attached")
      unpublished.reload
      expect(unpublished).to be_duplicate
      expect(unpublished.duplicate_of).to eq(canonical_asset)
      expect(unpublished.privacy).to eq("private")
    end
  end

  describe "POST /media_assets/:id/toggle_evergreen" do
    it "pins an asset as evergreen, sets privacy to public, and syncs to YouTube and target playlist" do
      asset.update!(privacy: "private", evergreen: false)
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:update_video).with("yt_123456", hash_including("status" => { "privacyStatus" => "public" })).and_return({ "id" => "yt_123456", "status" => { "privacyStatus" => "public" } })
      expect(client_double).to receive(:add_playlist_item).with("PLTest123", "yt_123456").and_return({ "id" => "pli_evergreen" })

      post toggle_evergreen_media_asset_path(asset), params: { evergreen: "true" }
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("pinned as EVERGREEN")
      expect(response.body).to include("EVERGREEN PINNED")

      asset.reload
      expect(asset.evergreen).to be(true)
      expect(asset.evergreen_requested).to be(true)
      expect(asset.privacy).to eq("public")
    end

    it "unpins an evergreen asset when toggled off" do
      asset.update!(privacy: "public", evergreen: true, evergreen_requested: true)

      post toggle_evergreen_media_asset_path(asset), params: { evergreen: "false" }
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("unpin requested")

      asset.reload
      expect(asset.evergreen).to be(true)
      expect(asset.evergreen_requested).to be(false)
    end
  end

  describe "POST /media_assets/:id/sync_captions" do
    it "uploads WebVTT captions to YouTube" do
      asset.update!(transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nSpoken content")
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:upload_caption).with("yt_123456", asset.transcript_vtt).and_return({ "id" => "cap_123" })

      post sync_captions_media_asset_path(asset)
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("Successfully uploaded WebVTT captions")
    end
  end

  describe "POST /media_assets/:id/sync_playlist" do
    it "adds video to target playlist" do
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:add_playlist_item).with("PLTest123", "yt_123456").and_return({ "id" => "pli_123" })

      post sync_playlist_media_asset_path(asset)
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("Added video yt_123456 to playlist PLTest123")
    end
  end

  describe "POST /media_assets/:id/refresh_stats" do
    it "refreshes stats from YouTube" do
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:get_video).with("yt_123456").and_return({
        "status" => { "privacyStatus" => "public" },
        "statistics" => { "viewCount" => "42", "likeCount" => "7", "commentCount" => "2" }
      })

      post refresh_stats_media_asset_path(asset)
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("Refreshed YouTube stats: 42 views, 7 likes, 2 comments, remote privacy: public")

      asset.reload
      expect(asset.privacy).to eq("public")
    end
  end

  describe "POST /media_assets/:id/complete_editorial_review" do
    it "records a passing review and releases an editorial hold" do
      asset.update!(status: :blocked, editorial_review_required: true,
        error_message: "Editorial review required before publication.")

      post complete_editorial_review_media_asset_path(asset), params: {
        editorial_review: {
          decision: "publish",
          recording_quality: "complete",
          consent_status: "not_applicable",
          rights_status: "cleared",
          sensitive_content_status: "cleared",
          metadata_approved: "1",
          rationale: "Complete recording; metadata accurately describes it."
        }
      }

      expect(response).to redirect_to(media_asset_path(asset))
      expect(asset.reload.status).to eq("enriched")
      expect(asset.editorial_review).to be_publication_cleared
      expect(asset.media_asset_events.where(event_type: "editorial_review_completed")).to exist
    end

    it "does not release a review with unresolved consent" do
      asset.update!(status: :blocked, editorial_review_required: true,
        error_message: "Editorial review required before publication.")

      post complete_editorial_review_media_asset_path(asset), params: {
        editorial_review: {
          decision: "publish",
          recording_quality: "complete",
          consent_status: "needs_review",
          rights_status: "cleared",
          sensitive_content_status: "cleared",
          metadata_approved: "1",
          rationale: "Consent remains unresolved."
        }
      }

      expect(asset.reload.status).to eq("blocked")
      expect(asset.editorial_review).not_to be_publication_cleared
    end
  end
end
