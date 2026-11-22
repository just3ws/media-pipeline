# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe PrivateJsonStore do
  let(:dummy_class) do
    Class.new do
      include PrivateJsonStore

      def locked(lock_path, &) = with_private_lock(lock_path, &)
      def write_json(path, payload) = atomic_write_private_json(path, payload)
      def read_json(path) = read_private_json(path)
      def child_path(root, name) = safe_store_child_path(root, name)
    end
  end

  subject(:store) { dummy_class.new }

  it "writes mode-0600 JSON inside a mode-0700 directory and reads it back" do
    Dir.mktmpdir do |dir|
      nested = File.join(dir, "private", "record.json")
      store.write_json(nested, { "id" => "abc", "state" => "pending" })

      expect(File.stat(File.dirname(nested)).mode & 0o777).to eq(0o700)
      expect(File.stat(nested).mode & 0o777).to eq(0o600)
      expect(store.read_json(nested)).to eq("id" => "abc", "state" => "pending")
    end
  end

  it "rejects symlinks on read and path traversal on child resolution" do
    Dir.mktmpdir do |dir|
      target = File.join(dir, "real.json")
      link = File.join(dir, "link.json")
      File.write(target, "{}")
      File.symlink(target, link)

      expect { store.read_json(link) }.to raise_error(ArgumentError, "symlink_not_allowed")
      expect { store.child_path(dir, "../escape.json") }.to raise_error(ArgumentError, "path_outside_store")
    end
  end

  it "acquires an exclusive lock on a mode-0600 lockfile" do
    Dir.mktmpdir do |dir|
      lock_path = File.join(dir, ".store.lock")
      yielded = store.locked(lock_path) { :ok }

      expect(yielded).to eq(:ok)
      expect(File.stat(lock_path).mode & 0o777).to eq(0o600)
    end
  end
end
