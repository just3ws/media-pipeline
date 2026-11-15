# Run using bin/ci. Keep this path aligned with the GitHub Actions workflow.

CI.run do
  step "Static analysis and Rails security", "bin/mp-analyze static"
  step "Dependency security audits", "bin/mp-analyze dependencies"
  step "Publication contracts", "bin/mp-analyze contracts"
  step "Prepare PostgreSQL test databases", "env RAILS_ENV=test bin/rails db:prepare"
  step "Smoke-test Rails boot", "env RAILS_ENV=test bin/rails runner 'puts Rails.version'"
  step "RSpec", "env RAILS_ENV=test bundle exec rspec"
end
