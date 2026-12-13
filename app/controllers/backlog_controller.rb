# frozen_string_literal: true

class BacklogController < ApplicationController
  def index
    @label_filter = params[:label].presence
    @board = BacklogBoardService.new.call(label_filter: @label_filter)

    respond_to do |format|
      format.html
      format.json { render json: @board }
    end
  end
end
