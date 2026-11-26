#!/usr/bin/env ruby
# frozen_string_literal: true

# bin/mcp_server.rb
# Model Context Protocol (MCP) stdio server for Media Publication Pipeline

if ARGV.include?("-h") || ARGV.include?("--help")
  puts "Usage: mp mcp or mp-mcp"
  puts ""
  puts "Runs the Model Context Protocol (MCP) stdio server for Media Publication Pipeline."
  puts "Accepts JSON-RPC 2.0 requests over stdin and emits responses to stdout."
  puts "Exposes inquiry tools, resources, and prompts backed by PipelineInquiryService."
  exit 0
end

# Ensure all Rails/OTel boot output goes to stderr so stdout remains pure JSON-RPC
original_stdout = $stdout.dup
$stdout.reopen($stderr)

require_relative "../config/environment"

# Restore stdout for pure JSON-RPC responses
$stdout.reopen(original_stdout)
$stdout.sync = true
$stdin.sync = true

MediaPipelineMcpServer.new.run if __FILE__ == $PROGRAM_NAME
