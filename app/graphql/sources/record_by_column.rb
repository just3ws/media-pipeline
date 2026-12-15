# frozen_string_literal: true

module Sources
  class RecordByColumn < GraphQL::Dataloader::Source
    def initialize(model_class, column = :id, order: nil)
      super()
      @model_class = model_class
      @column = column.to_sym
      @order = order
    end

    def fetch(keys)
      unique_keys = keys.compact.uniq
      return keys.map { nil } if unique_keys.empty?

      scope = @model_class.where(@column => unique_keys)
      scope = scope.order(@order) if @order
      by_key = {}
      scope.each do |record|
        k = record.public_send(@column)
        by_key[k] ||= record
      end
      keys.map { |k| by_key[k] }
    end
  end
end
