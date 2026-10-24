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
    it "creates a compressed gzip snapshot of the test database" do
      backup_file = described_class.perform("test")

      expect(File.exist?(backup_file)).to be true
      expect(backup_file.to_s).to end_with(".sqlite3.gz")
      expect(File.size(backup_file)).to be > 0
    end

    it "raises an error if the database file does not exist" do
      expect {
        described_class.perform("nonexistent_database")
      }.to raise_error(/Source database does not exist/)
    end
  end

  describe ".prune_old_backups" do
    it "retains only the most recent snapshots up to RETENTION_LIMIT" do
      # Create 13 mock backup files with staggered timestamps
      13.times do |i|
        file = test_backup_dir.join("test_20261024_#{format('%04d', i)}.sqlite3.gz")
        File.write(file, "backup content #{i}")
        FileUtils.touch(file, mtime: Time.now - (13 - i) * 60)
      end

      expect(Dir.glob(test_backup_dir.join("test_*.sqlite3.gz")).size).to eq(13)

      described_class.prune_old_backups("test")

      remaining = Dir.glob(test_backup_dir.join("test_*.sqlite3.gz"))
      expect(remaining.size).to eq(DatabaseBackupService::RETENTION_LIMIT)
    end
  end
end
