# frozen_string_literal: true

class EnforceImmutablePipelineErrorOccurrences < ActiveRecord::Migration[8.1]
  def up
    remove_foreign_key :pipeline_error_occurrences, :pipeline_errors
    remove_foreign_key :pipeline_error_occurrences, :media_assets
    add_foreign_key :pipeline_error_occurrences, :pipeline_errors, on_delete: :restrict
    add_foreign_key :pipeline_error_occurrences, :media_assets, on_delete: :restrict
    add_foreign_key :pipeline_error_occurrences, :panoramic_runs,
      column: :panoramic_run_id, on_delete: :restrict

    execute <<~SQL
      CREATE FUNCTION reject_pipeline_error_occurrence_mutation() RETURNS trigger
      LANGUAGE plpgsql AS $$
      BEGIN
        RAISE EXCEPTION 'pipeline_error_occurrences is append-only evidence'
          USING ERRCODE = '55000';
      END;
      $$;

      CREATE TRIGGER pipeline_error_occurrences_append_only
      BEFORE UPDATE OR DELETE ON pipeline_error_occurrences
      FOR EACH ROW EXECUTE FUNCTION reject_pipeline_error_occurrence_mutation();
    SQL
  end

  def down
    execute <<~SQL
      DROP TRIGGER IF EXISTS pipeline_error_occurrences_append_only ON pipeline_error_occurrences;
      DROP FUNCTION IF EXISTS reject_pipeline_error_occurrence_mutation();
    SQL

    remove_foreign_key :pipeline_error_occurrences, :panoramic_runs
    remove_foreign_key :pipeline_error_occurrences, :media_assets
    remove_foreign_key :pipeline_error_occurrences, :pipeline_errors
    add_foreign_key :pipeline_error_occurrences, :media_assets, on_delete: :nullify
    add_foreign_key :pipeline_error_occurrences, :pipeline_errors, on_delete: :cascade
  end
end
