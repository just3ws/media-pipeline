# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_10_26_131212) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vector"

  create_table "ahoy_events", force: :cascade do |t|
    t.integer "visit_id"
    t.integer "user_id"
    t.string "name"
    t.text "properties"
    t.datetime "time"
    t.index ["name", "time"], name: "index_ahoy_events_on_name_and_time"
    t.index ["user_id"], name: "index_ahoy_events_on_user_id"
    t.index ["visit_id"], name: "index_ahoy_events_on_visit_id"
  end

  create_table "ahoy_visits", force: :cascade do |t|
    t.string "visit_token"
    t.string "visitor_token"
    t.integer "user_id"
    t.string "ip"
    t.text "user_agent"
    t.text "referrer"
    t.string "referring_domain"
    t.text "landing_page"
    t.string "browser"
    t.string "os"
    t.string "device_type"
    t.string "country"
    t.string "region"
    t.string "city"
    t.float "latitude"
    t.float "longitude"
    t.string "utm_source"
    t.string "utm_medium"
    t.string "utm_term"
    t.string "utm_content"
    t.string "utm_campaign"
    t.string "app_version"
    t.string "os_version"
    t.string "platform"
    t.datetime "started_at"
    t.index ["user_id"], name: "index_ahoy_visits_on_user_id"
    t.index ["visit_token"], name: "index_ahoy_visits_on_visit_token", unique: true
    t.index ["visitor_token", "started_at"], name: "index_ahoy_visits_on_visitor_token_and_started_at"
  end

  create_table "media_asset_chunks", force: :cascade do |t|
    t.bigint "media_asset_id", null: false
    t.integer "chunk_index", null: false
    t.float "start_seconds"
    t.float "end_seconds"
    t.text "content", null: false
    t.vector "embedding", limit: 768
    t.virtual "search_vector", type: :tsvector, as: "to_tsvector('english'::regconfig, COALESCE(content, ''::text))", stored: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["embedding"], name: "index_media_asset_chunks_on_embedding", opclass: :vector_cosine_ops, using: :hnsw
    t.index ["media_asset_id", "chunk_index"], name: "index_media_asset_chunks_on_media_asset_id_and_chunk_index", unique: true
    t.index ["media_asset_id"], name: "index_media_asset_chunks_on_media_asset_id"
    t.index ["search_vector"], name: "index_media_asset_chunks_on_search_vector", using: :gin
  end

  create_table "media_asset_events", force: :cascade do |t|
    t.integer "media_asset_id", null: false
    t.string "event_type", null: false
    t.string "from_status"
    t.string "to_status"
    t.integer "duration_ms"
    t.json "details"
    t.datetime "created_at", null: false
    t.index ["media_asset_id", "created_at"], name: "index_media_asset_events_on_media_asset_id_and_created_at"
    t.index ["media_asset_id"], name: "index_media_asset_events_on_media_asset_id"
  end

  create_table "media_asset_versions", force: :cascade do |t|
    t.integer "media_asset_id", null: false
    t.string "title"
    t.text "description"
    t.json "tags"
    t.text "social_copy"
    t.text "lessons_learned"
    t.string "privacy"
    t.string "source", default: "manual_edit"
    t.datetime "created_at", null: false
    t.index ["media_asset_id", "created_at"], name: "index_media_asset_versions_on_media_asset_id_and_created_at"
    t.index ["media_asset_id"], name: "index_media_asset_versions_on_media_asset_id"
  end

  create_table "media_assets", force: :cascade do |t|
    t.integer "media_target_id", null: false
    t.string "filename"
    t.string "file_path"
    t.bigint "file_size_bytes"
    t.string "status"
    t.string "title"
    t.text "description"
    t.json "tags"
    t.string "privacy"
    t.string "video_id"
    t.string "youtube_playlist_id"
    t.text "error_message"
    t.text "error_context"
    t.json "sidecar_data"
    t.text "transcript_text"
    t.text "transcript_vtt"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "social_copy"
    t.text "publication_notes"
    t.text "lessons_learned"
    t.datetime "published_at"
    t.string "original_filename"
    t.float "duration_seconds"
    t.decimal "latitude", precision: 10, scale: 6
    t.decimal "longitude", precision: 10, scale: 6
    t.float "altitude"
    t.datetime "recorded_at"
    t.json "exif_metadata"
    t.string "sync_state", default: "pending_verification"
    t.json "sync_details"
    t.vector "embedding", limit: 768
    t.index ["embedding"], name: "index_media_assets_on_embedding", opclass: :vector_cosine_ops, using: :hnsw
    t.index ["latitude", "longitude"], name: "index_media_assets_on_latitude_and_longitude"
    t.index ["media_target_id"], name: "index_media_assets_on_media_target_id"
    t.index ["sync_state"], name: "index_media_assets_on_sync_state"
  end

  create_table "media_targets", force: :cascade do |t|
    t.string "slug"
    t.string "playlist_id"
    t.string "series_name"
    t.string "archetype"
    t.string "category_id"
    t.string "default_privacy"
    t.boolean "ephemerality_enabled"
    t.string "vault_playlist_id"
    t.json "tags"
    t.text "description_template"
    t.text "intro_structure"
    t.text "outro_structure"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "channel_handle"
    t.text "publication_context"
    t.integer "media_assets_count", default: 0, null: false
    t.index ["slug"], name: "index_media_targets_on_slug", unique: true
  end

  add_foreign_key "media_asset_chunks", "media_assets"
  add_foreign_key "media_asset_events", "media_assets"
  add_foreign_key "media_asset_versions", "media_assets"
  add_foreign_key "media_assets", "media_targets"
end
