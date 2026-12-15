---
title: Media Publication Pipeline
slug: media-pipeline
version: 1.1.1
last_updated: "2026-12-14T23:30:00Z"
architecture_phase: production_ready
framework: Rails 8.1.4.1
ruby_version: 4.0.10
license: "AGPL-3.0-or-later AND CC-BY-NC-SA-4.0"
service_endpoints:
  public_proxy: "https://media-pipeline.localhost"
  lan_proxy: "https://media-pipeline.lan.just3ws.com"
  puma_bind: "http://127.0.0.1:32000"
  graphql_endpoint: "https://media-pipeline.localhost/graphql"
  capabilities_endpoint: "https://media-pipeline.localhost/api/capabilities"
  well_known_capabilities: "https://media-pipeline.localhost/.well-known/media-pipeline-capabilities.json"
  docs_portal: "https://media-pipeline.localhost/_docs"
  panoramic_orbit: "https://media-pipeline.localhost/panoramic/orbit"
  graphiql_ide: "https://media-pipeline.localhost/graphiql"
  mission_control_jobs: "https://media-pipeline.localhost/jobs"
  opentelemetry: "http://127.0.0.1:4318"
  jaeger_query: "http://127.0.0.1:16686"
  gemstash_mirror: "https://gemstash.localhost"
  lateral_reference: "https://www.just3ws.localhost"
subsystems:
  background_jobs: Solid Queue (threaded supervisor)
  caching: Solid Cache
  realtime_stream: "Server-Sent Events (GET /live/stream)"
  state_machine: AASM
  observability: "OpenTelemetry SDK, Lograge LTSV, Marginalia"
  local_ai: RubyLLM (llama-server 127.0.0.1:11500)
cli_namespace: "mp-*"
---

# Media Publication Pipeline

## Platform version

The root `VERSION` file carries the shared Astronomicon release epoch used by
zdots, adots, `my`, vdots, and the just3ws.github.io site. `mp --version`
reports this epoch alongside the CLI's independent semantic version. The
frontmatter `version` above remains the documentation contract version.

Autonomous video intake, speech-to-text transcription, OpenTelemetry telemetry, and YouTube publication for Mike Hall's projects under his canonical `just3ws` identity. The YouTube API integration targets the official channel addressed as `@just3ws-mike` (consolidated from `@whoistechcmty`).

UGtastic and WHOIS Tech Community are the same community and oral-history
project across historical naming and branding changes, owned by Mike Hall (`just3ws`).
The active channel storage root is `just3ws-mike` (renamed from the legacy `whoistechcmty` storage identifier).

## Architectural Topology

```text
+-------------------------------------------------------------+
|                      just3ws.localhost                      |
|        (Jekyll / Knowledge Graph / Dossiers / Transcripts)  |
+------------------------------+------------------------------+
                               | Target config and output sync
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
|                        (PHI Redaction)                      |
+------------------------------+------------------------------+
                               |
                               v
                         Jaeger (16686)
```

## Key Capabilities

1. **Clean Architectural Boundaries**: Separates media ingestion, audio extraction, `ztranscribe` transcription, and YouTube Data API publishing from the static personal portfolio site (`just3ws.github.io`).
2. **Safe Array Execution**: Invokes `ffmpeg`, `ztranscribe`, and external utilities via direct argument arrays (`Open3.capture3(*args)`). Zero shell string interpolation or escaping failures on filenames with quotes, spaces, or symbols.
3. **Redress via Mission Control**: Built-in web cockpit at `/jobs` to view queued, in-flight, failed, and blocked jobs. Inspect backtraces, edit metadata inline, and retry failed jobs with a single click.
4. **OpenTelemetry Telemetry**: Emits spans and traces directly to the zdots-managed `opentelemetry-collector` on port 4318, streaming to Jaeger.
5. **Unified `$HOME/ai/media-pipeline` Storage Topology**: Operates on `$HOME/ai/media-pipeline`, a symbolic link to Google Drive's native Apple FileProvider stream (`My Drive/ai/media-pipeline`), using `NSFileCoordinator` on-demand reads and local NVMe staging (`tmp/staging/`) while preserving seamless mobile and cloud intake.
6. **Centralized Configuration (`PipelineConfigService`)**: All working directories, storage roots, companion repository paths, service ports, host URLs, and launchd daemon identifiers live in `config/pipeline_stages.yml` and resolve through `PipelineConfigService` with environment variable overrides.
7. **Local Gemstash Mirroring**: Bundler queries `https://gemstash.localhost` for fast local caching and offline resilience.
8. **GraphQL and GraphiQL**: Strongly-typed GraphQL schema at `/graphql` with interactive GraphiQL explorer mounted at `/graphiql`.
9. **Panoramic Architecture & Proof Portal (`/_docs`) & 3D Orbit Viewer (`/panoramic/orbit`)**: Development/test documentation portal at `/_docs` with 10 modular audit chapters (`docs/audit/`), 21 compiled SVG diagrams (`docs/diagrams/rendered/`), live `mandoc -Thtml` man pages, YARD API docs (`/docs/yard/index.html`), standalone Pandoc HTML bundle (`/docs/system-audit.html`), Z3 formal proof gates (`docs/proofs/*.smt2`), NIST SP 800-53 / CSF 2.0 controls (`config/nist_controls.yml`), drift verification (`bundle exec rake docs:verify`), and an interactive 3D Panoramic Orbit & Journey Sequencer at `/panoramic/orbit` (navigable via `Cmd+Shift+K`).

