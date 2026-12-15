# 01. Environment, Toolchain, and Ingress Audit

This chapter records the audited local execution environment, database engines, reverse-proxy ingress rules, and documentation toolchain for `media-pipeline` as verified on `2026-12-14`.

## Core Runtimes and Compilers

| Component | Version / Status | Source / Location |
| :--- | :--- | :--- |
| Ruby | `4.0.10 (2026-11-19 revision a704b7cd95) +PRISM [arm64-darwin25]` | mise shim (`~/.local/share/mise/shims/ruby`) |
| YJIT / MJIT | `YJIT: false` (default CLI invocation; PRISM parser active) | `ruby -e 'RubyVM::YJIT.enabled?'` |
| Bundler | `4.0.22` | `Gemfile` (`rails ~> 8.1.4`, `puma >= 5.0`) |
| Node.js / npm | `Node v26.15.0` / `npm 11.21.3` | `package.json` (`prettier 3.6.2`, `markmap-cli ^0.18.13`) |
| Yarn / Bun | `Yarn 1.22.22` / `Bun 1.3.10` | Local PATH |
| C / C++ Compiler | `Apple clang version 21.0.0 (clang-2100.4.1.1)` (`arm64-apple-darwin27.0.0`) | Xcode CLT (`clang`, `gcc`) |
| Rust / Cargo | `rustc 1.100.1` / `cargo 1.100.1` | Local PATH (native gem/tool support) |
| Dockerfile | None present in repository root | Local macOS `launchd` deployment (`com.just3ws.media-pipeline.plist`) |

Key native/media runtime notes:

- `config/application.rb:12-18` prepends keg-only `/opt/homebrew/opt/ffmpeg-full/bin` ahead of Homebrew core `ffmpeg`/`ffprobe` on `ENV["PATH"]`.
- `config/application.rb:22-23` initializes `ENV["JUST3WS_PUBLIC_SURFACE_SCANNER"]` via `PipelineConfigService.site_root`.
- `~/Library/LaunchAgents/com.just3ws.media-pipeline.plist` supervises Puma on port `32000` with `RAILS_ENV=development`, `SOLID_QUEUE_IN_PUMA=true`, `OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318`, `OTEL_SERVICE_NAME=media-pipeline`, and `CONTEXT_ENGINE_BEARER_TOKEN` fetched from macOS Keychain at boot (exits `78` if unavailable).

## Database and Storage

| Service | Version / Config | Details |
| :--- | :--- | :--- |
| PostgreSQL | `18.7 (Homebrew)` (`aarch64-apple-darwin27.2.0`) | `127.0.0.1:5432` (`config/database.yml:1-35`) |
| Active PG Extensions | `plpgsql 1.0`, `pg_stat_statements 1.12`, `vector 0.8.7` | Verified via `SELECT extname, extversion FROM pg_extension` |
| Primary Database | `media_pipeline_development` (`pool: 16`) | `config/database.yml:11-13` (`RAILS_MAX_THREADS` default `16`) |
| Queue Database | `media_pipeline_development_queue` (`pool: 16`) | `config/database.yml:14-17`, `config/application.rb:44` |
| PgBouncer | Missing (not installed; ActiveRecord pool used directly) | Pool sized `16` to match Puma `threads 16, 16` (`config/puma.rb:28-29`) |
| Redis | `8.12.2` installed locally (not used by `media-pipeline`) | App uses `solid_cache` and `solid_queue` on PostgreSQL (`Gemfile:29-30`) |
| Memcached | `1.6.47` installed locally (not used by `media-pipeline`) | Verified via `memcached -h` |

## Web Server and Local Ingress

### Hostname Resolution (`/etc/hosts` and RFC 6761)

- `/etc/hosts` defines `127.0.0.1 localhost`, `::1 localhost`, `10.36.1.1 gateway`, `10.36.1.53 bastion`, and `10.36.1.149 lan.wwworkremote.com`.
- macOS resolves `*.localhost` natively to `127.0.0.1` / `::1` (RFC 6761).
- `nginx/1.31.11` (`/opt/homebrew/etc/nginx/nginx.conf:114`) includes `/opt/homebrew/etc/nginx/servers/*`.
- `caddy`, `puma-dev`, and `dnsmasq` are not installed.

### TLS and Nginx Proxy Mapping

Shared TLS parameters (`/opt/homebrew/etc/nginx/ssl_params.conf:1-7`):

- Certificate: `/opt/homebrew/etc/nginx/certs/zdots-local.pem`
- Key: `/opt/homebrew/etc/nginx/certs/zdots-local-key.pem`
- Protocols: `TLSv1.2 TLSv1.3` with `ssl_ciphers HIGH:!aNULL:!MD5;`, `ssl_prefer_server_ciphers on;`, and `ssl_session_cache shared:SSL:10m;`.

