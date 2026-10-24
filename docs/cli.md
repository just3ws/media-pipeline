---
title: Media Pipeline CLI Reference (mp-*)
slug: cli-reference
version: 1.0.0
last_updated: "2026-10-24T09:15:00-05:00"
namespace: "mp-*"
subcommands:
  - mp-status
  - mp-scan
  - mp-sync
  - mp-backup
  - mp-mcp
  - mp-swiftbar
  - mp-verify
---

# Media Pipeline CLI Reference (`mp-*`)

The `mp` suite uses namespaced command-line binaries following the pattern of tools like `kubectl` or `git`.
You can execute commands through the `mp` dispatcher or invoke each binary directly.

## Dispatcher: `mp`

```bash
mp <command> [options]
```

Examples:

```bash
mp status --compact
mp scan
mp backup --list
mp verify
```

## Subcommands

### 1. `mp-status`

Displays queue counts, quota cooldown state, and recent activity.

- `--compact`, `-c`: Prints single-line pulse for scripts or terminal status bars.
- `--json`, `-j`: Outputs structured JSON matching `docs/schemas/status.schema.json`.
- `--queues`, `-q`: Displays only queue metrics.

### 2. `mp-scan`

Triggers an immediate ingress scan of Maildir directories across local SSD and Google Drive.
Enqueues newly discovered video files into Solid Queue.

### 3. `mp-sync`

Synchronizes series targets, categories, and YouTube playlist IDs from canonical definitions.
Defaults to `just3ws.github.io/_data/media_intake_targets.yml` with optional URL support.

### 4. `mp-backup`

Creates and manages timestamped SQLite database snapshots.

- (default): Creates a new `.sqlite3.gz` snapshot in `storage/backups/`.
- `--list`, `-l`: Lists existing snapshots with sizes and dates.
- `--database NAME`, `-d NAME`: Selects target database (default: development).
- Retention: Automatically retains the 10 most recent snapshots and prunes older ones.

### 5. `mp-mcp`

Model Context Protocol stdio server for LLM integration.
Enables AI agents to query status, inspect assets, and trigger operations over JSON-RPC.

### 6. `mp-swiftbar`

Outputs formatted text for the macOS SwiftBar menu bar plugin.
Provides a single-line emoji pulse and an interactive dropdown menu with links and actions.

### 7. `mp-verify`

Comprehensive local verification gate:

1. Checks SQLite database integrity (`PRAGMA integrity_check`).
2. Asserts target configurations exist.
3. Runs Brakeman static security analysis.
4. Verifies MCP server stdio contract.
5. Verifies zero em dashes across code, docs, and configurations.
6. Executes full RSpec test suite.
