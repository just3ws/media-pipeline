# frozen_string_literal: true

require "rails_helper"

RSpec.describe VideoTitleCurationService do
  describe "#curate" do
    it "does not call the model for a transcript below the evidence threshold" do
      expect(RubyLLM).not_to receive(:context)

      result = described_class.new.curate(
        transcript: "Only a few words.",
        series_name: "Ramblin' & Amblin'",
        recorded_at: Time.zone.parse("2026-10-24")
      )

      expect(result).to be_review_required
      expect(result.reason).to include("at least 40")
    end

    it "bounds local inference and disables long automatic retries" do
      configuration = RubyLLM.config.dup
      chat = double("chat", with_instructions: nil)
      response = double("response", content: "Thinking through resilient software systems")
      context = double("context", chat: chat)
      relation = double("asset relation", exists?: false)
      where_chain = double("where chain", not: relation)
      allow(chat).to receive(:with_instructions).and_return(chat)
      allow(chat).to receive(:ask).and_return(response)
      allow_any_instance_of(described_class).to receive(:apfel_topic).and_return(nil)
      allow(RubyLLM).to receive(:context).and_yield(configuration).and_return(context)
      allow(PipelineConfigService).to receive(:llm_model).and_return("local-test-model")
      allow(MediaAsset).to receive(:where).and_return(relation)
      allow(relation).to receive(:where).and_return(where_chain)

      result = described_class.new.curate(
        transcript: Array.new(45, "word").join(" "),
        series_name: "Ramblin' & Amblin'",
        recorded_at: Time.zone.parse("2026-10-24"),
        asset_id: 42
      )

      expect(configuration.request_timeout).to eq(described_class::MODEL_REQUEST_TIMEOUT_SECONDS)
      expect(configuration.max_retries).to eq(0)
      expect(result.status).to eq("generated")
    end

    it "prefers the on-device Apfel candidate when it is available" do
      curator = described_class.new
      allow(curator).to receive(:apfel_topic).and_return("Recoverable Failures in Software")
      expect(RubyLLM).not_to receive(:context)

      result = curator.curate(
        transcript: Array.new(45, "word").join(" "),
        series_name: "Ramblin' & Amblin'",
        recorded_at: Time.zone.parse("2026-10-24")
      )

      expect(result.status).to eq("generated")
      expect(result.title).to start_with("Recoverable Failures in Software |")
    end

    it "normalizes lowercase Apfel output to sentence case and preserves AI capitalization" do
      curator = described_class.new
      allow(curator).to receive(:apfel_topic).and_return("ai-assisted learning from practice")

      result = curator.curate(
        transcript: Array.new(45, "word").join(" "),
        series_name: "Ramblin' & Amblin'",
        recorded_at: Time.zone.parse("2026-10-24")
      )

      expect(result.title).to start_with("AI-assisted learning from practice |")
    end
  end
end
