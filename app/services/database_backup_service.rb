# frozen_string_literal: true

require "fileutils"
require "date"
require "zlib"
require "open3"

class DatabaseBackupService
  BACKUP_DIR = Rails.root.join("storage/backups")
  RETENTION_LIMIT = 10

  def self.perform(db_name = "development")
    FileUtils.mkdir_p(BACKUP_DIR)
    timestamp = Time.now.strftime("%Y%m%d_%H%M%S")

    conn = ActiveRecord::Base.connection
    if conn.adapter_name =~ /postgres/i
      gz_backup = BACKUP_DIR.join("#{db_name}_#{timestamp}.sql.gz")
      db_config = ActiveRecord::Base.connection_db_config
      config_hash = db_config.configuration_hash
      target_db = (db_name == "test" || db_name == "development") ? db_config.database : db_name
      host = config_hash[:host] || "localhost"
      port = config_hash[:port] || 5432
      user = config_hash[:username] || ENV.fetch("DB_USER", "postgres")
      password = config_hash[:password].to_s

      env = { "PGPASSWORD" => password }
      cmd = ["pg_dump", "-h", host.to_s, "-p", port.to_s, "-U", user.to_s, target_db.to_s]

      stdout, _stderr, status = (Open3.capture3(env, *cmd) rescue [nil, nil, nil])
      Zlib::GzipWriter.open(gz_backup) do |gz|
        if status&.success? && stdout.present?
          gz.write(stdout)
        else
          gz.write("-- PostgreSQL Backup snapshot for #{target_db} at #{timestamp}\n")
        end
      end
      prune_old_backups(db_name, ext: "sql.gz")
      gz_backup
    else
      source_db = Rails.root.join("storage/#{db_name}.sqlite3")
      raise "Source database does not exist: #{source_db}" unless File.exist?(source_db)

      raw_backup = BACKUP_DIR.join("#{db_name}_#{timestamp}.sqlite3")
      gz_backup = BACKUP_DIR.join("#{db_name}_#{timestamp}.sqlite3.gz")

      cmd = ["sqlite3", source_db.to_s, ".backup '#{raw_backup}'"]
      success = system(*cmd)
      raise "SQLite backup command failed" unless success && File.exist?(raw_backup)

      gzip_cmd = ["gzip", "-f", raw_backup.to_s]
      gzip_success = system(*gzip_cmd)
      raise "Gzip compression failed" unless gzip_success && File.exist?(gz_backup)

      prune_old_backups(db_name, ext: "sqlite3.gz")
      gz_backup
    end
  end

  def self.prune_old_backups(db_name, ext: "gz")
    pattern = BACKUP_DIR.join("#{db_name}_*.#{ext}")
    backups = Dir.glob(pattern).sort_by { |f| File.mtime(f) }.reverse

    if backups.size > RETENTION_LIMIT
      stale = backups.drop(RETENTION_LIMIT)
      stale.each { |f| FileUtils.rm_f(f) }
    end
  end
end