`media-pipeline` server block (`/opt/homebrew/etc/nginx/servers/media-pipeline.conf:5-58`):

| Hostnames | Ports | Upstream | Buffering / Upgrade / Timeout Rules |
| :--- | :--- | :--- | :--- |
| `media-pipeline.localhost`, `pipeline.localhost`, `media-pipeline.lan.just3ws.com` | `80` -> `308` -> `443 ssl` | `media_pipeline_backend` (`127.0.0.1:32000`, `keepalive 16`) | `location /`: `proxy_http_version 1.1`, `proxy_read_timeout 1800s`, `proxy_connect_timeout 5s`, `client_max_body_size 500m`, `X-Forwarded-Proto $scheme` |
| Same hostnames (`location /live/`) | `443 ssl` | `http://media_pipeline_backend` | SSE proxy: `proxy_buffering off`, `proxy_cache off`, `chunked_transfer_encoding off`, `Connection ''`, `proxy_read_timeout 86400s`, `proxy_send_timeout 86400s` |
| Same hostnames (`location /cable`) | `443 ssl` | `http://media_pipeline_backend` | WebSocket proxy: `Upgrade $http_upgrade`, `Connection "upgrade"`, `proxy_read_timeout 86400s`, `proxy_send_timeout 86400s` |

Co-hosted Nginx server blocks under `/opt/homebrew/etc/nginx/servers/`:

| Config File | Hostnames | Upstream Binding |
| :--- | :--- | :--- |
| `00-default.conf:17-18` | `_` (default TLS fallback) | Static / default rejection |
| `just3ws.conf:19-41` | `just3ws.localhost`, `www.just3ws.localhost`, `www.lan.just3ws.com` | Local Jekyll / static site |
| `phalanxduel.conf:22-117` | `phalanxduel.localhost`, `play.phalanxduel.localhost`, `admin.phalanxduel.localhost`, `*.lan.phalanxduel.com` | `127.0.0.1:3333`, `4318`, `5080`, `5173`, `3103` (WS Upgrade + unbuffered SSE) |
| `zdots.conf:14-178` | `llama.localhost`, `jaeger.localhost`, `lan.just3ws.com` | `127.0.0.1:11500` (llama), Jaeger backend, `zdots_status_backend` |
| `gemstash.conf:8-30` | `gemstash.localhost` | `127.0.0.1:9292` (`keepalive`, `200m` max body) |
| `hister.conf:11-51` | `hister.localhost`, `www.hister.localhost` | `hister_backend` (WS Upgrade, `600s` read timeout) |
| `nogon.conf:5-51` | `nogon.localhost`, `www.nogon.localhost` | `127.0.0.1:4433` (WS Upgrade, `600s` read timeout) |

## Diagramming and Documentation Toolchain

| Tool | Status | Version / Path | Notes and Fallback |
| :--- | :--- | :--- | :--- |
| `mmdc` (`mermaid-cli`) | Installed | `12.2.0` (`/opt/homebrew/bin/mmdc`) | Uses system Chrome via `-p puppeteer-config.json` (`--no-sandbox`) |
| `d2` | Installed | `v0.11.0` (`/opt/homebrew/bin/d2`) | Native SVG rendering (`d2 src.d2 out.svg`) |
| `dot` (Graphviz) | Installed | `16.1.2` (`/opt/homebrew/bin/dot`) | Native SVG rendering (`dot -Tsvg src.dot -o out.svg`) |
| `rails-erd` (`erd`) | Installed | `2.2.0` (`Gemfile:91`) | Uses `--generator=mermaid --mermaid_style=erdiagram` (`ruby-graphviz` gem not in `Gemfile`) |
| `yard` | Installed | `0.9.45` (`Gemfile:92`) | Generated `public/docs/yard` (`21.71%` documented across 246 files) |
| `rdoc` | Installed | `8.1.0` | Available as fallback (`rdoc --output public/docs/rdoc --all`) |
| `pandoc` | Installed | `3.14` (`/opt/homebrew/bin/pandoc`) | Compiles standalone HTML bundle (`public/docs/system-audit.html`) |
| `mandoc` | Installed | `/usr/bin/mandoc` | Lints (`mandoc -Tlint`) and renders HTML (`mandoc -Thtml`) |
| `typst` | Installed | `0.15.1` (`/opt/homebrew/bin/typst`) | Used by `bin/mp-export` for canonical PDF monographs |
| `plantuml` | Missing | Not installed | Fallback: use `d2` or `mmdc` (`sequenceDiagram` / `classDiagram`) |
| `groff` | Missing | Not installed | Fallback: use `/usr/bin/mandoc -Thtml` or `mandoc -Tutf8` |
