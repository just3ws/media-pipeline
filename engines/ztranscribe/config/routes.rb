# frozen_string_literal: true

Ztranscribe::Engine.routes.draw do
  root to: "transcriptions#index"

  get "/transcriptions", to: "transcriptions#index", as: :transcriptions
  post "/transcriptions", to: "transcriptions#create"
  post "/known_terms", to: "transcriptions#create_known_term", as: :known_terms
  get "/transcriptions/source/:source_id", to: "transcriptions#show_by_source", as: :transcription_by_source
  get "/transcriptions/:id", to: "transcriptions#show", as: :transcription
  post "/transcriptions/:id/known_terms", to: "transcriptions#learn_term", as: :transcription_known_terms
  post "/transcriptions/:id/triage", to: "transcriptions#triage_doubts", as: :transcription_triage
  post "/transcriptions/:id/distilled", to: "transcriptions#save_distilled", as: :transcription_distilled
  post "/transcriptions/:id/promote", to: "transcriptions#promote", as: :transcription_promote
  post "/transcriptions/:id/cancel", to: "transcriptions#cancel", as: :transcription_cancel
  post "/transcriptions/:id/retry", to: "transcriptions#retry", as: :transcription_retry
  post "/transcriptions/:id/primer", to: "transcriptions#update_primer", as: :transcription_primer
  post "/transcriptions/:id/speaker", to: "transcriptions#map_speaker", as: :transcription_speaker
  post "/transcriptions/:id/extract_moment", to: "transcriptions#extract_moment", as: :transcription_extract_moment
  delete "/transcriptions/:id", to: "transcriptions#purge", as: :transcription_purge

  namespace :api do
    namespace :v1 do
      get "transcriptions/source/:source_id", to: "transcriptions#show_by_source", as: :transcription_source
    end
  end
end
