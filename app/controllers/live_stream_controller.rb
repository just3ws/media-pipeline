# frozen_string_literal: true

class LiveStreamController < ApplicationController
  include ActionController::Live

  def stream
    response.headers["Content-Type"] = "text/event-stream"
    response.headers["Cache-Control"] = "no-cache"
    response.headers["X-Accel-Buffering"] = "no"

    ActiveSupport::Dependencies.interlock.permit_concurrent_loads do
      60.times do
        payload = ActiveRecord::Base.connection_pool.with_connection do
          PipelineStatusService.payload
        end
        response.stream.write("event: pulse\ndata: #{payload.to_json}\n\n")
        sleep 2
      end
    end
  rescue ActionController::Live::ClientDisconnected, IOError
    # Client disconnected cleanly
  ensure
    response.stream.close rescue nil
  end
end
