# Pull Request

## Description

<!-- Provide a clear summary of the change, motivation, and system impact. -->

## Panoramic View Impact

<!-- Describe which operational boundaries (Intake, STT, YouTube API, Google Drive, Jekyll) are touched. -->

- [ ] Ingress & Maildir queues
- [ ] Solid Queue & background workers
- [ ] YouTube Data API & quotas
- [ ] GraphQL / CLI / MCP surfaces
- [ ] Knowledgebase / Dossier sync

## Quality and Verification Checklist

- [ ] `./bin/mp-lint` passes with zero offenses
- [ ] Zero em dashes verified across all edits (enforced by lint)
- [ ] Brakeman reports 0 security warnings
- [ ] RSpec test suite passes (`bundle exec rspec`)
- [ ] Schema files (`docs/schema.graphql`, `docs/openapi.yaml`) updated if models changed
