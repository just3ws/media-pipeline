# frozen_string_literal: true

require "rails_helper"

RSpec.describe ApplicationJob do
  it "propagates POSIX interruption without failing or canceling an asset" do
    target = MediaTarget.create!(slug: "signal-fixture", series_name: "Signal fixture", playlist_id: "PLSignal")
    asset = MediaAsset.create!(media_target: target, filename: "signal.mp4", status: :processing,
      youtube_upload_session_url: "https://example.invalid/session")
    job_type = Class.new(ApplicationJob) do
      queue_as :media_processing
      define_method(:perform) { |_id| raise SignalException.new("TERM") }
    end
    stub_const("SignalFixtureJob", job_type)
    expect { SignalFixtureJob.perform_now(asset.id) }.to raise_error(SignalException)
    expect(asset.reload.status).to eq("processing")
    expect(asset.youtube_upload_session_url).to eq("https://example.invalid/session")
    expect(asset.media_asset_events.where(event_type: "worker_interrupted")).to exist
  end
  %w[TERM INT].each do |signal|
    it "propagates a delivered #{signal} and executes cleanup in a child process" do
      reader, writer = IO.pipe
      child = fork do
        reader.close
        %w[TERM INT].each { |name| Signal.trap(name) { raise SignalException.new(name) } }
        fixture = Class.new(ApplicationJob) do
          define_method(:perform) do
            writer.puts("ready")
            writer.flush
            sleep 30
          ensure
            writer.puts("cleanup")
            writer.flush
          end
        end
        Object.const_set(:PosixSignalProbeJob, fixture)
        begin
          fixture.new.perform_now
        rescue SignalException => error
          exit!(128 + error.signo)
        end
        exit!(0)
      end
      writer.close
      expect(IO.select([reader], nil, nil, 10)).not_to be_nil
      expect(reader.gets&.strip).to eq("ready")
      Process.kill(signal, child)
      expect(IO.select([reader], nil, nil, 10)).not_to be_nil
      expect(reader.gets&.strip).to eq("cleanup")
      _, result = Process.wait2(child)
      child = nil
      expect(result.exitstatus).to eq(128 + Signal.list.fetch(signal))
    ensure
      Process.kill("KILL", child) if child
      Process.wait(child) if child
      reader&.close
      writer&.close unless writer&.closed?
    end
  end
end
