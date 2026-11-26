# frozen_string_literal: true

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
#  test_only            :boolean          default(FALSE), not null
#  transcription_prompt :text
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  category_id          :string
#  playlist_id          :string
#  vault_playlist_id    :string
#  panoramic_flow_id    :string           default("media-publication.v3"), not null
#
# Indexes
#
#  index_media_targets_on_slug  (slug) UNIQUE
#
class MediaTarget < ApplicationRecord
  EDITORIAL_TIERS = {
    "panoramic-view-tracer" => :synthetic_tracer,
    "phalanx-duel" => :curated_vault,
    "chicago-code-camp" => :curated_vault,
    "studio-workbench" => :solo_desk,
    "errata" => :solo_desk,
    "ramblin-aimblin" => :policy_synthesis,
    "ramblin-amblin" => :public_field,
    "the-sound-above" => :flagship_oral,
    "marginalia" => :flagship_oral
  }.freeze

  has_many :media_assets, dependent: :restrict_with_error

  validates :slug, presence: true, uniqueness: true
  validates :playlist_id, presence: true
  validates :series_name, presence: true

  def test_only?
    self[:test_only]
  end

  def youtube_contains_synthetic_media?
    self[:youtube_contains_synthetic_media]
  end

  def editorial_tier
    EDITORIAL_TIERS[slug]
  end

  def synthetic_editorial_bypass?
    test_only? && editorial_tier == :synthetic_tracer && !editorial_review_required?
  end
end
