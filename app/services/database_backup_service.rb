# frozen_string_literal: true

require "fileutils"
require "date"
require "zlib"
require "open3"
require "securerandom"

class DatabaseBackupService
  BACKUP_DIR = Rails.root.join("storage/backups")
  RETENTION_LIMIT = 10

  class BackupError < StandardError; end

  def self.perform(db_name = Rails.env)
    db_name = db_name.to_s
    FileUtils.mkdir_p(BACKUP_DIR, mode: 0o700)
    File.chmod(0o700, BACKUP_DIR)
    timestamp = Time.now.strftime("%Y%m%d_%H%M%S")

    conn = ActiveRecord::Base.connection
    if conn.adapter_name =~ /postgres/i
      gz_backup = BACKUP_DIR.join("#{db_name}_#{timestamp}.sql.gz")
      db_config = ActiveRecord::Base.connection_db_config
      config_hash = db_config.configuration_hash
      target_db = if db_name == Rails.env
        db_config.database.presence || config_hash[:database]
      else
        db_name
      end
      raise BackupError, "Active PostgreSQL database name is unavailable" if target_db.blank?

      host = config_hash[:host] || "localhost"
      port = config_hash[:port] || 5432
      user = config_hash[:username] || ENV.fetch("DB_USER", "postgres")
      password = config_hash[:password].to_s

      env = { "PGPASSWORD" => password }
      cmd = ["pg_dump", "--no-password", "-h", host.to_s, "-p", port.to_s, "-U", user.to_s, "--dbname", target_db.to_s]
      write_postgres_backup(gz_backup, env, cmd)
      File.chmod(0o600, gz_backup)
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
      raise BackupError, "SQLite backup archive failed gzip verification" unless valid_backup?(gz_backup)

      File.chmod(0o600, gz_backup)
      prune_old_backups(db_name, ext: "sqlite3.gz")
      gz_backup
    end
  end

  def self.backups(db_name: nil)
    prefix = db_name.present? ? "#{db_name}_" : ""
    patterns = [BACKUP_DIR.join("#{prefix}*.sql.gz"), BACKUP_DIR.join("#{prefix}*.sqlite3.gz")]
    Dir.glob(patterns.map(&:to_s)).sort_by { |path| File.mtime(path) }.reverse.map { |path| Pathname.new(path) }
  end

  def self.latest_backup(db_name = Rails.env)
    backups(db_name: db_name).first
  end

  def self.valid_backup?(path)
    Zlib::GzipReader.open(path) { |gzip| IO.copy_stream(gzip, File::NULL) }
    true
  rescue Errno::ENOENT, Zlib::GzipFile::Error, Zlib::Error
    false
  end

  def self.prune_old_backups(db_name, ext: "gz")
    pattern = BACKUP_DIR.join("#{db_name}_*.#{ext}")
    backups = Dir.glob(pattern).sort_by { |f| File.mtime(f) }.reverse

    if backups.size > RETENTION_LIMIT
      stale = backups.drop(RETENTION_LIMIT)
      stale.each { |f| FileUtils.rm_f(f) }
    end
  end

  def self.write_postgres_backup(destination, env, command)
    temporary = BACKUP_DIR.join(".#{destination.basename}.tmp-#{SecureRandom.hex(8)}")
    bytes_written = 0
    status = nil

    File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
      file.binmode
      gzip = Zlib::GzipWriter.new(file)
      begin
        status = Open3.popen3(env, *command) do |stdin, stdout, stderr, wait_thread|
          stdin.close
          stderr_reader = Thread.new { IO.copy_stream(stderr, File::NULL) }
          begin
            while (chunk = stdout.read(64 * 1024)) && !chunk.empty?
              gzip.write(chunk)
              bytes_written += chunk.bytesize
            end
          ensure
            stdout.close
          end
          stderr_reader.value
          wait_thread.value
        end
      ensure
        gzip.close
      end
    end

    unless status&.success? && bytes_written.positive?
      exit_status = status&.exitstatus || "unknown"
      raise BackupError, "pg_dump failed (exit status #{exit_status}, #{bytes_written} bytes written)"
    end
    raise BackupError, "PostgreSQL backup archive failed gzip verification" unless valid_backup?(temporary)

    File.rename(temporary, destination)
  ensure
    FileUtils.rm_f(temporary) if temporary
  end
end
