# frozen_string_literal: true

require "rails_helper"

RSpec.describe HydrateMediaAssetJob, type: :job do
  let(:target) do
    MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLTest123")
  end
  let(:tmp_dir) { Dir.mktmpdir("hydrate_job_test") }
  let(:hydrating_dir) { File.join(tmp_dir, target.slug, "hydrating") }
  let(:temp_video) do
    FileUtils.mkdir_p(hydrating_dir)
    path = File.join(hydrating_dir, "hydrate.mp4")
    File.write(path, "verified local media bytes")
    Struct.new(:path).new(path)
  end
  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: File.basename(temp_video.path),
      file_path: temp_video.path,
      file_size_bytes: File.size(temp_video.path),
      status: :hydrating
    )
  end

  after do
    FileUtils.rm_rf(tmp_dir)
  end

  it "verifies the source, moves it into pending, and enqueues enrichment" do
    job = described_class.new
    allow(job).to receive(:verify_hydrated_file!).and_return({ "format_name" => "mp4" })
    allow(job).to receive(:stage_working_file) do |*_args, **options|
      options.fetch(:on_wait).call(60)
      temp_video.path
    end

    expect { job.perform(asset.id) }.to have_enqueued_job(EnrichMediaAssetJob).with(asset.id)

    asset.reload
    expect(asset.status).to eq("pending")
    expect(File.dirname(asset.file_path)).to end_with("/pending")
    expect(asset.media_asset_events.where(event_type: "hydration_completed", to_status: "pending")).to exist
    hydration_points = asset.media_asset_events.where(event_type: "panoramic_checkpoint").map { |event| event.details.dig("pv") }
    expect(hydration_points.select { |point| point["point_id"] == "hydration.materialize_and_validate" }.map { |point| point["outcome"] })
      .to eq(%w[entry exit])
    expect(asset.media_asset_events.where(event_type: "hydration_waiting").last.details).to include(
      "phase" => "file_provider_materialization",
      "elapsed_seconds" => 60
    )
  end

  it "defers transient File Provider backpressure without failing or moving the asset" do
    job = described_class.new
    allow(job).to receive(:stage_working_file).and_raise(MediaStaging::StagingDeferred, "File Provider is still materializing")

    expect { job.perform(asset.id) }.to have_enqueued_job(described_class).with(asset.id)

    expect(asset.reload.status).to eq("hydrating")
    expect(asset.media_asset_events.where(event_type: "hydration_deferred")).to exist
    expect(asset.error_message).to be_nil
  end

  it "rejects size mismatches before invoking ffprobe" do
    job = described_class.new
    asset.update!(file_size_bytes: File.size(temp_video.path) + 1)
    allow(Open3).to receive(:capture3)

    expect { job.send(:verify_hydrated_file!, asset, temp_video.path) }
      .to raise_error(/size mismatch/)
    expect(Open3).not_to have_received(:capture3)
  end

  it "validates the small synthetic smoke video with ffprobe" do
    fixture_path = Rails.root.join("spec/fixtures/media/pipeline-smoke-test.mp4").to_s
    fixture_asset = double(file_size_bytes: File.size(fixture_path))
    job = described_class.new

    job.send(:verify_hydrated_file!, fixture_asset, fixture_path)

    verified = job.instance_variable_get(:@verified_container)
    expect(verified.fetch("duration").to_f).to be > 0
    expect(verified.fetch("size").to_i).to eq(File.size(fixture_path))
    expect(verified.fetch("format_name")).to include("mp4")
  end
end
