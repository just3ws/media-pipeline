# frozen_string_literal: true

class PatreonActivityDigestJob < ApplicationJob
  queue_as :default

  def perform
    PatreonActivityDigestService.stage_monthly!
  end
end
