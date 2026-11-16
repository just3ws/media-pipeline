# Media Pipeline Owner's Manual

This is the operator's map for running, maintaining, and moving the media
publication system to another Mac. The pipeline handles original recordings;
use the recovery guidance before deleting or replacing working data.

## At a glance

The Mac runs one user LaunchAgent for the Rails web app and Solid Queue worker.
Nginx provides local HTTPS entrypoints. PostgreSQL stores workflow state. Local
transcription and language-model tools enrich recordings. Google Drive stores
the masters and YouTube receives published videos.

```mermaid
flowchart LR
  Operator[Operator browser]
  DNS[Local DNS: media-pipeline.lan.just3ws.com]
  Nginx[Nginx :80/:443]
  Atlas[System Atlas<br/>lan.just3ws.com]
  App[LaunchAgent com.just3ws.media-pipeline<br/>Puma + Solid Queue :32000]
  DB[PostgreSQL :5432]
  Drive[Google Drive File Provider<br/>cloud identity + local residency]
  Scratch[Local scratch ~/ai/media-pipeline/tmp/staging]
  STT[ztranscribe / whisper.cpp]
  DSP[dehum / ffmpeg / sox]
  LLM[llama-server :11500<br/>llama-embed :11501]
  YouTube[YouTube Data API]
  OTel[OTel Collector :4318]
  O2[OpenObserve :5080]
  Jaeger[Jaeger UI :16686]
  Site[just3ws.github.io<br/>local catalog :443]

  Operator -->|local HTTPS| Nginx
  DNS -->|Mac LAN address| Nginx
  Operator -->|system overview| Atlas
  Atlas -.->|read-only navigation links| Nginx
  Nginx -->|loopback HTTP| App
  App <--> DB
  App <--> Drive
  App --> Scratch
  Scratch --> DSP --> STT --> App
  App --> LLM
  App --> YouTube
  App --> OTel
  OTel --> O2
  OTel --> Jaeger
  App -->|metadata sync| Site
```

## Launchd, services, ports, and URLs

There is **one media-pipeline LaunchAgent**. Puma and Solid Queue run together
inside it (`SOLID_QUEUE_IN_PUMA=true`); the queue worker is not a second
LaunchAgent. Nginx and the local dependencies are separate host services.
The current host snapshot has eight local service endpoints in this topology:
the pipeline, Nginx, PostgreSQL, llama-server, embedding server, OTel Collector,
OpenObserve, and Jaeger. Only the first is owned by this application.

| Component | Supervisor / role | Port or endpoint | Reachability |
|---|---|---:|---|
| Media pipeline | `com.just3ws.media-pipeline` LaunchAgent; Puma and Solid Queue | `127.0.0.1:32000` | Through Nginx or local loopback |
| Nginx | Homebrew LaunchDaemon; TLS proxy | `:80`, `:443` | Local hostnames and configured trusted-LAN host |
| PostgreSQL | `homebrew.mxcl.postgresql@18` | `127.0.0.1:5432` | Loopback only |
| llama-server | `com.zdots.llama-server` | `127.0.0.1:11500` | Loopback only; optional enrichment dependency |
| Embedding server | `com.zdots.llama-embed` | `127.0.0.1:11501` | Loopback only; optional enrichment dependency |
| OpenTelemetry Collector | `com.zdots.otel-collector` | `127.0.0.1:4318` | OTLP/HTTP from local workloads |
| OpenObserve | zdots observability stack | `127.0.0.1:5080` | Local observability UI/API |
| Jaeger | zdots observability stack | `127.0.0.1:16686` | Local trace UI |
| Google Drive | File Provider and Drive API | Cloud provider | Originals keep Drive identity; local residency is separate |
| YouTube | YouTube Data API v3 | HTTPS API | Upload, playlist, caption, and metadata operations |
| Transcription tools | `ztranscribe`, whisper.cpp | Local subprocess | Invoked by enrichment jobs |

Current URL map:

