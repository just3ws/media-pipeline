# frozen_string_literal: true

require "rails_helper"

RSpec.describe IntakeQuarantineService do
  let(:root) { Dir.mktmpdir }
  let(:pending) { File.join(root, "series", "pending").tap { |d| FileUtils.mkdir_p(d) } }
  let(:ledger) { File.join(root, "ledger.ltsv") }

  before do
    stub_const("IntakeQuarantineService::LEDGER_PATH", ledger)
    allow(described_class).to receive(:system).and_return(true)
  end

  after { FileUtils.rm_rf(root) }

  def old_file(name, content)
    path = File.join(pending, name)
    File.write(path, content)
    File.utime(Time.now - 3600, Time.now - 3600, path)
    path
  end

  it "ignores files still settling" do
    path = File.join(pending, "new.mp4")
    File.write(path, "")
    expect(described_class.corrupt_reason(path)).to be_nil
  end

  it "flags settled zero-byte files" do
    expect(described_class.corrupt_reason(old_file("z.mp4", ""))).to eq("zero_bytes")
  end

  it "moves the file and sidecar to corrupt/ and records a ledger entry" do
    path = old_file("z.mp4", "")
    File.write("#{path}.state.json", "{}")
    dest = described_class.quarantine!(path, "zero_bytes")

    expect(dest).to eq(File.join(root, "series", "corrupt", "z.mp4"))
    expect(File).to exist(dest)
    expect(File).to exist("#{dest}.state.json")
    expect(File).not_to exist(path)
    entry = described_class.entries.last
    expect(entry).to include("file" => "z.mp4", "reason" => "zero_bytes", "bytes" => "0")
  end
end
