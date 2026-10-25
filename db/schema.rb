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

ActiveRecord::Schema[8.1].define(version: 2026_10_24_204840) do
  create_table "media_assets", force: :cascade do |t|
    t.integer "media_target_id", null: false
    t.string "filename"
    t.string "file_path"
    t.integer "file_size_bytes"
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
    t.index ["media_target_id"], name: "index_media_assets_on_media_target_id"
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
    t.index ["slug"], name: "index_media_targets_on_slug", unique: true
  end

  add_foreign_key "media_assets", "media_targets"
end
