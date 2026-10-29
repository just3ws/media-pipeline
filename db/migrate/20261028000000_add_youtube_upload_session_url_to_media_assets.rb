# frozen_string_literal: true

class AddYoutubeUploadSessionUrlToMediaAssets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :youtube_upload_session_url, :text
  end
end
