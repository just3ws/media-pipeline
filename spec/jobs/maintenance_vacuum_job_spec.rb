# frozen_string_literal: true

require "rails_helper"

RSpec.describe MaintenanceVacuumJob, type: :job do
  describe "#perform" do
    let(:connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter) }

    before do
      allow(ActiveRecord::Base).to receive(:connection).and_return(connection)
    end

    it "skips execution gracefully if the adapter is not PostgreSQL" do
      allow(connection).to receive(:adapter_name).and_return("SQLite")
      expect(connection).not_to receive(:execute)

      expect { described_class.new.perform }.not_to raise_error
    end

    it "skips execution if an active database transaction is open" do
      allow(connection).to receive(:adapter_name).and_return("PostgreSQL")
      allow(connection).to receive(:open_transactions).and_return(1)
      expect(connection).not_to receive(:execute)

      expect { described_class.new.perform }.not_to raise_error
    end

    it "executes VACUUM ANALYZE on existing tables when no transaction is open" do
      allow(connection).to receive(:adapter_name).and_return("PostgreSQL")
      allow(connection).to receive(:open_transactions).and_return(0)
      allow(connection).to receive(:table_exists?).with("media_asset_chunks").and_return(true)
      allow(connection).to receive(:table_exists?).with("media_assets").and_return(true)
      allow(connection).to receive(:table_exists?).with("media_asset_events").and_return(true)
      allow(connection).to receive(:table_exists?).with("media_asset_versions").and_return(true)
      allow(connection).to receive(:table_exists?).with("ahoy_events").and_return(true)
      allow(connection).to receive(:table_exists?).with("ahoy_visits").and_return(true)
      allow(connection).to receive(:quote_table_name) { |t| "\"#{t}\"" }

      described_class::TABLES_TO_VACUUM.each do |table|
        expect(connection).to receive(:execute).with("VACUUM ANALYZE \"#{table}\"")
      end

      described_class.new.perform
    end

    it "rescues table-level errors gracefully without aborting the job" do
      allow(connection).to receive(:adapter_name).and_return("PostgreSQL")
      allow(connection).to receive(:open_transactions).and_return(0)
      allow(connection).to receive(:table_exists?).and_return(true)
      allow(connection).to receive(:quote_table_name) { |t| "\"#{t}\"" }
      allow(connection).to receive(:execute).and_raise(StandardError.new("disk error"))

      expect { described_class.new.perform }.not_to raise_error
    end
  end
end
