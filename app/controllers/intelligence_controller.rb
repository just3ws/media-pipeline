# frozen_string_literal: true

class IntelligenceController < ApplicationController
  def search
    query = params[:q].presence || params[:query]
    limit = (params[:limit] || 15).to_i
    target_id = params[:target_id].presence

    results = MediaSearchService.search(query, limit: limit, target_id: target_id)
    render json: {
      query: query,
      total_matches: results.size,
      results: results
    }
  end

  def ask
    question = params[:q].presence || params[:question]
    target_id = params[:target_id].presence

    if question.blank?
      render json: { error: "Question parameter is required" }, status: :unprocessable_content
      return
    end

    intelligence = MediaIntelligenceService.ask(question, target_id: target_id)
    render json: {
      question: question,
      answer: intelligence[:answer],
      citations: intelligence[:citations]
    }
  end
end