## Unified CLI Namespace (`mp-*`)

All command-line operations use the `mp` dispatcher or standalone `mp-*` utilities:

- `mp capabilities` (`mp-capabilities`): Emit canonical pipeline capabilities and discovery manifest (CLI, MCP, HTTP, docs).
- `mp datalake` (`mp-datalake`): Sync, seed, export, and query the sovereign YouTube datalake (`status`, `drift`, `plan`, `taxonomy`).
- `mp inquire` (`mp-inquire`, `mp ask`): Unified read-only inquiry CLI for YouTube pipeline status, videos, transcripts, quota, datalake, drift, plan, blockages, targets, reports, health, and context docs.
- `mp status` (`mp-status`): Real-time queue metrics, worker status, and quota.
- `mp query` (`mp-query`, `mp-queue`): Detailed queue breakdown, worker heartbeats, failed asset recovery strategies, and blocked holds.
- `mp retry` (`mp-retry`): Intelligently retry or resume failed, interrupted, or blocked assets (Strategy A: resumable upload, Strategy B: publish enriched, Strategy C: re-hydrate).
- `mp resume` (`mp-resume`): Unpause Solid Queue lanes and dispatch pending publications.
- `mp panoramic` (`mp-panoramic`): Inspect durable journey evidence, compare executions, calibrate operational/control cohorts, and evaluate versioned SLO policies. Read commands do not start workers.
- `mp report` (`mp-report`): Inspect daily activity reports, 24-hour production deliveries, and rate-limit cooldown timelines.
- `mp sentiment` (`mp-sentiment`, `mp-classify`): Inspect affective tone classifications, mindfulness flags, and pinnable takeaways.
- `mp youtube` (`mp-youtube`): Audit outbound YouTube Data API v3 request logs, latency, and quota patterns.
- `mp live` (`mp-live`): List, create, and bind YouTube Live broadcasts to your channel stream.
- `mp clip-montage` (`mp-clip-montage`): Search transcripts, discover Shorts proposals, and build vertical clip montages.
- `mp titles` (`mp-titles`): Review and reconcile transcript-grounded YouTube titles via Apfel / local LLM.
- `mp reconcile` (`mp-reconcile`): Compare local and YouTube records or resolve ambiguous upload outcomes.
- `mp recover` (`mp-recover`): Inspect File Provider source hydration and container integrity without starting workers.
- `mp inventory` (`mp-inventory`): Export catalog manifests, check external video folders, and promote staged recordings.
- `mp scan` (`mp-scan`): Trigger immediate scan of Maildir ingress queues.
- `mp sync` (`mp-sync`): Synchronize target series from canonical definitions.
- `mp backup` (`mp-backup`): Create or list timestamped, gzip database snapshots.
- `mp mcp` (`mp-mcp`): Run Model Context Protocol stdio server for AI agents.
- `mp swiftbar` (`mp-swiftbar`): Output status pulse for macOS SwiftBar menu bar.
- `mp verify` (`mp-verify`): Run complete quality gates, tests, and security audits.
- `mp analyze`: Run static, dependency, contract, Bullet, CI, or full verification profiles.
- `mp-lint`: Unified multi-language static analysis gate.
- `mp-fmt`: Unified multi-language auto-formatter.

## Quality Gates, Linters, and Git Hooks

The codebase enforces strict static analysis and code hygiene across all supported file types:

- **Ruby**: RuboCop (`.rubocop.yml`) with Rails and Performance rules.
- **ERB / HTML**: erb_lint (`.erb_lint.yml`) validating template structure.
- **JavaScript and CSS**: Pinned Prettier checking and formatting.
- **Shell**: ShellCheck across executable shell entrypoints and Git hooks.
- **Markdown**: mdl (`.mdlrc`) for README, project docs, and GitHub templates.
- **Security**: Brakeman vulnerability scanning with 0 warnings.
- **Dependencies**: Bundler Audit and Importmap audit.
- **Zero Em Dashes**: Strict zero em dash policy across all code, YAML, comments, and documentation.

### Running Quality Gates

```bash
# Install the pinned JS/CSS formatter before running static checks
npm ci

# Run all linters and static checks
./bin/mp-lint

# Run static, dependency, contracts, and RSpec checks
./bin/mp-analyze ci

# Autocorrect formatting across Ruby, ERB, JS, CSS, and Markdown
./bin/mp-fmt

# Run full test suite and smoke verification
./bin/mp-verify

# Validate and exercise the publication RBS contracts without a database
./bin/mp-typecheck
```

