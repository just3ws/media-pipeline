# frozen_string_literal: true

module Ztranscribe
  # Base ActiveRecord class for the decoupled ztranscribe ledger database (my / my_test).
  # Keeps ztranscribe tables isolated from media-pipeline's primary ActiveRecord schema.
  class Record < ActiveRecord::Base
    self.abstract_class = true

    def self.ztranscribe_db_config
      if ENV["ZTRANSCRIBE_DATABASE_URL"].present?
        return ENV["ZTRANSCRIBE_DATABASE_URL"]
      end

      default_db = Rails.env.test? ? ENV.fetch("ZTRANSCRIBE_TEST_DB", "my_test") : ENV.fetch("ZTRANSCRIBE_DB", "my")
      {
        adapter: "postgresql",
        encoding: "unicode",
        pool: ENV.fetch("RAILS_MAX_THREADS", 8).to_i,
        host: ENV["DB_HOST"].presence,
        port: ENV.fetch("DB_PORT", 5432).to_i,
        username: ENV.fetch("DB_USER", "mike"),
        password: ENV.fetch("DB_PASSWORD", ""),
        database: default_db
      }.compact
    end

    establish_connection(ztranscribe_db_config)
  end
end
