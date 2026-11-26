# frozen_string_literal: true

class CreateYoutubeDatalakeTables < ActiveRecord::Migration[8.1]
  def change
    create_table :youtube_videos do |t|
      t.string :video_id, null: false
      t.bigint :media_asset_id
      t.string :channel_id
      t.string :title
      t.text :description
      t.jsonb :tags, default: [], null: false
      t.string :category_id
      t.string :privacy_status
      t.string :upload_status
      t.string :default_language
      t.string :default_audio_language
      t.integer :duration_seconds
      t.datetime :published_at
      t.bigint :view_count, default: 0, null: false
      t.bigint :like_count, default: 0, null: false
      t.bigint :comment_count, default: 0, null: false
      t.jsonb :playlist_ids, default: [], null: false
      t.string :etag
      t.jsonb :raw_payload, default: {}, null: false
      t.datetime :synced_at
      t.datetime :missing_on_youtube_at
      t.timestamps
    end

    add_index :youtube_videos, :video_id, unique: true
    add_index :youtube_videos, :media_asset_id
    add_index :youtube_videos, :privacy_status
    add_index :youtube_videos, :published_at
    add_index :youtube_videos, :synced_at
    add_foreign_key :youtube_videos, :media_assets, on_delete: :nullify

    create_table :youtube_video_snapshots do |t|
      t.bigint :youtube_video_id, null: false
      t.date :captured_on, null: false
      t.string :privacy_status
      t.bigint :view_count, default: 0, null: false
      t.bigint :like_count, default: 0, null: false
      t.bigint :comment_count, default: 0, null: false
      t.string :title_sha256
      t.string :description_sha256
      t.jsonb :playlist_ids, default: [], null: false
      t.timestamps
    end

    add_index :youtube_video_snapshots, [:youtube_video_id, :captured_on],
              unique: true,
              name: "index_yt_video_snapshots_on_video_and_date"
    add_index :youtube_video_snapshots, :captured_on
    add_foreign_key :youtube_video_snapshots, :youtube_videos, on_delete: :cascade

    create_table :youtube_playlists do |t|
      t.string :playlist_id, null: false
      t.bigint :media_target_id
      t.string :title
      t.text :description
      t.string :privacy_status
      t.integer :item_count, default: 0, null: false
      t.jsonb :video_ids, default: [], null: false
      t.string :etag
      t.datetime :synced_at
      t.timestamps
    end

    add_index :youtube_playlists, :playlist_id, unique: true
    add_index :youtube_playlists, :media_target_id
    add_foreign_key :youtube_playlists, :media_targets, on_delete: :nullify
  end
end