| Host | Purpose |
|---|---|
| `https://media-pipeline.localhost` | Canonical local operations cockpit |
| `https://pipeline.localhost` | Local alias |
| `https://media-pipeline.lan.just3ws.com` | Trusted-LAN cockpit through Nginx; current DNS, TLS, host allowlist, and `/up` check are active |
| `https://lan.just3ws.com` | Trusted-LAN System Atlas for cross-project service health, ports, ownership, and navigation; zdots-owned and separately activated |
| `https://media-pipeline.localhost/jobs` | Solid Queue job console |
| `https://media-pipeline.localhost/graphql` | GraphQL endpoint |
| `https://media-pipeline.localhost/graphiql` | GraphiQL explorer |
| `http://127.0.0.1:32000/up` | Direct app health check |
| `https://www.just3ws.localhost` | Local portfolio/catalog used for site synchronization |
| `https://llama.localhost` | Local inference service surface |
| `https://embed.localhost` | Local embedding service surface |
| `https://o2.localhost` | OpenObserve console |
| `https://jaeger.localhost` | Jaeger trace console |
| `https://gemstash.localhost` | Local RubyGems mirror used for dependency installation |

The operator cockpit includes precise recording locations and transcript
context. Editorial reviews record `local_operator`, not an authenticated user.
Treat the trusted-LAN hostname as sensitive operator access: keep its Nginx
allowlist limited to trusted devices and do not expose it to the public
Internet. The public-site metadata omits coordinates, but uploaded source media
can retain embedded GPS metadata; see the location review policy in
`docs/editorial-policy.md`.

The current app remains loopback-bound. Nginx is the only LAN entrypoint. On a
replacement Mac, point the DNS record at its reserved LAN address, install the
project-owned vhost, then run `nginx-regen-certs` to add the LAN hostname to the
local certificate and validate/reload Nginx. That command requires operator
sudo authentication. Verify the trusted certificate and `/up` endpoint from a
second LAN device before relying on remote access.

