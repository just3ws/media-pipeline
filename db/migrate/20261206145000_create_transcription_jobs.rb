# frozen_string_literal: true

class CreateTranscriptionJobs < ActiveRecord::Migration[8.1]
  def change
    create_table :transcription_jobs do |t|
      t.string :source_kind, null: false, default: "url"
      t.string :source_url
      t.string :source_filename
      t.string :local_scratch_path
      t.string :title
      t.text :fetched_description
      t.text :training_guidance
      t.jsonb :tags, null: false, default: []
      t.string :whisper_profile, null: false, default: "max-accuracy"
      t.boolean :diarize, null: false, default: false
      t.boolean :summarize, null: false, default: false
      t.string :archive_mode, null: false, default: "none"
      t.string :status, null: false, default: "queued"
      t.text :transcript_text
      t.text :transcript_vtt
      t.text :summary_md
      t.string :drive_audio_file_id
      t.string :drive_audio_url
      t.string :drive_video_file_id
      t.string :drive_video_url
      t.uuid :panoramic_run_id
      t.text :error_message
      t.datetime :started_at
      t.datetime :completed_at

      t.timestamps
    end

    add_index :transcription_jobs, :status
    add_index :transcription_jobs, :created_at
    add_index :transcription_jobs, :panoramic_run_id

    change_column_null :panoramic_runs, :media_asset_id, true
    add_reference :panoramic_runs, :transcription_job, foreign_key: true, index: true
  end
end
