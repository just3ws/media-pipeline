# frozen_string_literal: true

class AddPanoramicWorkflowContext < ActiveRecord::Migration[8.1]
  def up
    add_column :panoramic_observations, :workflow_context, :jsonb, null: false, default: {}
    add_column :panoramic_observations, :gate_id, :string
    add_column :panoramic_observations, :code_location, :jsonb, null: false, default: {}
    execute <<~SQL
      UPDATE panoramic_observations
      SET gate_id = CASE checkpoint_id
        WHEN 'enrichment.title_review_gate' THEN 'title_review'
        WHEN 'publication.quota_gate' THEN 'quota_gate'
        WHEN 'intake.content_identity' THEN 'content_identity'
        ELSE NULL
      END
    SQL

    execute <<~SQL
      WITH ordered AS (
        SELECT
          observation.id,
          jsonb_build_object(
            'origin', jsonb_strip_nulls(jsonb_build_object(
              'checkpoint_id', 'intake.detected', 'stage', 'intake',
              'component', 'media-pipeline', 'actor_kind', run.actor_kind,
              'intent_id', run.intent_id, 'trigger', run.trigger,
              'workflow_id', run.workflow_id, 'flow_id', run.flow_id,
              'contract_version', run.contract_version, 'started_at', run.started_at
            )),
            'previous_checkpoint', lag(jsonb_build_object(
              'checkpoint_id', observation.checkpoint_id, 'stage', observation.stage,
              'component', observation.component, 'outcome', observation.outcome,
              'observed_at', observation.observed_at
            )) OVER trail,
            'gate_history', COALESCE((
              SELECT jsonb_agg(gates.context_item ORDER BY gates.observed_at, gates.id)
              FROM (
                SELECT prior.observed_at, prior.id,
                  jsonb_strip_nulls(jsonb_build_object(
                    'checkpoint_id', prior.checkpoint_id, 'gate_id', prior.gate_id,
                    'stage', prior.stage, 'component', prior.component,
                    'decision', prior.decision, 'reason_code', prior.reason_code,
                    'disposition', prior.disposition, 'outcome', prior.outcome,
                    'observed_at', prior.observed_at
                  )) AS context_item
                FROM panoramic_observations prior
                WHERE prior.panoramic_run_id = observation.panoramic_run_id
                  AND prior.decision IS NOT NULL
                  AND (prior.observed_at, prior.id) <= (observation.observed_at, observation.id)
                ORDER BY prior.observed_at DESC, prior.id DESC
                LIMIT 32
              ) gates
            ), '[]'::jsonb)
          ) AS context
        FROM panoramic_observations observation
        JOIN panoramic_runs run ON run.id = observation.panoramic_run_id
        WINDOW trail AS (
          PARTITION BY observation.panoramic_run_id
          ORDER BY observation.observed_at, observation.id
        )
      )
      UPDATE panoramic_observations observation
      SET workflow_context = ordered.context
      FROM ordered
      WHERE observation.id = ordered.id
    SQL

    change_column_default :media_targets, :panoramic_flow_id,
      from: "media-publication.v2", to: "media-publication.v3"
    execute <<~SQL
      UPDATE media_targets SET panoramic_flow_id = 'media-publication.v3'
      WHERE panoramic_flow_id = 'media-publication.v2'
    SQL
  end

  def down
    change_column_default :media_targets, :panoramic_flow_id,
      from: "media-publication.v3", to: "media-publication.v2"
    execute <<~SQL
      UPDATE media_targets SET panoramic_flow_id = 'media-publication.v2'
      WHERE panoramic_flow_id = 'media-publication.v3'
    SQL
    remove_column :panoramic_observations, :workflow_context
    remove_column :panoramic_observations, :gate_id
    remove_column :panoramic_observations, :code_location
  end
end
