# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeAgyProvider do
  let(:schema) { { type: "object", properties: { ok: { type: "boolean" } }, required: ["ok"] } }

  it "invokes agy in sandboxed JSON-schema print mode and strips markdown fences" do
    captured = nil
    status = instance_double(Process::Status, success?: true)
    runner = lambda do |*cmd|
      captured = cmd
      schema_path = cmd.fetch(cmd.index("--json-schema") + 1)
      expect(File.stat(schema_path).mode & 0o077).to eq(0)
      expect(JSON.parse(File.read(schema_path))).to eq("type" => "object", "properties" => { "ok" => { "type" => "boolean" } }, "required" => ["ok"])
      [JSON.generate(status: "SUCCESS", response: "```json\n{\"ok\":true}\n```"), "", status]
    end

    response = described_class.ask(
      instructions: "Return JSON.",
      prompt: "{\"input\":1}",
      schema: schema,
      agy_bin: "agy",
      command_runner: runner
    )

    expect(response.content).to eq('{"ok":true}')
    expect(response.provider).to eq("agy_cli")
    expect(captured).to include("--output-format", "json", "--disable-slash-commands", "--sandbox", "--print-timeout")
  end

  it "extracts JSON cleanly even when agy wraps it with commentary around a code fence" do
    status = instance_double(Process::Status, success?: true)
    runner = ->(*_cmd) { [JSON.generate(status: "SUCCESS", response: "Here is the JSON:\n```json\n{\"ok\":true}\n```\nDone."), "", status] }

    response = described_class.ask(instructions: "Return JSON.", prompt: "{}", schema: schema, agy_bin: "agy", command_runner: runner)

    expect(response.content).to eq('{"ok":true}')
  end

  it "raises when agy returns a non-success status" do
    status = instance_double(Process::Status, success?: false)
    runner = ->(*_cmd) { ["", "error", status] }

    expect do
      described_class.ask(instructions: "Test", prompt: "{}", schema: schema, agy_bin: "agy", command_runner: runner)
    end.to raise_error(RuntimeError, "agy_invocation_failed")
  end
end
