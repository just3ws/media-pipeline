# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Ztranscribe::Engine", type: :request do
  describe "GET /ztranscribe" do
    it "renders the ztranscribe pipeline index with Craftsmanship layout and BPMN map link" do
      relation = instance_double(ActiveRecord::Relation)
      allow(Ztranscribe::MediaSource).to receive(:includes).with(:pipeline_runs).and_return(relation)
      allow(relation).to receive(:order).with(created_at: :desc).and_return(relation)
      allow(relation).to receive(:limit).with(100).and_return(relation)
      allow(relation).to receive(:to_a).and_return([])

      job_relation = instance_double(ActiveRecord::Relation)
      where_chain = instance_double(ActiveRecord::QueryMethods::WhereChain)
      allow(Ztranscribe::Job).to receive(:where).with(type: %w[ingest_media transcribe_chunk embed]).and_return(job_relation)
      allow(Ztranscribe::Job).to receive(:where).with(type: %w[ingest_media transcribe_chunk embed], status: "pending").and_return(job_relation)
      allow(Ztranscribe::Job).to receive(:where).with(type: %w[ingest_media transcribe_chunk embed], status: "running").and_return(job_relation)
      allow(job_relation).to receive(:where).with(no_args).and_return(where_chain)
      allow(where_chain).to receive(:not).with(status: %w[completed failed dead]).and_return(job_relation)
      allow(job_relation).to receive(:count).and_return(0)

      get ztranscribe.root_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("ztranscribe Pipeline")
      expect(response.body).to include("Transcription &amp; knowledge ledger")
      expect(response.body).to include('href="/panoramic/ztranscribe"')
      expect(response.body).to include('href="/media_assets"')
    end
  end

  describe "GET /ztranscribe/transcriptions/source/:source_id" do
    it "redirects to prefilled add form when source is not yet indexed" do
      relation = instance_double(ActiveRecord::Relation)
      allow(Ztranscribe::MediaSource).to receive(:where).with(source_id: "dQw4w9WgXcQ").and_return(relation)
      allow(relation).to receive(:order).with(created_at: :desc).and_return(relation)
      allow(relation).to receive(:first).and_return(nil)

      get ztranscribe.transcription_by_source_path(source_id: "dQw4w9WgXcQ")

      expect(response).to have_http_status(:redirect)
      expect(response.location).to include("/ztranscribe/transcriptions")
      expect(response.location).to include("source_id=dQw4w9WgXcQ")
      expect(response.location).to include("https%3A%2F%2Fyoutu.be%2FdQw4w9WgXcQ")
    end
  end

  describe "GET /ztranscribe/api/v1/transcriptions/source/:source_id" do
    it "rejects invalid source_id format with bad_request" do
      get ztranscribe.api_v1_transcription_source_path(source_id: "bad")

      expect(response).to have_http_status(:bad_request)
      expect(JSON.parse(response.body)).to eq("status" => "error", "error" => "invalid_source_id")
    end
  end

  describe "my_test PostgreSQL enum contract" do
    it "executes active job count against the real job_status enum without enum mismatch" do
      skip "my_test database unavailable" unless Ztranscribe::Record.connection.data_source_exists?("jobs")

      expect {
        Ztranscribe::Job.where(type: %w[ingest_media transcribe_chunk embed])
                        .where.not(status: %w[completed failed dead])
                        .count
      }.not_to raise_error
    end
  end
end
