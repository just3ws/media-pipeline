---
title: Media Publication Pipeline
slug: media-pipeline
version: 1.1.1
last_updated: "2026-11-04T21:36:35Z"
commit_sha: c0242e98d085de45632cf1d507be1a8a7451b02c
architecture_phase: production_ready
framework: Rails 8.1.4
ruby_version: 4.0.9
license: "AGPL-3.0-or-later AND CC-BY-NC-SA-4.0"
service_endpoints:
  public_proxy: "https://media-pipeline.localhost"
  lan_proxy: "https://media-pipeline.lan.just3ws.com"
  puma_bind: "http://127.0.0.1:32000"
  graphql_endpoint: "https://media-pipeline.localhost/graphql"
  graphiql_ide: "https://media-pipeline.localhost/graphiql"
  mission_control_jobs: "https://media-pipeline.localhost/jobs"
  opentelemetry: "http://127.0.0.1:4318"
  openobserve: "http://127.0.0.1:5080"
  jaeger_query: "http://127.0.0.1:16686"
  gemstash_mirror: "https://gemstash.localhost"
  lateral_reference: "https://www.just3ws.localhost"
subsystems:
  background_jobs: Solid Queue (threaded supervisor)
  caching: Solid Cache
  websockets: Solid Cable
  state_machine: AASM
  observability: OpenTelemetry SDK, Lograge JSON, Marginalia
  local_ai: RubyLLM (llama-server 127.0.0.1:11500)
cli_namespace: "mp-*"
---

# Media Publication Pipeline

## Platform version

The root `VERSION` file carries the shared Astronomicon release epoch used by
zdots, adots, `my`, vdots, and the just3ws.github.io site. `mp --version`
reports this epoch alongside the CLI's independent semantic version. The
frontmatter `version` above remains the documentation contract version.

Autonomous video intake, speech-to-text transcription, OpenTelemetry telemetry, and YouTube publication for Mike Hall's projects under his canonical `just3ws` identity. The YouTube API integration currently targets the channel addressed as `@whoistechcmty`; it is a publication endpoint, not a separate owner identity.

UGtastic and WHOIS Tech Community are the same community and oral-history
project across historical naming and branding changes. The Drive root
`whoistechcmty` is a legacy storage identifier and remains unchanged for
operational compatibility.

## Architectural Topology

```text
+-------------------------------------------------------------+
|                      just3ws.localhost                      |
|        (Jekyll / Knowledge Graph / Dossiers / Transcripts)  |
+------------------------------+------------------------------+
                               | Lateral Read-Only Reference
                               v
+-------------------------------------------------------------+
|                  media-pipeline (Port 32000)                |
|             media-pipeline.localhost (Nginx TLS)           |
|                                                             |
|  +-----------------------+       +-----------------------+  |
|  | Solid Queue Workers   |       | Mission Control Jobs  |  |
|  | (Ingest, STT, Upload) |       | (Retries & Redress)   |  |
|  +-----------+-----------+       +-----------------------+  |
|              |                                              |
|              v OTLP (HTTP: 4318 / gRPC: 4317)               |
+--------------+----------------------------------------------+
               |
               v
+-------------------------------------------------------------+
|          zdots opentelemetry-collector (Port 4318)          |
|               (Active PID 876, PHI Redaction)               |
+--------------+------------------------------+---------------+
               |                              |
               v                              v
      OpenObserve (5080)                 Jaeger (14318)
```

## Key Capabilities

1. **Clean Architectural Boundaries**: Separates media ingestion, audio extraction, Whisper transcription, and YouTube Data API publishing from the static personal portfolio site (`just3ws.github.io`).
2. **Safe Array Execution**: Invokes `ffmpeg`, `ztranscribe`, and external utilities via direct argument arrays (`Open3.capture3(*args)`). Zero shell string interpolation or escaping failures on filenames with quotes, spaces, or symbols.
3. **Redress via Mission Control**: Built-in web cockpit at `/jobs` to view queued, in-flight, failed, and blocked jobs. Inspect backtraces, edit metadata inline, and retry failed jobs with a single click.
4. **OpenTelemetry Telemetry**: Emits spans and traces directly to the zdots-managed `opentelemetry-collector` on port 4318, streaming to OpenObserve (5080) and Jaeger (14318).
5. **Unified `$HOME/ai/media-pipeline` Storage Topology**: Operates on `/Users/mike/ai/media-pipeline`, a native local APFS directory synced bidirectionally with Google Drive Computer Backup (`My Drive/ai/media-pipeline`), eliminating macOS `CloudStorage` FileProvider (`com.apple.macl`) `Errno::EPERM` sandbox blocks in `launchd` while preserving seamless mobile and cloud intake.
6. **Centralized Configuration (`PipelineConfigService`)**: All working directories, storage roots, companion repository paths, service ports, host URLs, and launchd daemon identifiers live in `config/pipeline_stages.yml` and resolve through `PipelineConfigService` with environment variable overrides.
7. **Local Gemstash Mirroring**: Bundler queries `https://gemstash.localhost` for fast local caching and offline resilience.
8. **GraphQL and GraphiQL**: Strongly-typed GraphQL schema at `/graphql` with interactive GraphiQL explorer mounted at `/graphiql`.