GitHub Actions runs static checks, both dependency audits, publication RBS
contracts, a PostgreSQL/pgvector test database, media prerequisites, a Rails
boot check, and the full RSpec suite. `bin/ci` follows the same checks locally.
Static analysis tools are required; install `shellcheck`, `mandoc`, and Node.js
along with the Ruby bundle before running `mp-lint`.

Publication inputs and post-publish outcomes use validated Ruby `Data` values
with RBS signatures in `sig/publication_contracts.rbs`. `mp typecheck` validates
those signatures and checks exercised argument and return types using the Ruby
RBS project's runtime instrumentation. This is focused contract coverage;
whole-application static checking is not enabled.

### Git Hooks

The repository uses native, tracked `.githooks`. Pre-commit runs static checks;
pre-push runs the same CI profile as the pull request workflow:

```bash
# Enable repository-tracked git hooks
git config core.hooksPath .githooks
```

See [analysis tooling](docs/analysis-tooling.md) for tool capabilities, signal
handling, and on-demand profiles.

## Target Playlists

- `ramblin-amblin`: Ramblin' & Amblin' field notes (`PLNtb969T2-l0`)
- `the-sound-above`: UGtastic / WHOIS Tech Community oral-history rewatches (`PLVcmLmfz2uyA`)
- `studio-workbench`: Studio Workbench hands-on process cinema and live engineering investigations (`PLHsdpV47tSqk`)
- `errata`: Technical readings, code reviews, and demos (`PLKPAHha6I990`)
- `phalanx-duel`: Phalanx Duel game demonstrations (`PLHenvAZhJjHo`)
- `marginalia`: UGtastic / WHOIS Tech Community historical archive marginalia (`PLCun5kLIQkSQ`)

## Documentation

- [Owner's Manual](docs/owners-manual.md): topology, service map, channel and
  playlist setup, recovery, and moving the pipeline to another Mac.
- [Operations and Runbooks](docs/operations.md): launchd, queue diagnosis, intelligent asset recovery, and host service procedures.
- [Panoramic View](docs/panoramic-view.md): workflow instrumentation, subprocess cartography, and evidence.
- [Panoramic View observability plan and operating model](docs/plans/panoramic-observability.md)
- [Panoramic View public synthetic tracer](docs/panoramic-view-tracer.md)
- [Workflow Map](docs/workflow-map.md): end-to-end state transitions, sequence diagrams, and duplicate/cancellation handling.
- [Enrich / Publish Partition Specification](docs/enrich-publish-partition-specification.md): decoupled two-lane conveyor and hydration gate.
- [Architecture and Design](docs/architecture.md)
- [Purpose Specification](docs/purpose-specification.md)
- [Entity-Relationship Diagram](docs/erd.md)
- [CLI Reference](docs/cli.md)
- [API and GraphQL Reference](docs/api.md)
- [OpenAPI Specification](docs/openapi.yaml)
- [GraphQL Schema SDL](docs/schema.graphql)
- [Man Page (mandoc)](docs/man/mp.1)
- [Dual Licensing](LICENSE.md)

## Backlog & Cross-Repo Coordination

Work across `media-pipeline`, `ztranscribe`, `just3ws.github.io`, and `phalanxduel.github.io` is tracked in `backlog/` (`MrLesk/Backlog.md`) via `backlog task list` (`MP-001` through `MP-013`).

### Platform Dependency Direction

```text
zdots (local platform root: LLM, keychain, OTel, PVL)
  └─> ztranscribe (independent Apple Silicon STT + diarization CLI)
        ^
        │ invoked via ztranscribe.v1 / ZTRANSCRIBE_BIN
media-pipeline (Rails 8 intake, review cockpit, YouTube publisher)
  ├─> just3ws/just3ws.github.io (transcripts, video_assets.yml, site sync)
  └─> phalanxduel/phalanxduel (game tutorials, walkthroughs, playlists)
```

- **Live Broadcast & Hygiene CLI:** `mp live list|create`, `YoutubeGhostPruneService`, and nightly `YoutubeEmbeddableBackfillJob` (`04:05 America/Chicago`, prioritized by *The Sound Above* sequence).
- **Operator Cockpit Triage:** 6-frame `screencap` strips, `Refresh screencaps`, and `Prev`/`Next`/`Jump` asset navigation on `/media_assets/:id`.

## Sponsorship & Profiles

- **Support & Sponsorship:** [just3ws.com/support](https://www.just3ws.com/support/) · [GitHub Sponsors](https://github.com/sponsors/just3ws) · [Patreon](https://www.patreon.com/c/just3ws) · [Buy Me a Coffee](https://buymeacoffee.com/just3ws)
- **Profiles & Repositories:** [Website](https://www.just3ws.com/) · [YouTube (@just3ws-mike)](https://www.youtube.com/@just3ws-mike) · [ztranscribe](https://github.com/just3ws/ztranscribe) · [just3ws.github.io](https://github.com/just3ws/just3ws.github.io) · [Phalanx Duel](https://github.com/phalanxduel/phalanxduel) · [LinkedIn](https://www.linkedin.com/in/just3ws/)
