class AddPublicationAndLessonsToMediaAssets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :social_copy, :text
    add_column :media_assets, :publication_notes, :text
    add_column :media_assets, :lessons_learned, :text
    add_column :media_assets, :published_at, :datetime
  end
end
