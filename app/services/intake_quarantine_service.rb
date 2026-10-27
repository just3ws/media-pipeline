# frozen_string_literal: true

require "fileutils"
require "open3"

# Detects zero-byte or unreadable intake videos (typically incomplete Google Drive syncs),
# moves them out of pending/ into a sibling corrupt/ folder, records them in an LTSV ledger,
# and notifies the operator so the upload can be redone by hand.
class IntakeQuarantineService
  LEDGER_PATH = PipelineConfigService.corrupt_ledger
  SETTLE_SECONDS = PipelineConfigService.quarantine_settle_seconds

  class << self
    # Returns a reason string if the file is settled and corrupt, otherwise nil.
    def corrupt_reason(path, now: Time.now)
      return nil if now - File.mtime(path) < SETTLE_SECONDS

      return "zero_bytes" if File.size(path).zero?

      # ponytail: CloudStorage virtual placeholders incur network/disk stalls on ffprobe;
      # zero-byte detection catches sync failures; upgrade trigger: corrupt moov atom in cloud storage.
      return nil if path.to_s.include?("CloudStorage") || (File.realpath(path).include?("CloudStorage") rescue false)

      return "ffprobe_unreadable" unless probe_ok?(path)

      nil
    rescue Errno::ENOENT
      nil
    end

    def quarantine!(path, reason)
      size = File.size(path)
      corrupt_dir = File.join(File.dirname(File.dirname(path)), "corrupt")
      FileUtils.mkdir_p(corrupt_dir)
      dest = File.join(corrupt_dir, File.basename(path))
      FileUtils.mv(path, dest)
      sidecar = "#{path}.state.json"
      FileUtils.mv(sidecar, "#{dest}.state.json") if File.exist?(sidecar)

      record!(file: File.basename(path), reason: reason, bytes: size, from: path, to: dest)
      notify!("#{File.basename(path)} (#{reason}) moved to corrupt/. Re-upload from source.")
      Rails.logger.warn("type:quarantine\tfile:#{File.basename(path)}\treason:#{reason}\tbytes:#{size}\tto:#{dest}")
      dest
    end

    def entries
      return [] unless File.exist?(LEDGER_PATH)

      File.readlines(LEDGER_PATH, chomp: true).reject(&:empty?).map do |line|
        line.split("\t").to_h { |kv| kv.split(":", 2) }
      end
    end

    private

    def probe_ok?(path)
      _out, _err, status = Open3.capture3("ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path)
      status.success?
    rescue Errno::ENOENT
      true # ponytail: ffprobe missing means we cannot judge; only zero-byte check applies; upgrade trigger: ffprobe absent in prod.
    end

    def record!(**fields)
      FileUtils.mkdir_p(File.dirname(LEDGER_PATH))
      line = { time: Time.now.utc.iso8601 }.merge(fields).map { |k, v| "#{k}:#{v.to_s.tr("\t\n", '  ')}" }.join("\t")
      File.open(LEDGER_PATH, "a") { |f| f.puts(line) }
    end

    def notify!(message)
      system("osascript", "-e", "display notification #{message.inspect} with title \"Media Pipeline: corrupt intake file\"",
             out: File::NULL, err: File::NULL)
    end
  end
end
