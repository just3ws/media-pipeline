# frozen_string_literal: true

class AddTranscriptionPromptToMediaTargets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_targets, :transcription_prompt, :text
  end
end
