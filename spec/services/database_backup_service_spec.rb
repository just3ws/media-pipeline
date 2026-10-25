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
      backup_file = described_class.perform("test")

      expect(File.exist?(backup_file)).to be true
      expect(backup_file.to_s).to end_with(".gz")
      expect(File.size(backup_file)).to be > 0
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
