# 06. CLI Strong Parameters, Mutex Matrix, and Mandoc Audit

This chapter audits all custom CLI entrypoints in `bin/`, Rake tasks in `lib/tasks/`, parameter validation rules (XOR, AND, conditional dependencies), exit code contracts, signal traps, and `mandoc -Tlint` manual page parity.

## CLI Strong Parameters: Permitted vs. Forbidden Combinations

| Command | Rule Type | Contract & Citation | Exit Code on Violation |
| :--- | :--- | :--- | :--- |
| `bin/mp` | Dispatch | Zero args or `-h`/`--help` prints help (`exit 0`); `-v`/`--version` prints version (`exit 0`); unknown subcommand writes to `STDERR` (`bin/mp:100-137`) | `1` |
| `bin/mp-reconcile` | XOR | `--video-id ID` and `--confirm-no-video` are mutually exclusive for upload resolution; supplying neither or invalid option raises `OptionParser::ParseError` (`bin/mp-reconcile:12-51`) | `2` (usage), `1` (runtime) |
| `bin/mp-duplicates` | Conditional AND | `--level hash` requires `--max-bytes N`; `--ids` must be positive integers (`/A[1-9]d*z/`); `--force-hash` still refuses non-local cloud placeholders (`bin/mp-duplicates:13-49`) | `2` |
| `bin/mp-blockages` | Strict Positional | `--ids` must match positive integers; unexpected positional `ARGV` raises `OptionParser::InvalidArgument` (`bin/mp-blockages:13-43`) | `2` |
| `bin/mp-status` | Bounds Check | `--stale-after SECONDS` must be strictly positive (`seconds.positive?`); `--check` exits nonzero when web health or stale work needs attention (`bin/mp-status:27-35`) | `1` / `2` |
| `bin/mp-analyze` | Enumerated Profile | Only recognized verification profiles accepted; unknown profile fails (`bin/mp-analyze:35,61`) | `64` (`EX_USAGE`) |
| `bin/mp-episode-render-review` | Strict AND + Payload Cap | Requires `--bundle-id ID`, `--bundle-sha256 /^[a-f0-9]{64}$/`, and `--confirm`; STDIN JSON capped at `MAX_REVIEW_BYTES` (`bin/mp-episode-render-review:13-48`) | `2` |
| `bin/mp-episode-auto-render-review` | Strict AND | Requires empty `ARGV`, string `--bundle-id`, and 64-hex `--bundle-sha256` (`bin/mp-episode-auto-render-review:12-35`) | `2` |
| `bin/mp-episode-handoff` | Strict AND | Requires `--bundle-id`, 64-hex `--bundle-sha256`, and `--article-slug` (`bin/mp-episode-handoff:12-35`) | `2` |
| `bin/mp-episode-narrate` | Payload Cap | Requires empty `ARGV`; STDIN capped at `EpisodeNarrationBundleService::MAX_PLAN_BYTES` (`bin/mp-episode-narrate:12-41`) | `2` |
| `bin/mp-episode-pair-check` | Payload Cap | Requires empty `ARGV`; STDIN capped at `MAX_INPUT_BYTES`; `--confirm` required for quota-bearing YouTube lookups (`bin/mp-episode-pair-check:13-37`) | `2` |
| `bin/mp-youtube` | Conditional Guard | `--clear` prompts interactively unless `--force` is supplied (`bin/mp-youtube:48-51`) | `0` / `1` |
| `bin/mp-capabilities` | Enumerated Section | `--section NAME` validated against `VALID_SECTIONS` (`bin/mp-capabilities:26-29`) | `1` |

## Exit Codes, Stream Contracts, and Signal Traps

- **STDOUT vs. STDERR:** Machine-readable payloads (`--json`, `--tsv`, `--compact`, MCP stdio JSON-RPC) write exclusively to `STDOUT`; diagnostics, `OptionParser` errors, and lint failures write to `STDERR`.
- **Exit Codes:** `0` (`EX_OK`), `1` (runtime/lint/subcommand failure), `2` (`OptionParser` / validation / payload cap violation), `64` (`EX_USAGE` in `bin/mp-analyze`), `78` (`EX_CONFIG` in `launchd` plist when Keychain token is absent).
- **Signal Traps:** `bin/mp-drive:149` traps `SIGINT` (`trap("INT")`) during local OAuth callback server wait to close sockets cleanly and exit `1`.

## Rake Tasks (`lib/tasks/`)

| Task | File | Environment Variable Overrides & Defaults |
| :--- | :--- | :--- |
| `pipeline:partition_backfill` | `lib/tasks/partition_backfill.rake:3-48` | None (uses `PipelineConfigService.intake_roots`) |
| `youtube:sync_site_metadata` | `lib/tasks/youtube_site_sync.rake:3-21` | `DRY_RUN=1` (default dry-run; `0` applies), `PUSH_YOUTUBE=0`, `INCLUDE_RECORDING_DETAILS=0`, `BATCH_LIMIT=nil` |

## Mandoc Manual Page Parity Audit

- `docs/man/mp.1`: Fixed `new sentence, new line` warning on line `209`; now passes `mandoc -Tlint docs/man/mp.1` with `0` warnings.
- `man/man1/mp.1`: Passes `mandoc -Tlint man/man1/mp.1` with `0` warnings (enforced by Gate 9 in `bin/mp-lint:81`).
- `man/man1/mp-languages.1`, `mp-pechakucha-pull.1`, `mp-playlists.1`, `mp-quota.1`, `mp-supersede.1`: Have minor style/sentence-break warnings under `mandoc -Tlint` (documented for cleanup).

## Complete CLI Flag, Env, Exit, and Validation Inventory (`bin/`)

