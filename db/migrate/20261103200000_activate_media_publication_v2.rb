# frozen_string_literal: true

class ActivateMediaPublicationV2 < ActiveRecord::Migration[8.1]
  def up
    change_column_default :media_targets, :panoramic_flow_id, from: "media-publication.v1", to: "media-publication.v2"
    execute <<~SQL
      UPDATE media_targets
      SET panoramic_flow_id = 'media-publication.v2'
      WHERE panoramic_flow_id = 'media-publication.v1'
    SQL
  end

  def down
    change_column_default :media_targets, :panoramic_flow_id, from: "media-publication.v2", to: "media-publication.v1"
  end
end
