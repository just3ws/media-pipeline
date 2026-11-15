# frozen_string_literal: true

require_relative "../../app/services/media_publication_contract"

RSpec.describe MediaPublicationContract do
  describe described_class::Upload do
    it "accepts a confirmed video identifier from the API response" do
      result = described_class.from_response({ "id" => "Abc123_-xyz" })

      expect(result.video_id).to eq("Abc123_-xyz")
      expect(result.video_id).to be_frozen
    end

    [nil, [], "not an object", {}, { "id" => nil }, { "id" => 123 }, { "id" => " " }, { "id" => "https://youtu.be/video" }].each do |response|
      it "rejects an unverified upload response #{response.inspect}" do
        expect { described_class.from_response(response) }.to raise_error(MediaPublicationContract::Error)
      end
    end
  end

  describe described_class::Transcript do
    it "retains independent, immutable transcript and caption values" do
      text = +"A technical discussion"
      transcript = described_class.new(text: text, vtt: "WEBVTT\n")
      text.clear

      expect(transcript.text).to eq("A technical discussion")
      expect(transcript.vtt).to eq("WEBVTT\n")
      expect(transcript.text).to be_frozen
    end

    [nil, "", " \n", false, 12].each do |invalid|
      it "rejects invalid transcript text #{invalid.inspect}" do
        expect { described_class.new(text: invalid, vtt: "WEBVTT\n") }
          .to raise_error(MediaPublicationContract::Error, /ztranscribe transcription is required/)
      end
    end

    it "requires captions even when transcript text is present" do
      expect { described_class.new(text: "Transcript", vtt: nil) }
        .to raise_error(MediaPublicationContract::Error)
    end
  end

  describe described_class::Metadata do
    let(:attributes) { { title: "A useful title", description: "Description", tags: [+"engineering"] } }

    it "constructs the expected YouTube snippet without adding unspecified language" do
      metadata = described_class.new(**attributes)

      expect(metadata.youtube_snippet(category_id: "28")).to eq(
        title: "A useful title", description: "Description", tags: ["engineering"], categoryId: "28"
      )
      expect(metadata.youtube_snippet(category_id: "28", default_audio_language: "en")[:defaultAudioLanguage]).to eq("en")
    end

    [nil, "", " " * 3, "a" * 101].each do |title|
      it "rejects invalid title #{title.inspect}" do
        expect { described_class.new(**attributes.merge(title: title)) }
          .to raise_error(MediaPublicationContract::Error, /title/)
      end
    end

    [nil, 10, "x" * 5001, "unsafe <markup>"].each do |description|
      it "rejects invalid description with type #{description.class} and length #{description.to_s.length}" do
        expect { described_class.new(**attributes.merge(description: description)) }
          .to raise_error(MediaPublicationContract::Error, /description/)
      end
    end

    [nil, "one tag", [1], ["tag"] * 21].each do |tags|
      it "rejects invalid tags #{tags.inspect}" do
        expect { described_class.new(**attributes.merge(tags: tags)) }
          .to raise_error(MediaPublicationContract::Error, /tags/)
      end
    end

    it "copies tags so later edits cannot change an already validated snippet" do
      metadata = described_class.new(**attributes)
      attributes[:tags].first.clear

      expect(metadata.tags).to eq(["engineering"])
      expect(metadata.tags).to be_frozen
      expect(metadata.tags.first).to be_frozen
    end
  end
end
