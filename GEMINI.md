# GEMINI.md: Gemini CLI & Antigravity Project Guidance

<!-- COLD-START RESUME STATE lives in the CURRENT FOCUS block at the top of
     >>> AGENTS.md <<< (read it first. Closing a session = rewrite that
     block in AGENTS.md, then commit). -->

## Required Project Context

Before changing this repository:
1. Read `AGENTS.md` for ecosystem topology, background jobs, operational endpoints, and registered tools.
2. Read `README.md` for subsystem architectures and CLI references.
3. Read `docs/purpose-specification.md` for the six non-negotiable architectural tenets.
4. Read `docs/architecture.md` for the two-tier local NVMe and cloud storage hierarchy.
5. Read `docs/enrich-publish-partition-specification.md` for the decoupled two-lane pipeline specification.

Do not treat this repository as an isolated web application. Its installed localhost service (`media-pipeline.localhost:32000`) is part of Mike's local system and is the sole ingestion and YouTube publication engine for the `@just3ws-mike` channel (historically `@whoistechcmty`).

---

## Ecosystem Context & Lateral Information Retrieval

`media-pipeline` is part of Mike Hall's personal OS ("zdots") across interconnected repositories:

1. **`zdots` (`~/.config/zsh`)**: Platform root, local daemon supervisor, and telemetry sinks (OpenTelemetry collector on port 4318, OpenObserve on 5080, Jaeger on 16686/14318).
2. **`adots` (`~/.homegit`)**: Tracks dotfiles under `$HOME` and stores daily cross-tool agent handoffs in `~/.config/adots/handoffs/`. Always inspect the latest handoff file at session start.
3. **`just3ws.github.io` (`~/github.com/just3ws/just3ws.github.io`)**: Lateral reference and Jekyll portfolio site. Contains:
   - Canonical intake target configurations: `_data/media_intake_targets.yml` (sync via `bin/mp sync`).
   - Concept & Entity Knowledge Graph: `_data/knowledge_graph.json`.
   - CareerOS Datalake (218 transcripts, 28 roles): query via `ruby ../just3ws.github.io/bin/query_career_datalake.rb -s "<query>"`.
4. **`dehum` (`~/github.com/just3ws/dehum`)**: Specialized forensic audio DSP engine for 60 Hz electromagnetic hum elimination, impulse micro-arcing de-clicking, and clock-drift correction.
5. **`wwworkremote` (`~/github.com/wwworkremote/wwworkremote`)**: Remote engineering market datalake and career matching platform.

### How to Query Knowledge & Code Graphs
- **Local Media Pipeline Graph (`graphify`)**:
  ```bash
  graphify query "<topic or symbol>" --graph graphify-out/graph.json --budget 800
  graphify explain "<node>" --graph graphify-out/graph.json
  graphify path "<source>" "<target>" --graph graphify-out/graph.json
  ```
- **Global Ecosystem Graph**: Query `~/.graphify/global-graph.json` across `media-pipeline`, `just3ws`, `dehum`, and `wwworkremote`.

### How to Get Help & Diagnostics
- **Automated Preflight**: Run `bin/mp service doctor` for immediate health diagnostics across all 10 subsystems.
- **Queue & Quota Status**: Run `bin/mp status` or `bin/mp status --tsv`.
- **Queue Diagnosis & Intelligent Recovery**: Run `bin/mp query` (`bin/mp queue`), `bin/mp retry <ID>`, or `bin/mp resume`.
- **Daily Activity Reports & Timeline**: Run `bin/mp report` or `bin/mp report -t 7`.
- **Affective Tone & Pinnable Insights**: Run `bin/mp sentiment --flagged` or `bin/mp sentiment --insights`.
- **YouTube API Telemetry & Optimization**: Run `bin/mp youtube --stats` or `bin/mp youtube --recent`.
- **System Inventory**: Run `bin/mp inventory manifest` or `bin/mp inventory check <path>`.
- **Mission Control Jobs**: Browse `https://media-pipeline.localhost/jobs` to inspect, retry, or redress failed background jobs.
- **PgHero**: Browse `https://media-pipeline.localhost/pghero` for database metrics and query profiling.
- **Capabilities & Discovery Manifest**: Run `bin/mp capabilities` (`bin/mp-capabilities`, `--json`, `--check`) or query `GET https://media-pipeline.localhost/api/capabilities` (`/.well-known/media-pipeline-capabilities.json`).
- **Sovereign YouTube Datalake CLI**: Run `bin/mp datalake <status|sync|seed|drift|plan|taxonomy|export>` (or HTTP `GET /api/datalake`, `/api/drift`, `/api/plan`, `/api/taxonomy`) for 0-API-unit channel stats, drift audits, 3-tier playlist taxonomy, and multi-day quota-aware publish planning.
- **Unified Pipeline Inquiry CLI**: Run `bin/mp inquire <topic>` (or `bin/mp ask <topic>`) for read-only inquiries across `overview`, `videos`, `video`, `search`, `youtube`, `datalake`, `drift`, `plan`, `queues`, `blockages`, `targets`, `reports`, `health`, `capabilities`, and `context`.
- **MCP Stdio Server**: Run `bin/mp mcp` (`bin/mcp_server.rb`, registered in `mcp.json` and `.agents/mcp_config.json`, supporting `initialize`, `server/discover`, `tools/*`, `resources/*`, `prompts/*`) for native AI tool calling (18 tools including `media_pipeline_status`, `media_pipeline_list_assets`, `media_pipeline_inspect_asset`, `media_pipeline_search_transcripts`, `media_pipeline_youtube_inquiry`, `media_pipeline_datalake`, `media_pipeline_drift`, `media_pipeline_publish_plan`, `media_pipeline_playlist_taxonomy`, `media_pipeline_query_queues`, `media_pipeline_blockages`, `media_pipeline_targets`, `media_pipeline_reports`, `media_pipeline_health`, `media_pipeline_capabilities`, `media_pipeline_read_context_doc`, `media_pipeline_trigger_scan`, `media_pipeline_retry_asset`; plus 11 resources and 3 prompts).

