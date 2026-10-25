class AddContextToMediaTargets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_targets, :channel_handle, :string
    add_column :media_targets, :publication_context, :text
  end
end
