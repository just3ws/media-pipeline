# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Transcriptions", type: :request do
  it "runs preflight, creates a transcription job, and saves transcript corrections" do
    allow(TranscriptionPreflightService).to receive(:preflight).and_return({
      title: "Seeing Through the Net",
      description: "Alan Watts lecture",
      training_guidance: "Alan Watts, non-duality",
      tags: ["Alan Watts", "Philosophy"],
      suggestion_source: "local_llm"
    })

    post "/transcriptions/preflight", params: { source_url: "https://www.youtube.com/watch?v=test123" }
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["tags"]).to include("Alan Watts")

    expect(TranscribeMediaJob).to receive(:perform_later).with(kind_of(Integer))
    post "/transcriptions", params: {
      source_url: "https://www.youtube.com/watch?v=test123",
      title: "Seeing Through the Net",
      training_guidance: "Alan Watts, non-duality",
      tags: "Alan Watts, Philosophy",
      archive_mode: "audio_only"
    }

    expect(response).to have_http_status(:created), "Got #{response.status}: #{response.body}"
    job_id = JSON.parse(response.body).dig("job", "id")

    patch "/transcriptions/#{job_id}", params: { transcript_text: "Corrected transcript." }
    expect(response).to have_http_status(:ok)
    expect(TranscriptionJob.find(job_id).transcript_text).to eq("Corrected transcript.")
  end
end