```text
=== bin/just3ws-media-pipeline-swiftbar (280L, #!/usr/bin/env ruby) ===
  FLAGS (0):
  EXITS: L21: exit 0 | L78: exit 0
=== bin/mcp_server.rb (27L, #!/usr/bin/env ruby) ===
  FLAGS (0):
  EXITS: L13: exit 0
=== bin/mp (140L, #!/usr/bin/env bash) ===
  FLAGS (0):
  ENVS: L9: BIN_DIR
  EXITS: L102: exit 0 | L108: exit 0 | L112: exit 0 | L137: exit 1
=== bin/mp-analyze (63L, #!/usr/bin/env bash) ===
  FLAGS (0):
  ENVS: L10: 1
  EXITS: L35: exit 64 | L61: exit 64
=== bin/mp-assets (93L, #!/usr/bin/env ruby) ===
  FLAGS (7): L22: opts.on("-t", "--tsv", "Output clean Tab-Separated Values (default)") { options[:format] = :tsv } | L23: opts.on("-j", "--json", "Output structured JSON payload") { options[:format] = :json } | L24: opts.on("-s", "--status STATUS", "Filter by asset status (pending, processing, blocked, failed, processed)") do |s| | L27: opts.on("--target SLUG", "Filter by media target series slug") { |slug| options[:target] = slug } | L28: opts.on("-q", "--search QUERY", "Search by title or filename") { |q| options[:search] = q } | L29: opts.on("-l", "--limit N", Integer, "Limit number of results (default 50)") { |n| options[:limit] = n } | L30: opts.on("-h", "--help", "Show this help message") do
  EXITS: L32: exit 0 | L71: exit 0
=== bin/mp-backup (55L, #!/usr/bin/env ruby) ===
  FLAGS (3): L20: opts.on("-l", "--list", "List existing timestamped database backups") { options[:action] = :list } | L21: opts.on("-d", "--database NAME", "Environment label or explicit database name") { |n| options[:database] = n } | L22: opts.on("-h", "--help", "Show this help message") do
  ENVS: L12: RAILS_ENV
  EXITS: L24: exit 0
=== bin/mp-blockages (44L, #!/usr/bin/env ruby) ===
  FLAGS (4): L13: opts.on("--ids IDS", "Limit report to comma-separated asset IDs") do |value| | L17: opts.on("--target SLUG", "Limit report to one media target") { |value| options[:target_slug] = value } | L18: opts.on("--json", "Output structured JSON") { options[:json] = true } | L19: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 }
  EXITS: L19: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L43: exit 2
  RULES: L15: raise OptionParser::InvalidArgument, "IDs must be positive integers." unless options[:asset_ids].all? { |id| id.match?(/\A[1-9]\d*\z/) } | L24: raise OptionParser::InvalidArgument, "Unexpected arguments: #{ARGV.join(" ")}" unless ARGV.empty?
=== bin/mp-capabilities (122L, #!/usr/bin/env ruby) ===
  FLAGS (4): L25: opts.on("-j", "--json", "Output machine-readable JSON manifest") { options[:json] = true } | L26: opts.on("-s", "--section NAME", "Show only one section (#{VALID_SECTIONS.join(', ')})") do |sec| | L33: opts.on("--check", "Verify that all advertised CLI and MCP discovery artifacts exist") { options[:check] = true } | L34: opts.on("-h", "--help", "Show this help message") do
  EXITS: L29: exit 1 | L36: exit 0 | L44: exit 1 | L92: exit 0 | L97: exit 0
=== bin/mp-clip-montage (199L, #!/usr/bin/env ruby) ===
  FLAGS (18): L47: opts.on("-t", "--target SLUG", "Restrict catalog search to a single target series slug") { |v| options[:target] = v } | L48: opts.on("-a", "--archive", "Search the just3ws UGtastic/Coderwall transcript archive YAML files") { options[:archive] = true } | L49: opts.on("--all", "Search both PostgreSQL catalog VTTs and the just3ws transcript archive") { options[:all] = true } | L50: opts.on("-n", "--limit N", Integer, "Maximum matching items per source (default: 15)") { |v| options[:limit] = v } | L51: opts.on("-j", "--json", "Output JSON") { options[:json] = true } | L52: opts.on("-h", "--help", "Show help") { puts opts; exit 0 } | L99: opts.on("-t", "--target SLUG", "Target series slug (default: ramblin-amblin)") { |v| options[:target] = v } | L100: opts.on("-s", "--seed SEED", "Deterministic seed for candidate draw") { |v| options[:seed] = v } | L101: opts.on("-n", "--sample N", Integer, "Number of candidate VTT assets to draw (default: 8)") { |v| options[:sample] = v } | L102: opts.on("--enqueue", "Write validated manifests directly into storage/clip_montages/queue/") { options[:enqueue] = true } | L103: opts.on("-j", "--json", "Output JSON") { options[:json] = true } | L104: opts.on("-h", "--help", "Show help") { puts opts; exit 0 }
  EXITS: L37: exit 0 | L52: opts.on("-h", "--help", "Show help") { puts opts; exit 0 } | L58: exit 1 | L104: opts.on("-h", "--help", "Show help") { puts opts; exit 0 } | L132: opts.on("-h", "--help", "Show help") { puts opts; exit 0 } | L138: exit 1
=== bin/mp-corrupt (10L, #!/usr/bin/env bash) ===
  FLAGS (1): L7: --raw) cat "$LEDGER" 2>/dev/null; exit 0 ;;
  ENVS: L5: 1
  EXITS: L6: -h|--help) echo "Usage: mp corrupt [--raw]   List quarantined intake files from $LEDGER"; exit 0 ;; | L7: --raw) cat "$LEDGER" 2>/dev/null; exit 0 ;; | L9: [[ -s "$LEDGER" ]] || { echo "No corrupt intake files recorded."; exit 0; }
=== bin/mp-datalake (150L, #!/usr/bin/env ruby) ===
  FLAGS (8): L36: opts.on("-j", "--json", "Output machine-readable JSON") { options[:json] = true } | L37: opts.on("-t", "--target SLUG", "Filter by series target slug") { |v| options[:target] = v } | L38: opts.on("-l", "--limit N", Integer, "Maximum rows to return (default: 25)") { |v| options[:limit] = v } | L39: opts.on("--min-reserve N", Integer, "Minimum quota reserve required before syncing (default: 100)") { |v| options[:min_reserve] = v } | L40: opts.on("--force", "Bypass quota reserve check during sync") { options[:force] = true } | L41: opts.on("--no-captions", "Model publish plan without 400-unit caption uploads") { options[:include_captions] = false } | L42: opts.on("-o", "--output PATH", "Write export JSON to a file instead of stdout") { |v| options[:output] = v } | L43: opts.on("-h", "--help", "Show this help message") do
  EXITS: L45: exit 0 | L53: exit 1 | L59: exit 1 | L97: exit 0 | L102: exit 0
=== bin/mp-devtools (130L, #!/usr/bin/env bash) ===
  FLAGS (0):
  ENVS: L5: MEDIA_PIPELINE_PUBLIC_URL | L42: 1 | L57: 1 | L107: 1 | L115: 1 | L118: 1
  EXITS: L37: exit 1 | L49: exit 1 | L128: exit 1
=== bin/mp-diagrams (111L, #!/usr/bin/env ruby) ===
  FLAGS (5): L48: opts.on("--out PATH") { |v| options[:out] = v } | L49: opts.on("--format FORMAT") { |v| options[:format] = v.downcase } | L50: opts.on("--target SLUG") { |v| options[:target] = v } | L51: opts.on("--limit N", Integer) { |v| options[:limit] = v } | L52: opts.on("--no-compile") { options[:compile_svg] = false }
  EXITS: L35: exit 0 | L66: exit 1 if failed.any? | L75: exit 1 | L85: exit 1 | L110: exit 1
=== bin/mp-drive (197L, #!/usr/bin/env ruby) ===
  FLAGS (8): L50: opts.on("--adopt-strays") { options[:adopt_strays] = true } | L51: opts.on("--all-queues") { options[:all_queues] = true } | L52: opts.on("-n", "--dry-run") { options[:dry_run] = true } | L53: opts.on("--code CODE", String) { |c| options[:code] = c } | L54: opts.on("--port PORT", Integer) { |p| options[:port] = p } | L55: opts.on("--no-browser") { options[:no_browser] = true } | L56: opts.on("--no-poll") { options[:poll] = false } | L57: opts.on("--json") { options[:json] = true }
  EXITS: L46: exit 0 | L130: exit 0 | L142: exit 0 | L149: trap("INT") { servers.each { |s| s.close rescue nil }; exit 1 } | L180: exit 1 | L196: exit 1
  TRAPS: L149: trap("INT") { servers.each { |s| s.close rescue nil }; exit 1 }
=== bin/mp-duplicates (50L, #!/usr/bin/env ruby) ===
  FLAGS (7): L13: opts.on("--ids IDS", "One asset to find candidates for, or exactly two comma-separated IDs to compare") do |value| | L17: opts.on("--target SLUG", "Limit automatic candidate discovery to one target") { |value| options[:target_slug] = value } | L18: opts.on("--level LEVEL", %w[catalog stored filesystem media hash], "Evidence tier: catalog, stored, filesystem, media, or hash (default: catalog)") { |value| options[:level] = value } | L19: opts.on("--max-bytes N", Integer, "Required read budget for hash tier; hashes only two explicit local assets") { |value| options[:max_bytes] = value } | L20: opts.on("--force-hash", "Override high-confidence hash gate; still refuses non-local sources") { options[:force_hash] = true } | L21: opts.on("--json", "Output deterministic evidence as JSON") { options[:json] = true } | L22: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 }
  EXITS: L22: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L49: exit 2
  RULES: L15: raise OptionParser::InvalidArgument, "IDs must be positive integers." unless options[:asset_ids].all? { |id| id.match?(/\A[1-9]\d*\z/) } | L27: raise OptionParser::InvalidArgument, "Unexpected arguments: #{ARGV.join(" ")}" unless ARGV.empty?
=== bin/mp-episode-artifact-screen (34L, #!/usr/bin/env ruby) ===
  FLAGS (0):
  EXITS: L12: exit 0
=== bin/mp-episode-auto-render-review (36L, #!/usr/bin/env ruby) ===
  FLAGS (4): L12: opts.on("--bundle-id ID", "Rendered bundle ID") { |value| options[:bundle_id] = value } | L13: opts.on("--bundle-sha256 SHA256", "Exact rendered bundle hash") { |value| options[:bundle_sha256] = value } | L14: opts.on("--scanner-path PATH", "Configured local public-surface scanner") { |value| options[:scanner_path] = value } | L15: opts.on("-h", "--help", "Show this help") do
  EXITS: L17: exit 0 | L35: exit 2
  RULES: L23: unless ARGV.empty? && options[:bundle_id].is_a?(String) && options[:bundle_sha256].to_s.match?(/\A[a-f0-9]{64}\z/) | L24: raise OptionParser::InvalidArgument, "invalid_options"
=== bin/mp-episode-catalog-refresh (164L, #!/usr/bin/env ruby) ===
  FLAGS (0):
  EXITS: L17: MAX_INDEX_BYTES = 20_000_000 | L36: raise EpisodeCatalogRefreshError, "source_index_too_large" if response.body.to_s.bytesize > MAX_INDEX_BYTES | L126: exit 0 | L157: exit 1 | L160: exit 1 | L163: exit 1
  RULES: L84: next repository unless repository["private"] == false && repository["visibility"] == "public" | L88: next repository unless full_name.match?(/\Ajust3ws\/[A-Za-z0-9_.-]+\z/) && branch.match?(/\A[A-Za-z0-9_.\/-]+\z/) | L103: next repository unless sha.is_a?(String) && sha.match?(/\A[0-9a-f]{40}\z/) | L144: unless install_catalog(result.catalog, expected_snapshot_id: prior && prior["snapshot_id"])
=== bin/mp-episode-handoff (36L, #!/usr/bin/env ruby) ===
  FLAGS (4): L12: opts.on("--bundle-id ID", "Automated-review-cleared render bundle") { |value| options[:bundle_id] = value } | L13: opts.on("--bundle-sha256 SHA256", "Exact render bundle hash") { |value| options[:bundle_sha256] = value } | L14: opts.on("--article-slug SLUG", "Canonical paired article slug") { |value| options[:article_slug] = value } | L15: opts.on("-h", "--help", "Show this help") do
  EXITS: L17: exit 0 | L35: exit 2
  RULES: L23: unless ARGV.empty? && options[:bundle_id].is_a?(String) && | L25: raise OptionParser::InvalidArgument, "invalid_options"
=== bin/mp-episode-narrate (42L, #!/usr/bin/env ruby) ===
  FLAGS (2): L12: opts.on("--scanner-path PATH", "Configured local public-surface scanner") { |value| options[:scanner_path] = value } | L13: opts.on("-h", "--help", "Show this help") do
  EXITS: L15: exit 0 | L38: exit 2 | L41: exit 2
  RULES: L21: raise OptionParser::InvalidArgument, "unexpected_arguments" unless ARGV.empty? | L24: raise OptionParser::InvalidArgument, "narration_plan_too_large" if plan_json.bytesize > EpisodeNarrationBundleService::MAX_PLAN_BYTES
=== bin/mp-episode-package-validate (45L, #!/usr/bin/env ruby) ===
  FLAGS (0):
  EXITS: L24: exit 0
=== bin/mp-episode-pair-check (38L, #!/usr/bin/env ruby) ===
  FLAGS (2): L13: opts.on("--confirm", "Confirm quota-bearing read-only YouTube lookups") { confirmed = true } | L14: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 }
  EXITS: L14: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L34: exit 2 | L37: exit 2
  RULES: L19: raise OptionParser::InvalidArgument, "invalid_options" unless ARGV.empty? | L21: raise OptionParser::InvalidArgument, "input_too_large" if raw.bytesize > MAX_INPUT_BYTES | L25: raise OptionParser::InvalidArgument, "invalid_preflight_input" unless errors.empty?
=== bin/mp-episode-pd-vault (95L, #!/usr/bin/env ruby) ===
  FLAGS (16): L18: opts.on("--kind KIND", "Filter by image or audio") { |v| options[:kind] = v } | L19: opts.on("--tag TAG", "Filter by tag") { |v| options[:tag] = v } | L25: opts.on("--file PATH", "Local file path") { |v| options[:file] = v } | L26: opts.on("--id ID", "Asset ID (lowercase, digits, hyphens)") { |v| options[:id] = v } | L27: opts.on("--kind KIND", "image or audio") { |v| options[:kind] = v } | L28: opts.on("--license LICENSE", "CC0-1.0, PD-USGov, PD-Old, or PD-Mark") { |v| options[:license] = v } | L29: opts.on("--source-url URL", "Canonical public domain source URL") { |v| options[:source_url] = v } | L30: opts.on("--title TITLE", "Short title") { |v| options[:title] = v } | L31: opts.on("--tags TAGS", "Comma-separated tags") { |v| options[:tags] = v.split(",") } | L48: opts.on("--url URL", "Direct HTTPS media URL from an allowlisted PD host") { |v| options[:url] = v } | L49: opts.on("--id ID", "Asset ID") { |v| options[:id] = v } | L50: opts.on("--kind KIND", "image or audio") { |v| options[:kind] = v }
  EXITS: L60: exit 1 | L70: exit 1 | L74: exit 1 | L94: exit 1
  RULES: L58: unless uri.is_a?(URI::HTTPS) && EpisodePublicDomainVault::ALLOWED_FETCH_HOSTS.include?(uri.host)
=== bin/mp-episode-prewarm (18L, #!/usr/bin/env ruby) ===
  FLAGS (1): L11: opts.on("--limit N", Integer, "Maximum unreviewed approved public articles to prewarm (1..20)") do |value|
=== bin/mp-episode-render (47L, #!/usr/bin/env ruby) ===
  FLAGS (4): L13: opts.on("--package-id ID", "Approved episode package ID") { |value| options[:package_id] = value } | L14: opts.on("--package-sha256 SHA256", "Exact approved package hash") { |value| options[:package_sha256] = value } | L15: opts.on("--scanner-path PATH", "Configured local public-surface scanner") { |value| options[:scanner_path] = value } | L16: opts.on("-h", "--help", "Show this help") do
  EXITS: L18: exit 0 | L43: exit 2 | L46: exit 2
  RULES: L24: unless ARGV.empty? && options[:package_id].is_a?(String) && options[:package_sha256].to_s.match?(/\A[a-f0-9]{64}\z/) | L25: raise OptionParser::InvalidArgument, "invalid_options" | L29: raise OptionParser::InvalidArgument, "render_plan_too_large" if plan_json.bytesize > MAX_PLAN_BYTES
=== bin/mp-episode-render-review (49L, #!/usr/bin/env ruby) ===
  FLAGS (4): L13: opts.on("--bundle-id ID", "Rendered bundle ID") { |value| options[:bundle_id] = value } | L14: opts.on("--bundle-sha256 SHA256", "Exact bundle hash") { |value| options[:bundle_sha256] = value } | L15: opts.on("--confirm", "Confirm this human review decision") { options[:confirmed] = true } | L16: opts.on("-h", "--help", "Show this help") do
  EXITS: L18: exit 0 | L45: exit 2 | L48: exit 2
  RULES: L24: unless ARGV.empty? && options[:bundle_id].is_a?(String) && options[:bundle_sha256].to_s.match?(/\A[a-f0-9]{64}\z/) | L25: raise OptionParser::InvalidArgument, "invalid_options" | L29: raise OptionParser::InvalidArgument, "review_too_large" if review_json.bytesize > MAX_REVIEW_BYTES | L32: unless review.is_a?(Hash) && review.keys.sort == %w[decision checklist hold_code].sort | L33: raise OptionParser::InvalidArgument, "invalid_review"
=== bin/mp-errors (101L, #!/usr/bin/env ruby) ===
  FLAGS (9): L19: opts.on("--unresolved", "Show unresolved errors (default)") { options[:status] = "unresolved" } | L20: opts.on("--resolved", "Show resolved errors") { options[:status] = "resolved" } | L21: opts.on("--all", "Show all errors") { options[:status] = "all" } | L22: opts.on("--since HOURS", Float, "Filter errors seen in the last N hours") { |h| options[:since_hours] = h } | L23: opts.on("--run-id RUN_ID", String, "Filter errors linked to a Panoramic View run_id") { |id| options[:run_id] = id } | L24: opts.on("--limit N", Integer, "Maximum rows to display (default: 25)") { |n| options[:limit] = n } | L25: opts.on("--resolve ID", Integer, "Mark error ID as resolved") { |id| options[:resolve_id] = id } | L26: opts.on("--json", "Emit structured JSON for AI agent diagnostics") { options[:json] = true } | L27: opts.on("-h", "--help", "Show this help") do
  EXITS: L29: exit 0 | L41: exit 0
=== bin/mp-export (139L, #!/usr/bin/env ruby) ===
  FLAGS (5): L47: opts.on("--format FORMAT") { |v| options[:format] = v.downcase } | L48: opts.on("--out PATH") { |v| options[:out] = v } | L49: opts.on("--target SLUG") { |v| options[:target] = v } | L50: opts.on("--title TITLE") { |v| options[:title] = v } | L51: opts.on("--limit N", Integer) { |v| options[:limit] = v }
  EXITS: L34: exit 0 | L61: exit 1 | L78: exit 1 | L85: exit 1 | L108: exit 1 | L116: exit 1
=== bin/mp-fmt (36L, #!/usr/bin/env bash) ===
  FLAGS (0):
  ENVS: L10: 1
  EXITS: L17: exit 0
=== bin/mp-inquire (420L, #!/usr/bin/env ruby) ===
  FLAGS (18): L64: opts.on("-j", "--json", "Output machine-readable JSON") { options[:json] = true } | L65: opts.on("-s", "--status STATUS", "Filter videos by lifecycle status") { |v| options[:status] = v } | L66: opts.on("-t", "--target SLUG", "Filter by series target slug") { |v| options[:target] = v } | L67: opts.on("-q", "--query TEXT", "Filter videos by title, filename, description, or video ID") { |v| options[:query] = v } | L68: opts.on("--video-id ID", "Filter videos by exact YouTube video ID") { |v| options[:video_id] = v } | L69: opts.on("--published", "Filter to videos already published to YouTube (has video_id)") { options[:published] = true } | L70: opts.on("--unpublished", "Filter to assets without a YouTube video_id") { options[:published] = false } | L71: opts.on("--latest-per-episode", "Keep only the newest matching asset per canonical episode_key") { options[:latest_per_episode] = true } | L72: opts.on("-l", "--limit N", Integer, "Maximum results to return") { |v| options[:limit] = v } | L73: opts.on("--days N", Integer, "Days of YouTube telemetry history (default: 7)") { |v| options[:days] = v } | L74: opts.on("--requests N", Integer, "Recent YouTube API requests to include (default: 20)") { |v| options[:requests_limit] = v } | L75: opts.on("--operation OP", "Filter YouTube API requests by operation") { |v| options[:operation] = v }
  EXITS: L83: exit 0 | L92: exit 1 | L98: exit 0 | L103: exit 1 | L110: exit 0 | L301: exit 1
=== bin/mp-inventory (398L, #!/usr/bin/env ruby) ===
  FLAGS (19): L29: opts.on("-t", "--tsv", "Output clean Tab-Separated Values (TSV)") { options[:format] = :tsv } | L30: opts.on("-c", "--csv", "Output as CSV format") { options[:format] = :csv } | L31: opts.on("-j", "--json", "Output as JSON format") { options[:format] = :json } | L32: opts.on("--table", "Output as human-readable table (default)") { options[:format] = :table } | L33: opts.on("-s", "--status STATUS", "Filter by status (processed, pending, staged, processing, failed, blocked)") do |s| | L36: opts.on("--target SLUG", "Filter by series slug (ramblin-amblin, the-sound-above, etc)") do |slug| | L39: opts.on("-q", "--search QUERY", "Filter by filename or title substring") do |q| | L42: opts.on("-o", "--out FILE", "Save output directly to a file (.tsv, .csv, .json)") do |f| | L48: opts.on("-h", "--help", "Show this help message") do | L118: opts.on("-t", "--tsv", "Output audit results as clean TSV (Tab-Separated Values)") { options[:format] = :tsv } | L119: opts.on("-c", "--csv", "Output audit results as CSV") { options[:format] = :csv } | L120: opts.on("-j", "--json", "Output audit results as JSON") { options[:format] = :json }
  EXITS: L50: exit 0 | L133: exit 0 | L141: exit 1 | L153: exit 0 | L164: exit 0 | L173: exit 0
  RULES: L138: unless source_dir && (File.directory?(source_dir) || File.file?(source_dir)) | L278: unless target_arg && !target_arg.strip.empty? | L298: unless file_to_check && File.exist?(file_to_check) | L315: unless file_to_check && File.exist?(file_to_check)
=== bin/mp-languages (79L, #!/usr/bin/env ruby) ===
  FLAGS (4): L12: opts.on("--apply", "Update YouTube; without this flag, only show the plan") { apply = true } | L13: opts.on("--limit N", Integer, "Maximum number of video updates") { |value| limit = value } | L14: opts.on("--reserve-units N", Integer, "Quota units to keep available (default: one publish) ") { |value| reserve = value } | L15: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 }
  EXITS: L15: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L51: exit 0
=== bin/mp-lint (116L, #!/usr/bin/env bash) ===
  FLAGS (0):
  ENVS: L9: 1
  EXITS: L16: exit 0 | L30: exit 1 | L38: exit 1 | L48: exit 1 | L79: exit 1 | L92: exit 1
=== bin/mp-live (213L, #!/usr/bin/env ruby) ===
  FLAGS (16): L34: opts.on("--status STATUS", "Broadcast status filter (default: upcoming)") { |v| opts_h[:status] = v } | L35: opts.on("--json", "Emit JSON output") { opts_h[:json] = true } | L36: opts.on("-h", "--help", "Show help") { puts opts; exit 0 } | L83: opts.on("--title TITLE", "Broadcast title (required)") { |v| opts_h[:title] = v } | L84: opts.on("--description DESC", "Broadcast description") { |v| opts_h[:description] = v } | L85: opts.on("--privacy PRIVACY", %w[public unlisted private], "Privacy status: public, unlisted, private (default: unlisted)") { |v| opts_h[:privacy] = v } | L86: opts.on("--playlist ID", "Optional YouTube playlist ID to add the broadcast to") { |v| opts_h[:playlist] = v } | L87: opts.on("--stream-id ID", "Optional liveStream ID to bind (defaults to first channel stream)") { |v| opts_h[:stream_id] = v } | L88: opts.on("--latency MODE", %w[normal low ultraLow], "Latency preference: normal, low, ultraLow (default: low)") { |v| opts_h[:latency] = v } | L89: opts.on("--start-in-minutes N", Integer, "Scheduled start offset in minutes from now (default: 2)") { |v| opts_h[:start_in_minutes] = v } | L90: opts.on("--[no-]auto-start", "Enable or disable YouTube auto-start when OBS connects (default: true)") { |v| opts_h[:auto_start] = v } | L91: opts.on("--[no-]auto-stop", "Enable or disable YouTube auto-stop when OBS disconnects (default: true)") { |v| opts_h[:auto_stop] = v }
  EXITS: L24: exit 0 | L36: opts.on("-h", "--help", "Show help") { puts opts; exit 0 } | L95: opts.on("-h", "--help", "Show help") { puts opts; exit 0 } | L100: exit 1 | L137: exit 0 | L212: exit 1
=== bin/mp-metadata (222L, #!/usr/bin/env ruby) ===
  FLAGS (7): L74: opts.on("-t", "--title TITLE", "Set video title") { |t| options[:title] = t } | L75: opts.on("-d", "--description DESC", "Set video description") { |d| options[:description] = d } | L76: opts.on("--tags TAGS", "Set comma-separated tags") { |t| options[:tags] = t.split(",").map(&:strip).reject(&:blank?) } | L77: opts.on("-p", "--privacy PRIVACY", "Set privacy (public, unlisted, private)") { |p| options[:privacy] = p } | L78: opts.on("--evergreen", "Pin video as evergreen (permanently public in series playlist)") do | L82: opts.on("--no-evergreen", "Unpin video from evergreen status") { options[:evergreen] = false } | L83: opts.on("--push", "Immediately push updates to YouTube without re-uploading") { options[:push] = true }
  ENVS: L175: EDITOR
  EXITS: L23: exit 1 | L33: exit 1 | L66: exit 1 | L89: exit 1 | L118: exit 1 | L124: exit 1
=== bin/mp-panoramic (41L, #!/usr/bin/env bash) ===
  FLAGS (0):
  ENVS: L5: 1
  EXITS: L34: exit 0
=== bin/mp-pechakucha-pull (161L, #!/usr/bin/env ruby) ===
  FLAGS (6): L26: opts.on("--out PATH", "Output MP4 file path") { |v| options[:out] = v } | L27: opts.on("--stage TARGET", "Stage MP4 + sidecar YAML into media-pipeline target (e.g. the-sound-above)") { |v| options[:stage] = v } | L28: opts.on("--vtt PATH", "Optional WebVTT caption file to copy alongside the MP4") { |v| options[:vtt] = v } | L29: opts.on("--dry-run", "Fetch metadata and verify media URL without downloading") { options[:dry_run] = true } | L30: opts.on("--json", "Output metadata as JSON") { options[:json] = true } | L31: opts.on("-h", "--help", "Show this help") do
  ENVS: L12: PECHAKUCHA_API_KEY
  EXITS: L33: exit 0 | L41: exit 1 | L128: exit 0
=== bin/mp-playlists (138L, #!/usr/bin/env ruby) ===
  FLAGS (13): L19: opts.on("--apply", "Create missing planned playlists on YouTube (50 units each); dry-run by default") { opts_h[:apply] = true } | L20: opts.on("--json", "Emit JSON result") { opts_h[:json] = true } | L21: opts.on("--config PATH", "Planned playlists YAML (default: #{opts_h[:config]})") { |p| opts_h[:config] = File.expand_path(p) } | L22: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L53: opts.on("--from PLAYLIST", "Source playlist ID") { |v| opts_h[:from] = v } if %w[move remove].include?(action) | L54: opts.on("--to PLAYLIST", "Destination playlist ID") { |v| opts_h[:to] = v } if %w[move add].include?(action) | L55: opts.on("--ids-file PATH", "Read video IDs (one per line, # comments allowed)") { |v| opts_h[:ids_file] = v } | L56: opts.on("--apply", "Change YouTube; without this flag, only show the plan (no API calls)") { opts_h[:apply] = true } | L57: opts.on("--json", "Emit JSON result") { opts_h[:json] = true } | L58: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L101: opts.on("--apply", "Update YouTube; without this flag, only show the plan") { apply = true } | L102: opts.on("--config PATH", "Playlist description YAML (default: #{config_path})") { |path| config_path = File.expand_path(path) }
  EXITS: L22: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L58: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L72: exit 64 | L84: exit 0 | L103: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L138: exit 2 if missing.any?
  RULES: L110: abort "Playlist descriptions must be nonblank strings of at most 5,000 characters" unless descriptions.values.all? { |description| description.is_a?(String) && description.present? && description.length <= 5_000 }
=== bin/mp-query (123L, #!/usr/bin/env ruby) ===
  FLAGS (7): L19: opts.on("-s", "--summary", "Show compact queue summary counts") do | L23: opts.on("-f", "--failed", "Inspect failed assets, error causes, and recovery strategies") do | L27: opts.on("-b", "--blocked", "Inspect blocked assets and editorial/duplicate hold causes") do | L31: opts.on("-w", "--workers", "Inspect background Solid Queue workers and lane subscriptions") do | L35: opts.on("-a", "--all", "Inspect full queue diagnostic report (default)") do | L39: opts.on("-j", "--json", "Output response in machine-readable JSON format") do | L43: opts.on("-h", "--help", "Show this help message") do
  EXITS: L45: exit 0 | L68: exit 0
=== bin/mp-quota (105L, #!/usr/bin/env ruby) ===
  FLAGS (10): L22: opts.on("--uploads N", Integer, "Count of video uploads") { |value| counts["video_upload"] = value } | L23: opts.on("--captions N", Integer, "Count of caption uploads") { |value| counts["captions_upload"] = value } | L24: opts.on("--playlist-inserts N", Integer, "Count of playlist item inserts") { |value| counts["playlist_insert"] = value } | L25: opts.on("--playlist-lookups N", Integer, "Count of playlist membership lookups") { |value| counts["playlist_lookup"] = value } | L26: opts.on("--playlist-updates N", Integer, "Count of playlist metadata updates") { |value| counts["playlist_update"] = value } | L27: opts.on("--video-updates N", Integer, "Count of video metadata updates") { |value| counts["video_update"] = value } | L28: opts.on("--reserve-publishes N", Integer, "Normal publications to reserve (default: 1)") { |value| reserve_publishes = value } | L29: opts.on("--reconcile-ledger", "Rebuild today's ledger from a complete request log (requires reset-window coverage)") { reconcile_ledger = true } | L30: opts.on("--json", "Print the estimate as JSON") { as_json = true } | L31: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 }
  EXITS: L31: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 }
  RULES: L29: opts.on("--reconcile-ledger", "Rebuild today's ledger from a complete request log (requires reset-window coverage)") { reconcile_ledger = true }
=== bin/mp-reconcile (124L, #!/usr/bin/env ruby) ===
  FLAGS (6): L16: opts.on("--video-id ID", "Attach a verified video; finish requested cancellation or queue publication completion") { |value| upload_options[:video_id] = value } | L17: opts.on("--confirm-no-video", "Assert no remote video exists; retry publication or finish requested cancellation") { upload_options[:confirm_no_video] = true } | L18: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L65: opts.on("--youtube", "Read YouTube videos and configured playlists (consumes API quota)") { options[:youtube] = true } | L66: opts.on("--json", "Output machine-readable JSON") { options[:json] = true } | L67: opts.on("-h", "--help", "Show this help message") do
  EXITS: L18: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L24: exit 2 | L49: exit 1 | L51: exit 0 | L69: exit 0 | L80: exit 0
=== bin/mp-recover (84L, #!/usr/bin/env ruby) ===
  FLAGS (4): L44: opts.on("--verify", "Run ffprobe after confirming the source is local") { options[:verify] = true } | L45: opts.on("--md5 HEX", "Compare a supplied expected MD5 checksum") do |md5| | L50: opts.on("--json", "Output machine-readable JSON") { options[:json] = true } | L51: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 }
  EXITS: L23: exit 0 | L51: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L57: exit 2
  RULES: L46: raise OptionParser::InvalidArgument, "MD5 must contain 32 hexadecimal characters" unless md5.match?(/\A[0-9a-fA-F]{32}\z/)
=== bin/mp-report (222L, #!/usr/bin/env ruby) ===
  FLAGS (12): L29: opts.on("-t", "--timeline [LIMIT]", Integer, "Show historical timeline of reports (default: 14)") do |lim| | L34: opts.on("-d", "--date DATE", String, "Show report for specific date (YYYY-MM-DD)") do |d| | L39: opts.on("-g", "--generate [DATE]", String, "Generate or refresh report for date (defaults to today)") do |d| | L44: opts.on("-b", "--backfill [DAYS]", Integer, "Backfill reports for the past N days (default: 7)") do |days| | L49: opts.on("--since-last", "Generate an on-demand report since the last persisted report") do | L53: opts.on("--from TIME", String, "Custom window start timestamp (ISO8601 or YYYY-MM-DD HH:MM)") do |val| | L58: opts.on("--to TIME", String, "Custom window end timestamp (defaults to now)") do |val| | L62: opts.on("--catch-up", "Ensure current cycle daily report exists (catch up if missed)") do | L66: opts.on("-c", "--compare IDS", String, "Compare 2+ reports by comma-separated IDs or dates (e.g. 2026-11-16,2026-11-17)") do |val| | L71: opts.on("--stats", "Fetch live YouTube video stats (1 quota unit per 50 videos) when generating") do | L75: opts.on("-j", "--json", "Output in JSON format") do | L79: opts.on("-h", "--help", "Show this help message") do
  EXITS: L81: exit 0
  RULES: L181: abort("Invalid --from/--to timestamps") unless started_at && ended_at && started_at < ended_at
=== bin/mp-resume (44L, #!/usr/bin/env ruby) ===
  FLAGS (2): L18: opts.on("-j", "--json", "Output response in machine-readable JSON format") do | L22: opts.on("-h", "--help", "Show this help message") do
  EXITS: L24: exit 0
=== bin/mp-retry (114L, #!/usr/bin/env ruby) ===
  FLAGS (5): L22: opts.on("-a", "--all-failed", "Retry all failed assets using their optimal recovery strategy") do | L26: opts.on("-f", "--force", "Force retry past title or duplicate review holds; cannot bypass editorial publication review") do | L30: opts.on("-s", "--from-scratch", "Discard partial artifacts and re-hydrate/re-process from raw source") do | L34: opts.on("-j", "--json", "Output response in machine-readable JSON format") do | L38: opts.on("-h", "--help", "Show this help message") do
  EXITS: L40: exit 0 | L66: exit 0 | L73: exit 1 | L106: exit 1 | L113: exit 1
  RULES: L70: unless identifier && !identifier.strip.empty?
=== bin/mp-review (100L, #!/usr/bin/env ruby) ===
  FLAGS (13): L13: opts.on("--target SLUG", "Filter list or select a batch target") { |value| options[:target] = value } | L14: opts.on("--apply", "Release the eligible assets in the selected batch") { options[:apply] = true } | L15: opts.on("--decision DECISION", "publish or publish_short") { |value| review[:decision] = value } | L16: opts.on("--quality QUALITY", "complete or short_form") { |value| review[:recording_quality] = value } | L17: opts.on("--consent STATUS", "confirmed or not_applicable") { |value| review[:consent_status] = value } | L18: opts.on("--rights STATUS", "cleared or not_applicable") { |value| review[:rights_status] = value } | L19: opts.on("--sensitive-content STATUS", "cleared") { |value| review[:sensitive_content_status] = value } | L20: opts.on("--metadata-approved", "Attest that the metadata is approved") { review[:metadata_approved] = true } | L21: opts.on("--rationale TEXT", "Record the operator's review or release rationale") { |value| options[:rationale] = value } | L22: opts.on("--mike-said-so", "Execute a timestamped 'Mike said so' operator override") { options[:mike_said_so] = true } | L23: opts.on("--channel CHANNEL", "Override channel (cli or agent, default: cli)") { |value| options[:channel] = value } | L24: opts.on("--scope SCOPE", "Guard scope (all, editorial_review, technical_quality_failure, title_review)") { |value| options[:scope] = value }
  EXITS: L25: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L63: exit 1 | L99: exit 2
  RULES: L34: raise ArgumentError, "Batch requires --target." if command == "batch" && options[:target].to_s.empty? | L37: unless valid_count && args.all? { |id| /\A[1-9]\d*\z/.match?(id) } | L46: unless command == "clear" && review.size == 6 && !options[:rationale].to_s.strip.empty? | L47: raise ArgumentError, "A manual review requires clear, all six review fields, and a rationale."
=== bin/mp-scan (43L, #!/usr/bin/env ruby) ===
  FLAGS (1): L15: opts.on("-h", "--help", "Show this help message") do
  EXITS: L17: exit 0 | L35: exit 0
=== bin/mp-sentiment (307L, #!/usr/bin/env ruby) ===
  FLAGS (9): L24: opts.on("-f", "--flagged", "Show only videos flagged for mindfulness review (frustration/anger)") do | L28: opts.on("-i", "--insights", "Show only videos with high insight scores (pinnable candidates)") do | L32: opts.on("-a", "--all", "Display all transcribed assets with sentiment scores") do | L36: opts.on("-b", "--backfill", "Retroactively run sentiment/insight analysis on existing assets") do | L40: opts.on("--force", "Force re-analysis during backfill even if already analyzed") do | L44: opts.on("-j", "--json", "Output structured JSON") do | L48: opts.on("-t", "--tsv", "Output Tab-Separated Values") do | L52: opts.on("-l", "--limit N", Integer, "Limit number of results (default 50)") do |n| | L56: opts.on("-h", "--help", "Show this help message") do
  EXITS: L58: exit 0 | L81: exit 1 | L95: exit 0 | L172: exit 0 | L213: exit 0 | L255: exit 0
=== bin/mp-service (602L, #!/usr/bin/env bash) ===
  FLAGS (4): L192: -f) | L196: -n) | L200: --tsv) | L204: --errors)
  ENVS: L499: BASH_REMATCH | L500: BASH_REMATCH | L501: BASH_REMATCH | L552: HOME,REPO_DIR | L567: 1
  EXITS: L182: exit 1 | L451: echo "[FAIL] Last launchd exit status: 78 (EX_CONFIG: permission denied, missing file or directory)" | L600: exit 1
=== bin/mp-status (248L, #!/usr/bin/env ruby) ===
  FLAGS (7): L23: opts.on("-c", "--compact", "Output single-line health pulse") { options[:format] = :compact } | L24: opts.on("-j", "--json", "Output pure structured JSON payload") { options[:format] = :json } | L25: opts.on("-t", "--tsv", "Output clean Tab-Separated Values") { options[:format] = :tsv } | L26: opts.on("-q", "--queues", "Display only target queue metrics") { options[:section] = :queues } | L27: opts.on("--stale-after SECONDS", Integer, "Flag in-flight work older than SECONDS (default: 300)") do |seconds| | L32: opts.on("--check", "Exit nonzero if web health or pipeline work needs attention") { options[:check] = true } | L33: opts.on("-h", "--help", "Show this help message") do
  EXITS: L35: exit 0
  RULES: L28: raise OptionParser::InvalidArgument, "must be greater than zero" unless seconds.positive?
=== bin/mp-supersede (87L, #!/usr/bin/env ruby) ===
  FLAGS (4): L55: opts.on("--reason REASON", %w[legacy archived rough_cut]) { |v| options[:reason] = v } | L56: opts.on("--no-prefix") { options[:prefix_title] = false } | L57: opts.on("--keep-playlist") { options[:remove_from_playlist] = false } | L58: opts.on("--archive-playlist ID") { |v| options[:archive_playlist_id] = v }
=== bin/mp-sync (59L, #!/usr/bin/env ruby) ===
  FLAGS (2): L17: opts.on("-v", "--verify", "Validate sync state of catalog assets against remote services") do | L20: opts.on("-h", "--help", "Show this help message") do
  EXITS: L22: exit 0 | L35: exit 0 | L51: exit 0
=== bin/mp-sync-drive (56L, #!/usr/bin/env ruby) ===
  FLAGS (3): L20: opts.on("-l", "--limit N", Integer, "Maximum candidates to stage per target series (default: 1)") do |n| | L24: opts.on("-n", "--dry-run", "Inspect candidates without copying") do | L28: opts.on("-h", "--help", "Show this message") do
  EXITS: L30: exit 0
=== bin/mp-timeline (78L, #!/usr/bin/env ruby) ===
  FLAGS (8): L16: opts.on("--target SLUG", "Filter by series target slug") { |v| options[:target] = v } | L17: opts.on("--from DATE", "Start year or ISO date (e.g. 2015 or 2015-01-01)") { |v| options[:from] = v } | L18: opts.on("--to DATE", "End year or ISO date") { |v| options[:to] = v } | L19: opts.on("--max-distance FLOAT", Float, "Maximum cosine distance (default: 0.48)") { |v| options[:max_distance] = v } | L20: opts.on("--limit N", Integer, "Maximum events (default: 60)") { |v| options[:limit] = v } | L21: opts.on("--overlaps", "Include linear recording overlap audit") { options[:overlaps] = true } | L22: opts.on("--json", "Output JSON") { options[:json] = true } | L23: opts.on("-h", "--help", "Show help") { puts opts; exit 0 }
  EXITS: L23: opts.on("-h", "--help", "Show help") { puts opts; exit 0 } | L32: exit 2 | L47: exit 0 | L77: exit 2
=== bin/mp-titles (213L, #!/usr/bin/env ruby) ===
  FLAGS (5): L19: opts.on("--target SLUG", "Limit to one series target") { |value| options[:target] = value } | L20: opts.on("--apply", "Save generated titles locally and hold weak titles for human review") { options[:apply] = true } | L21: opts.on("--push", "Also update existing YouTube video titles (requires --apply and consumes quota)") { options[:push] = true } | L22: opts.on("--json", "Output machine-readable JSON") { options[:json] = true } | L23: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 }
  EXITS: L14: exit 0 | L23: opts.on("-h", "--help", "Show this help") { puts opts; exit 0 } | L30: exit 2 | L35: exit 2 | L39: exit 2 | L43: exit 2
  RULES: L21: opts.on("--push", "Also update existing YouTube video titles (requires --apply and consumes quota)") { options[:push] = true } | L34: warn "Error: --push requires --apply." | L119: reason: "An earlier title pass already requires human review." }
=== bin/mp-typecheck (17L, #!/usr/bin/env bash) ===
  FLAGS (0):
  ENVS: L5: 1
  EXITS: L9: exit 0
=== bin/mp-ugtastic-recover (201L, #!/usr/bin/env ruby) ===
  FLAGS (2): L62: opts.on("--wave N", Integer, "Filter to recovery wave N (1, 2, or 3)") { |v| options[:wave] = v } | L63: opts.on("--apply", "Copy masters and write sidecars into staged/ queue") { options[:apply] = true }
  EXITS: L200: exit 1
=== bin/mp-verify (62L, #!/usr/bin/env bash) ===
  FLAGS (0):
  ENVS: L9: 1
  EXITS: L14: exit 0 | L36: exit 1 | L43: exit 1
=== bin/mp-verify-proof (80L, #!/usr/bin/env ruby) ===
  FLAGS (0):
  ENVS: L25: Z3_BIN
  EXITS: L22: exit 0 | L33: exit 1 | L40: exit 1 | L47: exit 1 | L66: exit 1 | L75: exit 1
  RULES: L64: unless has_exit && has_error
=== bin/mp-youtube (253L, #!/usr/bin/env ruby) ===
  FLAGS (9): L27: opts.on("-r", "--recent [N]", Integer, "Show the most recent N requests (default: 25)") do |n| | L31: opts.on("-s", "--stats [DAYS]", Integer, "Show usage analytics and optimization insights (default: 7 days)") do |d| | L35: opts.on("-e", "--errors", "Filter to only failed or quota-blocked requests") do | L39: opts.on("-o", "--operation OP", String, "Filter by operation (e.g., upload_video_chunk, get_video, update_video)") do |op| | L42: opts.on("-f", "--tail", "Follow YouTube request logs in real time") do | L45: opts.on("-j", "--json", "Output results in JSON format") do | L48: opts.on("--clear", "Truncate YouTube request log file") do | L51: opts.on("--force", "Bypass confirmation prompt for clear") do | L54: opts.on("-h", "--help", "Show this help message") do
  EXITS: L56: exit 0 | L70: exit 0 | L78: exit 0 | L85: exit 0
```