The cross-project landing page is owned by zdots and documented in its
[`docs/system-atlas.md`](https://github.com/just3ws/zdots/blob/main/docs/system-atlas.md).
It provides topology and coarse service state; the Context Engine's
[`/panoramic`](https://my.localhost/panoramic) view provides deeper workflow
observations. The Atlas does not replace this manual or expose the full
`zdots.localhost` console over the LAN.

## Lifecycle invariants

- A Drive file keeps its provider identity as it moves through lifecycle
  folders. Online-only versus downloaded-local residency is reported separately.
- Publishing archives/moves the original master; it does not replace the
  recording with a transcoded copy.
- Cancel is an operator decision about one asset. It excludes that asset from
  future scans, dispatch, quota recovery, and publishing. The Drive file stays
  unless the operator separately removes it.
- SIGINT and SIGTERM stop the process cleanly. In-flight work remains
  recoverable, resumable YouTube upload state is kept, and interruption is not
  recorded as cancellation or failure.
- A duplicate restage matches the known file identity and does not trigger a
  second upload. Explicit reprocess is the operator path for an intentional new
  run.

## Start, stop, and inspect

```bash
mp service status
mp status --compact
mp service doctor
mp service restart
mp service logs -n 80
```

The LaunchAgent definition is `config/com.just3ws.media-pipeline.plist`; the
installed copy is `~/Library/LaunchAgents/com.just3ws.media-pipeline.plist`.
It resolves the Context Engine bearer token from Keychain at launch. Never put
that token or OAuth material in this guide or a tracked config file.

## Channel and playlist setup

### Owner identity and project lineage

The canonical owner identity is Mike Hall (`just3ws`, `mike@just3ws.com`).
UGtastic and WHOIS Tech Community are the same community and oral-history
project across historical naming and branding changes. The media pipeline is
an integration owned under Mike's identity, alongside his other projects.

The YouTube API integration currently targets the channel addressed as
`@whoistechcmty`. Treat that as the configured channel endpoint, not a separate
owner identity. The Drive root `whoistechcmty` and any Patreon-era identifier
with that name are legacy labels; keep existing storage paths stable unless a
separately planned migration changes them. Playlist titles and historical
records can retain their period branding.

For community development and support, the current priorities are UGtastic /
WHOIS Tech Community and Phalanx Duel. This does not change the separate
project brands or hosting organizations.

Pipeline targets are defined in the canonical `media_intake_targets.yml` in the
`just3ws.github.io` repository. A channel is not ready for automatic upload
until its target has an owned playlist ID, series metadata, privacy, category,
tags, title/description conventions, and spoken-language default.

Configured target playlists:

| Target | Playlist ID | Role |
|---|---|---|
| Ramblin' & Amblin' | `PLNtb969T2-l0` | Public field-notes series |
| Ramblin' & Amblin' (Sovereign Vault) | `PLYCKmHMYvC7s` | Private retirement archive |
| The Sound Above | `PLVcmLmfz2uyA` | Oral-history rewatch series |
| The Sound Above: Errata | `PLKPAHha6I990` | Demonstrations and technical analysis |
| Phalanx Duel | `PLHenvAZhJjHo` | Game demonstrations and design retrospectives |
| UGtastic Marginalia | `PLCun5kLIQkSQ` | Historical channel artifacts |
| Panoramic View Tracer | `PLGFa67DrGfg4` | Synthetic public workflow verification |

For a new channel or series:

1. Create or select the channel in YouTube Studio and authenticate the
   pipeline's YouTube OAuth account against that channel.
2. Create the playlist in Studio. Record its ID, title, intended visibility,
   and a description that explains the series, audience, recurring topics, and
   any relevant links. Keep the playlist ID in the canonical target config.
3. Add a channel/target entry to `_data/media_intake_targets.yml`. Set
   `default_audio_language: en-US`, category, privacy, tags, title prefix,
   publication context, and the video description template.
4. Add any new playlist description that should be synchronized to
   `config/youtube_playlist_descriptions.yml`.
5. Preview and apply descriptions with `mp playlists` and
   `mp playlists --apply`. The default is a dry run. The command also audits
   all playlists visible to the authenticated account and reports any blank
   descriptions.
6. Run `mp sync` to synchronize targets into the pipeline database. Verify the
   target and a representative upload before queuing a large batch.
7. Run `mp languages` to audit existing uploads. `mp languages --apply` updates
   mismatched spoken-language metadata in quota-aware batches while reserving
   enough quota for one normal publication.
8. Use `mp quota` to plan uploads, captions, playlist changes, title updates,
   or the language backfill. The tool reads the configured unit costs and local
   quota ledger without making YouTube API writes.

The quota calculator models YouTube's two daily buckets separately: 10,000
units for other Data API endpoints and 100 `videos.insert` calls. Resumable
upload chunks belong to the same insert session; they are not separate video
insert calls. A normal publication reserves 501 other-endpoint units for
captions (400), playlist membership lookup (1), playlist insertion (50), and a
possible title correction (50), plus one insert call when the video is not
already uploaded and has no resumable session. `mp quota --reconcile-ledger`
rebuilds today's local ledger from the request log only when the log covers the
quota reset window; otherwise it refuses to rewrite the ledger. The local
ledger cannot see usage made in YouTube Studio or other API clients.

YouTube's `defaultAudioLanguage` is the spoken language for a video. It is
separate from `defaultLanguage`, which labels the language of the title and
description text. Pipeline uploads and metadata synchronization use the
configured `en-US` audio-language value for Mike's videos.

The playlist description command intentionally never changes playlist title,
privacy, or membership. The YAML config is the repeatable source for the
descriptions it manages; inspect the dry-run output before applying changes.

## YouTube Analytics snapshots (operator-led)

Analytics review is a future human-led step. Do not treat these metrics as
collected until Mike authorizes the account, completes OAuth consent, and
reviews an actual snapshot. This process must not change video visibility,
playlist membership, or publishing decisions automatically.

### One-time authorization and access

1. Confirm the Google account and YouTube channel to analyze. Make sure the
   channel is the intended publishing channel, not another channel available
   to the same Google account.
2. Review the Google Cloud project and OAuth client used by the pipeline. Enable
   the YouTube Analytics API there if needed. Analytics reports require OAuth;
   an API key alone is not sufficient.
3. Review the requested scopes with Mike before changing OAuth configuration.
   Request the narrow read-only scope needed for reports and complete consent
   interactively. Never put tokens, client secrets, or credentials in the repo,
   this guide, or logs. Re-check the local credential storage and revocation
   path before retaining an offline refresh token.
4. Verify the authorized channel identity with a read-only channel lookup
   before requesting reports. Stop if the returned channel is not the expected
   one.

The current YouTube client is configured for publishing and metadata work; do
not assume it already has Analytics authorization. `reports.query` currently
documents `youtube.readonly` as its required scope. The separate
`yt-analytics.readonly` scope is documented for Analytics reports and may be
appropriate for a dedicated Analytics client. Confirm the API's current
authorization requirements and the chosen client's scope flow at setup time.

### Repeatable snapshot procedure

1. Choose and record a fixed reporting window, such as the first 7, 28, and 90
   days after publication. Use complete dates and repeat the same windows when
   comparing episodes.
2. Build the video ID list from the media catalog. Keep video IDs as the join
   key; titles and filenames can change. Include private or unlisted videos
   only when they are intentionally part of the review and authorized for this
   account.
3. Query one row per video for a deliberately small baseline: views,
   estimated minutes watched, average view duration, average view percentage,
   likes, comments, shares, and subscribers gained where supported. Add
   impressions and click-through rate only where the report supports them.
4. Request traffic-source or other breakdowns as separate reports. Check the
   report definition for supported metric/dimension/filter combinations before
   each query; unsupported combinations fail, and some reports omit rows when
   no data is available. Do not turn a missing row into a measured zero.
5. Save each result as an append-only, dated snapshot with channel ID, video
   ID, start/end dates, retrieval timestamp, metric names and values, and an
   availability/completeness note. Preserve the source query definition so a
   later comparison can be reproduced. Keep credentials and raw authorization
   responses out of snapshots.
6. Compare episodes with their age, duration, topic, format, and promotion
   context. Treat rates and totals as evidence for discussion, not a score or
   automatic evergreen/private rule. Review the interpretation and any
   resulting visibility changes manually in Studio.
7. Record anomalies and unavailable metrics, then compare a sample against
   YouTube Studio before relying on the data. Analytics availability can vary
   by report and video; a missing result is not proof of zero audience.

No recurring job is configured by this plan. Mike initiates each snapshot and
reviews it before use. A later implementation can automate retrieval only
after the manual process, account, storage, retention, and review expectations
are agreed.

### Later implementation checklist

When ready to automate, scope a separate change for: a read-only Analytics
client and least-privilege OAuth flow; secure local token storage and
revocation; compatible report definitions and quota handling; append-only
snapshot storage keyed by channel, video, and date window; missing-data and
staleness indicators in the UI; and operator review before any editorial or
visibility action. Keep this work separate from upload/publish credentials
where practical, and never make metrics alone trigger publication or privacy
changes.

Official references: [YouTube Analytics `reports.query`](https://developers.google.com/youtube/analytics/reference/reports/query),
[OAuth scopes and authorization](https://developers.google.com/youtube/reporting/guides/authorization),
and [supported dimensions](https://developers.google.com/youtube/analytics/dimensions).

The authenticated account currently has 35 visible playlists. All now have
descriptions; the ten formerly blank descriptions are listed in the sync YAML.
Add any newly created playlist with its ID and approved description before
using `mp playlists --apply`.

The current catalog has 294 target-linked uploads; 223 available YouTube videos
still need their spoken-language value normalized to `en-US`, 65 already have
it, and six linked records were unavailable remotely during the audit. Each
video update costs 50 quota units, so the backfill spans quota windows and
leaves the configured publication reserve intact. The command re-reads remote
metadata each time and skips uploads already set correctly, so it can be
resumed safely.

## Storage and configuration

| Concern | Canonical location |
|---|---|
| Pipeline settings, directories, ports, daemon labels, queue limits | `config/pipeline_stages.yml` |
| Channel and series targets | `~/github.com/just3ws/just3ws.github.io/_data/media_intake_targets.yml` |
| Playlist description sync list | `config/youtube_playlist_descriptions.yml` |
| LaunchAgent template | `config/com.just3ws.media-pipeline.plist` |
| Nginx vhost template | `config/nginx/media-pipeline.conf` |
| Database | Local PostgreSQL; credentials and database name are in local runtime config |
| Intake and archive | `~/ai/media-pipeline` and Google Drive `My Drive/ai/media-pipeline` |
| Runtime state and logs | `~/.local/state/just3ws/` |
| Sidecars | `~/.local/state/just3ws/sidecars/` |
| YouTube and Drive OAuth | Local `.credentials/` files, excluded from version control |
| Transcription | `~/.config/zsh/bin/ztranscribe` and `recipes/yt-transcribe` |
| Audio repair | `~/github.com/just3ws/dehum` |

The app pins Ruby `4.0.9` in `.ruby-version`; `Brewfile` declares PostgreSQL
18, vips, ffmpeg-full, and libyaml. `Gemfile.lock` pins Ruby gems. Transcription
tooling is supplied by zdots, and the `dehum` repository supplies audio repair.
These tracked files plus the target YAML are the portable setup source; OAuth,
Keychain, Drive mount state, database contents, and runtime sidecars must be
provisioned separately on a replacement Mac.

To move to a replacement Mac:

1. Clone `media-pipeline`, `just3ws.github.io`, `dehum`, and zdots. Preserve the
   Google Drive `My Drive/ai/media-pipeline` tree, including masters in every
   lifecycle folder.
2. Install the pinned Ruby with mise, run `brew bundle` in this repository,
   then run `bundle install`.
3. Install/configure PostgreSQL and prepare the database using repository
   migrations. Keep the database name and connection settings local.
4. Install Google Drive for Desktop, mount the source/archive tree, and confirm
   online-only and local-download reporting before processing assets.
5. Configure YouTube and Drive OAuth through the established local credentials
   paths. Resolve the Context Engine token through Keychain. Never copy these
   values into tracked files or handoff documents.
6. Confirm zdots transcription, inference, and observability dependencies are
   installed as needed. `mp service doctor` reports missing local tools.
7. Install the LaunchAgent with `mp service install`, then start it with
   `mp service start`.
8. Install the Nginx vhost and activate TLS if the local or LAN cockpit is
   required. Add a LAN DNS record only if remote access is wanted.
9. Run `mp status`, `mp recover`, `mp sync`, and `mp playlists` before allowing
   new work. Confirm channel/playlist IDs, local disk reserve, Drive identity,
   upload-session recoverability, and credentials.

Restore database backups and resumable state from trusted local backups where
available. If provider identity or upload-session state cannot be confirmed,
pause dispatch and reconcile before re-uploading.

## Recovery and maintenance

- `mp query` (or `mp queue`) reports live queue counts, worker heartbeats, failed asset recovery strategies, and blocked holds.
- `mp retry <ID>` automatically selects Strategy A (resumable upload), Strategy B (publish enriched), or Strategy C (re-hydrate).
- `mp resume` unpauses Solid Queue lanes and dispatches pending publication jobs.
- `mp report` generates and inspects 24-hour daily activity reports (`06:00 CT` to `06:00 CT`) and multi-day timelines.
- `mp recover` reports hydration and media integrity without starting workers.
- `mp reconcile videos --youtube` checks local records against YouTube.
- `mp backup` creates or lists database backups.
- `mp playlists` previews the playlist description configuration; `--apply`
  updates descriptions through the YouTube API.
- `mp languages` audits spoken-language consistency; `--apply` synchronizes
  configured target videos without spending the reserve for one publication.
- `mp quota` plans the separate daily endpoint-unit and video-insert buckets.
  `mp quota --reconcile-ledger` rebuilds today's local ledger only when the
  request log covers the quota reset window.
- `mp panoramic runs`, `journey`, `compare`, and `calibrate` inspect durable
  operational evidence without launching processing workers.

Do not clear Drive File Provider caches by deleting DriveFS internals. Use Drive
settings to manage offline files. Keep original masters and the resumable upload
session when recovering interrupted uploads.
