class AddDefaultAudioLanguageToMediaTargets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_targets, :default_audio_language, :string
  end
end
