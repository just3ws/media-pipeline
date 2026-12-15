# frozen_string_literal: true

class MediaPipelineSchema < GraphQL::Schema
  mutation(Types::MutationType)
  query(Types::QueryType)

  # For batch-loading (see https://graphql-ruby.org/dataloader/overview.html)
  use GraphQL::Dataloader

  # GraphQL-Ruby calls this when something goes wrong while running a query:
  def self.type_error(err, context)
    # if err.is_a?(GraphQL::InvalidNullError)
    #   # report to your bug tracker here
    #   return nil
    # end
    super
  end

  # Union and Interface Resolution
  def self.resolve_type(_abstract_type, obj, _ctx)
    case obj
    when MediaAsset then Types::MediaAssetType
    when MediaTarget then Types::MediaTargetType
    when EditorialReview then Types::EditorialReviewType
    when YoutubeVideo then Types::YoutubeVideoType
    when PanoramicRun then Types::PanoramicRunType
    else
      raise(GraphQL::RequiredImplementationMissingError, "Unexpected object: #{obj.class}")
    end
  end

  # Limit the depth, complexity, and size of incoming queries:
  max_depth(15)
  max_complexity(250)
  max_query_string_tokens(5000)

  # Stop validating when it encounters this many errors:
  validate_max_errors(100)

  # Relay-style Object Identification:

  # Return a string UUID for `object`
  def self.id_from_object(object, type_definition, query_ctx)
    # For example, use Rails' GlobalID library (https://github.com/rails/globalid):
    object.to_gid_param
  end

  # Given a string UUID, find the object
  def self.object_from_id(global_id, query_ctx)
    # For example, use Rails' GlobalID library (https://github.com/rails/globalid):
    GlobalID.find(global_id)
  end
end
