# frozen_string_literal: true

class ApiController < ApplicationController
  def status
    render json: PipelineStatusService.payload
  end
end
