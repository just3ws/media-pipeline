# frozen_string_literal: true

class PanoramicSloEvaluationJob < ApplicationJob
  queue_as :default

  def perform
    PanoramicSloEvaluator.evaluate
  end
end
