# frozen_string_literal: true

class AddEditorialReviewAndEvergreenIntent < ActiveRecord::Migration[8.1]
  def up
    add_column :media_assets, :editorial_review_required, :boolean, default: true, null: false
    add_column :media_assets, :evergreen_candidate, :boolean, default: false, null: false
    add_index :media_assets, :editorial_review_required
    add_index :media_assets, :evergreen_candidate

    # Preserve completed history and interrupted remote finalization. Require
    # review for unpublished work already in the active pipeline as well as new records.
    execute <<~SQL
      UPDATE media_assets
      SET editorial_review_required = NOT (
        status IN ('processed', 'canceled', 'duplicate') OR (video_id IS NOT NULL AND video_id <> '')
      )
    SQL
    execute <<~SQL
      UPDATE media_assets
      SET status = 'blocked', error_message = 'Editorial review required before publication.'
      WHERE status = 'enriched' AND editorial_review_required = TRUE
    SQL
    execute <<~SQL
      UPDATE media_assets
      SET evergreen_candidate = TRUE, evergreen = FALSE
      WHERE evergreen = TRUE AND (video_id IS NULL OR video_id = '')
    SQL

    create_table :editorial_reviews do |t|
      t.references :media_asset, null: false, foreign_key: true, index: { unique: true }
      t.string :decision, null: false
      t.string :recording_quality, null: false
      t.string :consent_status, null: false
      t.string :rights_status, null: false
      t.string :sensitive_content_status, null: false
      t.boolean :metadata_approved, null: false, default: false
      t.string :reviewer, null: false
      t.text :rationale, null: false
      t.datetime :reviewed_at, null: false
      t.timestamps
    end

    add_check_constraint :editorial_reviews,
      "decision IN ('publish', 'publish_short', 'hold_for_edit', 'private_candidate', 'discard_candidate')",
      name: "editorial_reviews_decision_valid"
    add_check_constraint :editorial_reviews,
      "recording_quality IN ('complete', 'short_form', 'incomplete')",
      name: "editorial_reviews_recording_quality_valid"
    add_check_constraint :editorial_reviews,
      "consent_status IN ('confirmed', 'not_applicable', 'needs_review')",
      name: "editorial_reviews_consent_status_valid"
    add_check_constraint :editorial_reviews,
      "rights_status IN ('cleared', 'not_applicable', 'needs_review')",
      name: "editorial_reviews_rights_status_valid"
    add_check_constraint :editorial_reviews,
      "sensitive_content_status IN ('cleared', 'needs_edit', 'hold')",
      name: "editorial_reviews_sensitive_status_valid"
  end

  def down
    drop_table :editorial_reviews
    remove_index :media_assets, :evergreen_candidate
    remove_index :media_assets, :editorial_review_required
    remove_column :media_assets, :evergreen_candidate
    remove_column :media_assets, :editorial_review_required
  end
end