## Unified CLI Namespace (`mp-*`)

All command-line operations use the `mp` dispatcher or standalone `mp-*` utilities:

- `mp status` (`mp-status`): Real-time queue metrics, worker status, and quota.
- `mp panoramic` (`mp-panoramic`): Inspect durable journey evidence, compare executions, calibrate operational/control cohorts, and evaluate versioned SLO policies. Read commands do not start workers.
- `mp scan` (`mp-scan`): Trigger immediate scan of Maildir ingress queues.
- `mp sync` (`mp-sync`): Synchronize target series from canonical definitions.
- `mp backup` (`mp-backup`): Create or list timestamped, gzip SQLite snapshots.
- `mp mcp` (`mp-mcp`): Run Model Context Protocol stdio server for AI agents.
- `mp swiftbar` (`mp-swiftbar`): Output status pulse for macOS SwiftBar menu bar.
- `mp verify` (`mp-verify`): Run complete quality gates, tests, and security audits.
- `mp-lint`: Unified multi-language static analysis gate.
- `mp-fmt`: Unified multi-language auto-formatter.

## Quality Gates, Linters, and Git Hooks

The codebase enforces strict static analysis and code hygiene across all supported file types:

- **Ruby**: RuboCop (`.rubocop.yml`) with Rails and Performance rules.
- **ERB / HTML**: erb_lint (`.erb_lint.yml`) validating template structure.
- **JavaScript and CSS**: Prettier checking and formatting.
- **Markdown**: mdl (`.mdlrc`) and Prettier.
- **Security**: Brakeman vulnerability scanning with 0 warnings.
- **Zero Em Dashes**: Strict zero em dash policy across all code, YAML, comments, and documentation.

### Running Quality Gates

```bash
# Run all linters and static checks
./bin/mp-lint

# Autocorrect formatting across Ruby, ERB, JS, CSS, and Markdown
./bin/mp-fmt

# Run full test suite and smoke verification
./bin/mp-verify
```

GitHub Actions is intentionally a fast sanity gate: it runs `mp-lint` and
boots Rails without a database-backed test run or system-package installation.
Optional tools such as `mandoc` run when installed and report a clear skip when
absent. The full RSpec suite remains available through `mp-verify` for local
diagnosis and focused development.

### Git Hooks

The repository includes both native `.githooks` and Overcommit support:

```bash
# Enable repository-tracked git hooks
git config core.hooksPath .githooks

# Or use Overcommit
bundle exec overcommit --install
bundle exec overcommit --sign
```

## Target Playlists

- `ramblin-amblin`: Ramblin' & Amblin' field notes (`PLNtb969T2-l0`)
- `the-sound-above`: UGtastic / WHOIS Tech Community oral-history rewatches (`PLVcmLmfz2uyA`)
- `studio-workbench`: Studio Workbench hands-on process cinema and live engineering investigations (`PL_STUDIO_WORKBENCH_PENDING`)
- `errata`: Technical readings, code reviews, and demos (`PLKPAHha6I990`)
- `phalanx-duel`: Phalanx Duel game demonstrations (`PLHenvAZhJjHo`)
- `marginalia`: UGtastic / WHOIS Tech Community historical archive marginalia (`PLCun5kLIQkSQ`)

## Documentation

- [Owner's Manual](docs/owners-manual.md): topology, service map, channel and
  playlist setup, recovery, and moving the pipeline to another Mac.
- [Operations](docs/operations.md): launchd and host service procedures.
- [Panoramic View](docs/panoramic-view.md): workflow instrumentation and evidence.
- [CLI reference](docs/cli.md): command-line interfaces and options.

- [Panoramic View observability plan and operating model](docs/plans/panoramic-observability.md)
- [Panoramic View public synthetic tracer](docs/panoramic-view-tracer.md)
- [Panoramic CLI](docs/cli.md#11-mp-panoramic)
- [Architecture and Design](docs/architecture.md)
- [Entity-Relationship Diagram](docs/erd.md)
- [CLI Reference](docs/cli.md)
- [API and GraphQL Reference](docs/api.md)
- [Operations and Runbooks](docs/operations.md)
- [OpenAPI Specification](docs/openapi.yaml)
- [GraphQL Schema SDL](docs/schema.graphql)
- [Man Page (mandoc)](docs/man/mp.1)
- [Dual Licensing](LICENSE.md)
