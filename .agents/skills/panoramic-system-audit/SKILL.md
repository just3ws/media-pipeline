---
name: panoramic-system-audit
description: Performs zero-assumption system architecture, toolchain, PostgreSQL schema/telemetry, state machine, CLI strong-params, OpenTelemetry conformance, and Z3 formal proof audits, mounting the living documentation portal at /_docs with rake docs:verify drift guards.
---

# Panoramic System Audit Skill

Use this skill whenever the system schema, routes, CLI flags, background jobs, OpenTelemetry instrumentation, or architectural boundaries change and you need to re-verify documentation parity, Z3 proof invariants, and the `/_docs` portal.

## Non-Negotiable Constraints

1. **Read-Only Data Safety:** Never mutate database records, run `VACUUM`/`ANALYZE`, or edit `/etc/nginx` or `/etc/hosts`.
2. **Zero Hallucination:** Every hostname, port, column, state transition, callback, span attribute, and CLI flag must cite its exact `file_path:line_number`.
3. **Zero Em Dashes:** Never emit `\u2014` in any Markdown, Ruby, ERB, D2, Mermaid, or man page file.
4. **Syntax Verification:** Compile and lint every `.d2`, `.mmd`, `.dot`, `.smt2`, `.1`, and `.md` file before finishing.

## Repeatable Audit Workflow

### 1. Environment, Toolchain, and Ingress Introspection

- Inspect Ruby (`ruby -v`, YJIT status), Bundler, Node/Yarn/Bun, Clang/Rust, PostgreSQL extensions (`pg_extension`), and Nginx server blocks (`/opt/homebrew/etc/nginx/servers/`).
- Verify diagram and docs tools (`d2`, `mmdc`, `dot`, `bundle exec erd`, `yard`, `pandoc`, `/usr/bin/mandoc`, `z3`).

### 2. Schema, Telemetry, State Machines, and Callback Introspection

- Dump read-only schema metadata (`pg_dump --schema-only`) and query `pg_stat_user_tables`, `pg_stat_user_indexes`, `pg_stat_statements`, and `pg_locks`.
- Introspect `ApplicationRecord.descendants` for AASM states, `ActiveRecord::Enum`, `encrypted_attributes`, and `_validate`/`_save`/`_commit` callbacks.
- Map every controller action's Strong Parameters (`params.require`/`permit`), CSRF exemptions, and GraphQL mutations.

### 3. Panoramic View 4D Cartography and Three-Account Reconciliation

- Reconcile **Account 1 (Docs/README/OpenAPI)** vs. **Account 2 (Implemented Rails/Postgres model)** vs. **Account 3 (Observed OTel traces & PG stats)** in `docs/audit/08-panoramic-view-cartography.md`.
- Record every contradiction, blind spot, or missing index in the **Delta Inventory**.

### 4. Z3 Formal Proof Gates and Conformance Ledger

- Maintain SMT-LIB2 proofs in `docs/proofs/`:
  - `fk_dag_cycle_check.smt2`: Cross-table PostgreSQL FK DAG topological deletion order (`unsat`).
  - `fsm_termination.smt2`: Primary AASM bounded termination and zero-duplicate publication invariant (`unsat`).
  - `panoramic_view.smt2`: Panoramic View causal recoverability, SLI bounds, quota safety, and zero cartographic drift (`unsat`).
- Run `bundle exec rake docs:build` to compile all diagrams, lint `docs/man/*.1`, run Z3, regenerate `docs/proofs/conformance_ledger.json`, rebuild YARD (`public/docs/yard`), and compile `public/docs/system-audit.html`.

### 5. Drift Guard and Portal Verification

Run the complete verification chain:

```bash
bundle exec rake docs:verify
bundle exec rspec spec/requests/internal/docs_spec.rb
bin/mp-lint
```

Verify the live development portal at `https://media-pipeline.localhost/_docs` (tabs: `overview`, `panoramic`, `otel`, `proofs`, `telemetry`, `cascades`, `security`, `ponytail`, `graphql`, `nist`), `/docs/system-audit.html`, and `/docs/yard/index.html`.

### 6. 3D Panoramic Orbit & Journey Sequencer (`/panoramic/orbit`)

- **Topology Service:** `app/services/panoramic_orbit_topology_service.rb` aggregates `media-publication.v3` + `ztranscribe.v1`, attaches per-node latency percentiles (`p50`/`p90`/`p95`/`p99`) and gate pass-through percentages from `PanoramicCalibrationService`, and projects the 20 most recent operational `PanoramicRun` journeys + 2 canonical golden paths into `GET /panoramic/graph.json`.
- **Interactive 3D Canvas (`app/views/panoramic/orbit.html.erb`):** Zero-dependency, offline-first 3D orbit/pan/zoom canvas across Longitudinal X, Latitudinal Stack Y, and Bounded Context/Offramp Z planes with Path A vs. Path B divergence comparison, sequence playback (`Space`, `<-`/`->`) with Follow Camera, 3D Latency Heatmap (`H`), live SSE pulse (`GET /live/stream`), and clickable node/gate Telemetry Inspector.
- **Command Palette (`Cmd+Shift+K`):** `app/views/shared/_command_palette.html.erb` and `IntelligenceController#palette` expose `/panoramic/orbit`, `/_docs` tabs, Pandoc HTML, YARD docs, and live search over `docs/audit/*.md` and `docs/diagrams/rendered/*.svg`.
