# frozen_string_literal: true

require "fileutils"
require "json"
require "tempfile"

# Cross-cutting persistence aspect for private, mode-0700/0600, flock-protected,
# atomic JSON stores. Encapsulates path containment, symlink rejection,
# exclusive/shared locking, and fsynced temp-file rename so domain stores focus
# exclusively on schema and state transitions.
module PrivateJsonStore
  private

  def with_private_lock(lock_path, mode = File::LOCK_EX, root_symlink_error: nil, lock_symlink_error: nil)
    dir = File.dirname(lock_path)
    raise root_symlink_error if root_symlink_error && File.symlink?(dir)

    FileUtils.mkdir_p(dir, mode: 0o700)
    File.chmod(0o700, dir)
    raise lock_symlink_error if lock_symlink_error && File.symlink?(lock_path)

    File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
      lock.chmod(0o600)
      lock.flock(mode)
      yield
    ensure
      lock.flock(File::LOCK_UN)
    end
  end

  def read_private_json(path, symlink_error: "symlink_not_allowed")
    return nil unless File.exist?(path)
    raise ArgumentError, symlink_error if File.symlink?(path)
    return nil unless File.file?(path)

    JSON.parse(File.read(path))
  end

  def atomic_write_private_json(path, payload, prefix: "private-store", compact: false)
    dir = File.dirname(path)
    FileUtils.mkdir_p(dir, mode: 0o700)
    File.chmod(0o700, dir)

    serialized = compact ? JSON.generate(payload) : "#{JSON.pretty_generate(payload)}\n"
    Tempfile.create([prefix, ".json"], dir) do |temporary|
      temporary.chmod(0o600)
      temporary.write(serialized)
      temporary.flush
      temporary.fsync
      File.rename(temporary.path, path)
    end
    File.chmod(0o600, path)
    payload
  end

  def safe_store_child_path(root, filename, error_message: "path_outside_store")
    expanded_root = File.expand_path(root)
    candidate = File.expand_path(File.join(expanded_root, filename))
    raise ArgumentError, error_message unless candidate.start_with?("#{expanded_root}/")

    candidate
  end
end
