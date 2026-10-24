class CreateMediaTargets < ActiveRecord::Migration[8.1]
  def change
    create_table :media_targets do |t|
      t.string :slug
      t.string :playlist_id
      t.string :series_name
      t.string :archetype
      t.string :category_id
      t.string :default_privacy
      t.boolean :ephemerality_enabled
      t.string :vault_playlist_id
      t.json :tags
      t.text :description_template
      t.text :intro_structure
      t.text :outro_structure

      t.timestamps
    end
    add_index :media_targets, :slug, unique: true
  end
end
