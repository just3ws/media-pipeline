# frozen_string_literal: true

require_relative "../../app/services/post_publish_result"

RSpec.describe PostPublishResult do
  let(:post) do
    { "title" => "Studio note", "slug" => "studio-note", "series" => "Studio Workbench",
      "status" => "staged", "publication_status" => "awaiting_manual_publish",
      "publication_method" => "manual", "creator_url" => "https://www.patreon.com/just3ws",
      "audience" => "creator_selects", "audience_recommendation" => "paid_members",
      "created_at" => "2026-11-14T00:00:00Z",
      "body" => +"The companion note", "video_id" => "video123", "video_url" => "https://youtu.be/video123",
      "tags" => [+"studio-notes"] }
  end

  it "distinguishes a staged draft from a published remote post" do
    result = described_class::Staged.new(path: "/tmp/draft.md", post: post)

    expect(result.status).to eq(:staged)
    expect(result.publication_status).to eq(:awaiting_manual_publish)
    expect(result.path).to eq("/tmp/draft.md")
    expect(result.post["title"]).to eq("Studio note")
  end

  it "rejects an unsupported claim of remote publication" do
    expect { described_class::Staged.new(path: "/tmp/draft.md", post: post.merge("publication_status" => "published")) }
      .to raise_error(ArgumentError, /await manual publication/)
  end

  it "rejects an invalid post shape" do
    expect { described_class::Staged.new(path: "/tmp/draft.md", post: post.merge("tags" => "not an array")) }
      .to raise_error(ArgumentError)
  end

  it "keeps staged content independent of later draft mutations" do
    result = described_class::Staged.new(path: "/tmp/draft.md", post: post)
    post["tags"].first.clear
    post["body"].clear

    expect(result.post["tags"]).to eq(["studio-notes"])
    expect(result.post["body"]).to eq("The companion note")
    expect(result.post).to be_frozen
  end

  it "identifies a failed hook without implying that video publication failed" do
    result = described_class::Failed.new(error: "Draft storage unavailable")

    expect(result.status).to eq(:failed)
    expect(result.error).to eq("Draft storage unavailable")
  end

  it "explains why a hook was skipped" do
    result = described_class::Skipped.new(reason: "No video ID present")

    expect(result.status).to eq(:skipped)
    expect(result.reason).to eq("No video ID present")
  end
end
