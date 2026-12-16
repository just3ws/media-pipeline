# frozen_string_literal: true

module Mutations
  class BaseMutation < GraphQL::Schema::RelayClassicMutation
    argument_class Types::BaseArgument
    field_class Types::BaseField
    input_object_class Types::BaseInputObject
    object_class Types::BaseObject

    def resolve_with_support(**args)
      field_key = field&.graphql_name || self.class.graphql_name
      flow_meta = PanoramicFlowPillar.flow_for_graphql_mutation(field_key)
      PanoramicFlowPillar.with_pillar(
        surface: "graphql",
        boundary_uri: "graphql://mutation/#{field_key}",
        flow_id: flow_meta&.dig(:flow_id),
        actor_kind: "operator",
        trigger: "graphql:#{field_key}"
      ) do
        super
      end
    end
  end
end
