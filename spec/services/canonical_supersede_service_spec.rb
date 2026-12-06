# frozen_string_literal: true

require "rails_helper"

RSpec.describe CanonicalSupersedeService do
  let(:target) do
    MediaTarget.create!(slug: "phalanx-duel-spec-#{SecureRandom.hex(4)}", series_name: "Phalanx Duel",
                        playlist_id: "PL_PRIMARY", category_id: "28")
  end
  let(:legacy_asset) do
    MediaAsset.create!(media_target: target, filename: "old_vid_1.mp4", status: :processed, video_id: "OLD_VID_1",
                       title: "Combat Cascade Explained", description: "Original tutorial notes.", privacy: "public")
  end
  let(:canonical_asset) do
    MediaAsset.create!(media_target: target, filename: "new_vid_2.mp4", status: :processed, video_id: "NEW_VID_2",
                       title: "Combat Cascade & Column Overkill Explained", description: "Updated v2 tutorial.", privacy: "public")
  end
  let(:client) { instance_double(YoutubeClient) }

  it "marks a legacy asset unlisted with [Legacy] prefix, canonical pointer, and playlist removal" do
    expect(client).to receive(:update_video).with("OLD_VID_1", hash_including(
      snippet: hash_including(
        title: "[Legacy] Combat Cascade Explained",
        description: a_string_starting_with("Canonical version: https://www.youtube.com/watch?v=NEW_VID_2\n(Combat Cascade & Column Overkill Explained)\n\n---\n\nOriginal tutorial notes.")
      ),
      status: hash_including(privacyStatus: "unlisted")
    ))
    expect(client).to receive(:find_playlist_item_id).with("PL_PRIMARY", "OLD_VID_1").and_return("PLI_123")
    expect(client).to receive(:delete_playlist_item).with("PLI_123")

    result = described_class.supersede!(
      legacy_asset: legacy_asset,
      canonical_asset: canonical_asset,
      reason: "legacy",
      client: client
    )

    expect(result.superseded_by_id).to eq(canonical_asset.id)
    expect(result.superseded_reason).to eq("legacy")
    expect(result.privacy).to eq("unlisted")
    expect(result.title).to eq("[Legacy] Combat Cascade Explained")
    expect(result.media_asset_events.pluck(:event_type)).to include("superseded_by_canonical")
  end

  it "supports rough_cut and archived categories and resolves canonical chains" do
    v3 = MediaAsset.create!(media_target: target, filename: "new_vid_3.mp4", status: :processed, video_id: "NEW_VID_3",
                            title: "Combat Cascade v3", privacy: "public", canonical_slot: "phalanx-duel/combat-cascade")
    canonical_asset.update!(superseded_by: v3, superseded_reason: "archived")

    expect(client).to receive(:update_video).with("OLD_VID_1", hash_including(
      snippet: hash_including(
        title: "[Rough Cut] Combat Cascade Explained",
        description: a_string_starting_with("Canonical version: https://www.youtube.com/watch?v=NEW_VID_3\n")
      )
    ))
    expect(client).to receive(:find_playlist_item_id).with("PL_PRIMARY", "OLD_VID_1").and_return(nil)

    result = described_class.supersede!(
      legacy_asset: legacy_asset,
      canonical_asset: canonical_asset,
      reason: "rough_cut",
      client: client
    )

    expect(result.superseded_by_id).to eq(v3.id)
    expect(result.canonical_slot).to eq("phalanx-duel/combat-cascade")
  end

  it "rejects unknown supersede reasons" do
    expect do
      described_class.supersede!(
        legacy_asset: legacy_asset,
        canonical_asset: canonical_asset,
        reason: "sovereign",
        client: client
      )
    end.to raise_error(ArgumentError, /Invalid supersede reason/)
  end
end
