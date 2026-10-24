# frozen_string_literal: true

require "fileutils"
require "date"

class DatabaseBackupService
  BACKUP_DIR = Rails.root.join("storage/backups")
  RETENTION_LIMIT = 10

  def self.perform(db_name = "development")
    FileUtils.mkdir_p(BACKUP_DIR)

    source_db = Rails.root.join("storage/#{db_name}.sqlite3")
    raise "Source database does not exist: #{source_db}" unless File.exist?(source_db)

    timestamp = Time.now.strftime("%Y%m%d_%H%M%S")
    raw_backup = BACKUP_DIR.join("#{db_name}_#{timestamp}.sqlite3")
    gz_backup = BACKUP_DIR.join("#{db_name}_#{timestamp}.sqlite3.gz")

    # Use SQLite online backup API to ensure snapshot consistency during concurrent writes
    cmd = ["sqlite3", source_db.to_s, ".backup '#{raw_backup}'"]
    success = system(*cmd)
    raise "SQLite backup command failed" unless success && File.exist?(raw_backup)

    # Gzip compress the snapshot
    gzip_cmd = ["gzip", "-f", raw_backup.to_s]
    gzip_success = system(*gzip_cmd)
    raise "Gzip compression failed" unless gzip_success && File.exist?(gz_backup)

    # Prune old snapshots, retaining the last 10
    prune_old_backups(db_name)

    gz_backup
  end

  def self.prune_old_backups(db_name)
    pattern = BACKUP_DIR.join("#{db_name}_*.sqlite3.gz")
    backups = Dir.glob(pattern).sort_by { |f| File.mtime(f) }.reverse

    if backups.size > RETENTION_LIMIT
      stale = backups.drop(RETENTION_LIMIT)
      stale.each { |f| FileUtils.rm_f(f) }
    end
  end
end
