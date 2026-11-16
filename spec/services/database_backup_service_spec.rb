# frozen_string_literal: true

require "rails_helper"
require "fileutils"

RSpec.describe DatabaseBackupService do
  let(:test_backup_dir) { Rails.root.join("tmp/spec_backups") }

  before do
    stub_const("DatabaseBackupService::BACKUP_DIR", test_backup_dir)
    FileUtils.mkdir_p(test_backup_dir)
  end

  after do
    FileUtils.rm_rf(test_backup_dir)
  end

  describe ".perform" do
    it "creates a compressed gzip snapshot of the active database" do
      config = double(
        database: "media_pipeline_test",
        configuration_hash: { database: "media_pipeline_test", host: "127.0.0.1", port: 5432, username: "test", password: "" }
      )
      allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))
      allow(ActiveRecord::Base).to receive(:connection_db_config).and_return(config)

      status = double(success?: true, exitstatus: 0)
      wait_thread = double(value: status)
      allow(Open3).to receive(:popen3) do |_env, *command, &block|
        expect(command.last).to eq("media_pipeline_test")
        expect(command).to include("--no-password", "--dbname")
        block.call(StringIO.new, StringIO.new("-- PostgreSQL database dump\nSELECT 1;\n"), StringIO.new, wait_thread)
      end

      backup_file = described_class.perform("production")

      expect(File.exist?(backup_file)).to be true
      expect(backup_file.to_s).to end_with(".sql.gz")
      expect(Zlib::GzipReader.open(backup_file, &:read)).to include("-- PostgreSQL database dump")
      expect(described_class.valid_backup?(backup_file)).to be(true)
      expect(File.stat(backup_file).mode & 0o777).to eq(0o600)
    end

    it "does not leave a backup artifact when pg_dump fails" do
      config = double(
        database: "media_pipeline_test",
        configuration_hash: { database: "media_pipeline_test", host: "127.0.0.1", port: 5432, username: "test", password: "" }
      )
      allow(ActiveRecord::Base).to receive(:connection_db_config).and_return(config)

      status = double(success?: false, exitstatus: 1)
      wait_thread = double(value: status)
      allow(Open3).to receive(:popen3) do |_env, *command, &block|
        block.call(StringIO.new, StringIO.new, StringIO.new("pg_dump failed"), wait_thread)
      end

      expect { described_class.perform("production") }.to raise_error(DatabaseBackupService::BackupError)
      expect(Dir.children(test_backup_dir)).to be_empty
    end

    it "rejects a successful pg_dump process that produces no dump bytes" do
      config = double(
        database: "media_pipeline_test",
        configuration_hash: { database: "media_pipeline_test", host: "127.0.0.1", port: 5432, username: "test", password: "" }
      )
      allow(ActiveRecord::Base).to receive(:connection_db_config).and_return(config)

      status = double(success?: true, exitstatus: 0)
      wait_thread = double(value: status)
      allow(Open3).to receive(:popen3) do |_env, *_command, &block|
        block.call(StringIO.new, StringIO.new, StringIO.new, wait_thread)
      end

      expect { described_class.perform("test") }.to raise_error(DatabaseBackupService::BackupError)
      expect(Dir.children(test_backup_dir)).to be_empty
    end
  end

  describe ".backups" do
    it "rejects an invalid gzip archive" do
      invalid_backup = test_backup_dir.join("development_20261115_040000.sql.gz")
      File.write(invalid_backup, "not gzip")

      expect(described_class.valid_backup?(invalid_backup)).to be(false)
    end

    it "lists PostgreSQL and legacy SQLite backups newest first" do
      postgres_backup = test_backup_dir.join("development_20261115_030000.sql.gz")
      sqlite_backup = test_backup_dir.join("development_20261024_084845.sqlite3.gz")
      ignored_file = test_backup_dir.join("notes.txt")
      [postgres_backup, sqlite_backup, ignored_file].each { |file| File.write(file, "fixture") }
      FileUtils.touch(postgres_backup, mtime: Time.utc(2026, 11, 15, 3))
      FileUtils.touch(sqlite_backup, mtime: Time.utc(2026, 10, 24, 8))

      expect(described_class.backups).to eq([postgres_backup, sqlite_backup])
    end

    it "finds the newest backup for one environment" do
      development_backup = test_backup_dir.join("development_20261114_030000.sql.gz")
      production_backup = test_backup_dir.join("production_20261115_030000.sql.gz")
      [development_backup, production_backup].each { |file| File.write(file, "fixture") }
      FileUtils.touch(development_backup, mtime: Time.utc(2026, 11, 14, 3))
      FileUtils.touch(production_backup, mtime: Time.utc(2026, 11, 15, 3))

      expect(described_class.latest_backup("development")).to eq(development_backup)
    end
  end

  describe ".prune_old_backups" do
    it "retains only the most recent snapshots up to RETENTION_LIMIT" do
      # Create 13 mock backup files with staggered timestamps
      13.times do |i|
        file = test_backup_dir.join("test_20261024_#{format('%04d', i)}.sql.gz")
        File.write(file, "backup content #{i}")
        FileUtils.touch(file, mtime: Time.now - (13 - i) * 60)
      end

      expect(Dir.glob(test_backup_dir.join("test_*.sql.gz")).size).to eq(13)

      described_class.prune_old_backups("test", ext: "sql.gz")

      remaining = Dir.glob(test_backup_dir.join("test_*.sql.gz"))
      expect(remaining.size).to eq(DatabaseBackupService::RETENTION_LIMIT)
    end
  end
end