---

## Non-Negotiable Canonical Entity Naming & Ground Truth

- **SCMC** is strictly **Software Craftsmanship McHenry County**. It is NEVER "Software Craftsmanship Movement", "Software Craftsmanship Meetup", "Software Craftsmanship Midwest", "Supply Chain Management", or anything else. Mike Hall co-founded SCMC in late 2009 with Ryan Gerry and Jim Suchy, hosted at Follett Software Company in McHenry, IL.
- **Media Pipeline Storage Hierarchy & Conventions**:
  - Channel Root: strictly `just3ws-mike` (consolidated from legacy `whoistechcmty`).
  - Local Ingress Symlink: `~/ai/media-pipeline` is a symbolic link pointing to `~/Library/CloudStorage/GoogleDrive-mike@just3ws.com/My Drive/ai/media-pipeline`.
  - Cloud Base Pattern: `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline/just3ws-mike/<series_slug>/<lifecycle_dir>/`.
  - Target Series Slugs: `ramblin-amblin`, `the-sound-above`, `errata`, `phalanx-duel`, `marginalia`, `studio-workbench` (plus isolated synthetic test target `panoramic-view-tracer`).
  - Lifecycle Queues: `staged/`, `hydrating/`, `pending/`, `processing/`, `enriched/`, `processed/`, `failed/`, `corrupt/`, `blocked/`.
  - Invariant: Mobile phone and desktop uploads into Google Drive land in `My Drive/ai/media-pipeline/just3ws-mike/<target>/staged/`. The cloud path MUST target the `ai/` namespace.
  - Invariant: `/Users/mike/ai` MUST NOT be registered under "Folders from your computer" (`My Mac`) in Google Drive Preferences. Google Drive's "My Mac" engine does not support on-demand dataless files and forces complete local SSD downloads of all files in the tree. On-demand streaming operates exclusively through Google Drive's "Folders from Drive" (`My Drive` / Apple FileProvider).

---

## The Ponytail Principle: Reducing Premature Technical Debt

Premature abstraction is the most expensive technical debt because you pay the maintenance, testing, and cognitive taxes on code that serves zero real callers.

Before introducing a new abstraction, climb the 4-rung ladder from the ground up and stop at the lowest rung that satisfies the requirement:

1. **Rung 1: Omission (YAGNI)**: If a capability is speculative or unrequested, zero lines of code carry zero bugs and zero maintenance overhead.
2. **Rung 2: Inlining (Constants Over Config)**: Hardcode sane defaults directly in place. Do not create dynamic abstractions for static single-use values.
3. **Rung 3: Standard Library & Procedural Simplicity**: Use language built-ins and standard libraries before reaching for heavy external frameworks or event loops.
4. **Rung 4: Annotated Seam (`# ponytail: <rationale>`)**: When taking a deliberate, pragmatic shortcut, mark it explicitly. Format:
   ```ruby
   # ponytail: <what was simplified>: <why it is sufficient for single-operator local platform>;
   # upgrade trigger: <condition that justifies building full abstraction>.
   ```

Running `git grep -n "ponytail:"` must always yield a living inventory of every conscious trade-off and deliberate shortcut across the repository.

---

## Verification Gates & Quality Contracts

To ensure complete stability:
1. **Linters and Static Analysis**: Run `bin/mp-lint` (RuboCop, ERB Lint, Prettier, mdl, YAML, JSON, Mandoc, Brakeman with 0 warnings, zero em dashes).
2. **Deterministic Automated Tests**: Run `bundle exec rspec` (415 examples, 0 failures).
3. **Diagnostics & Doctor Preflight**: Run `bin/mp service doctor` to verify system health, database connectivity, and Section 10 storage conventions.
4. **Maintain 100% Em-Dash-Free Compliance**: Never use `\u2014` in any code, templates, documentation, or commit messages.
