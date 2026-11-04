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
  has_many :media_assets, dependent: :restrict_with_error

  validates :slug, presence: true, uniqueness: true
  validates :playlist_id, presence: true
  validates :series_name, presence: true

  def test_only?
    self[:test_only]
  end
end
