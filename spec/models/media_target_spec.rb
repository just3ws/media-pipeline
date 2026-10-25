# frozen_string_literal: true

require "rails_helper"

# == Schema Information
#
# Table name: media_targets
#
#  id                   :integer          not null, primary key
#  archetype            :string
#  channel_handle       :string
#  default_privacy      :string
#  description_template :text
#  ephemerality_enabled :boolean
#  intro_structure      :text
#  outro_structure      :text
#  publication_context  :text
#  series_name          :string
#  slug                 :string
#  tags                 :json
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  category_id          :string
#  playlist_id          :string
#  vault_playlist_id    :string
#
# Indexes
#
#  index_media_targets_on_slug  (slug) UNIQUE
#
RSpec.describe MediaTarget, type: :model do
  describe "validations" do
    subject(:target) do
      described_class.new(
        slug: "the-sound-above",
        series_name: "The Sound Above",
        playlist_id: "PLVcmLmfz2uyA"
      )
    end

    it "is valid with required attributes" do
      expect(target).to be_valid
    end

    it "validates presence of slug" do
      target.slug = nil
      expect(target).not_to be_valid
      expect(target.errors[:slug]).to include("can't be blank")
    end

    it "validates uniqueness of slug" do
      target.save!
      duplicate = described_class.new(
        slug: "the-sound-above",
        series_name: "Duplicate",
        playlist_id: "PLDifferent123"
      )
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:slug]).to include("has already been taken")
    end

    it "validates presence of series_name" do
      target.series_name = nil
      expect(target).not_to be_valid
      expect(target.errors[:series_name]).to include("can't be blank")
    end

    it "validates presence of playlist_id" do
      target.playlist_id = nil
      expect(target).not_to be_valid
      expect(target.errors[:playlist_id]).to include("can't be blank")
    end
  end

  describe "associations" do
    it "has many media_assets" do
      target = described_class.create!(
        slug: "ramblin-amblin",
        series_name: "Ramblin' & Amblin'",
        playlist_id: "PLNtb969T2-l0"
      )
      asset = target.media_assets.create!(
        filename: "VID_20261024_01.mp4",
        file_path: "/path/to/vid.mp4"
      )

      expect(target.media_assets).to include(asset)
    end

    it "restricts deletion when media assets exist" do
      target = described_class.create!(
        slug: "phalanx-duel",
        series_name: "Phalanx Duel",
        playlist_id: "PLHenvAZhJjHo"
      )
      target.media_assets.create!(
        filename: "demo.mp4",
        file_path: "/path/to/demo.mp4"
      )

      expect { target.destroy }.not_to change(described_class, :count)
      expect(target.errors[:base]).to be_present
    end
  end
end
