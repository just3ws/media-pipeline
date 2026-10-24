class CreateMediaAssets < ActiveRecord::Migration[8.1]
  def change
    create_table :media_assets do |t|
      t.references :media_target, null: false, foreign_key: true
      t.string :filename
      t.string :file_path
      t.integer :file_size_bytes
      t.string :status
      t.string :title
      t.text :description
      t.json :tags
      t.string :privacy
      t.string :video_id
      t.string :youtube_playlist_id
      t.text :error_message
      t.text :error_context
      t.json :sidecar_data
      t.text :transcript_text
      t.text :transcript_vtt

      t.timestamps
    end
  end
end
