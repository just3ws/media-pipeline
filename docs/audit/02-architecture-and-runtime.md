# 02. Rails Architecture and Runtime Audit

This chapter documents the Rails 8.1.4 boot sequence, Rack middleware stack, Zeitwerk autoloading topology, mounted engines, and Solid Queue worker topology for `media-pipeline`.

## Boot Sequence and Initialization Order

1. **`config/boot.rb`**: Sets `ENV["BUNDLE_GEMFILE"]`, loads `bundler/setup`, and enables `bootsnap/setup` (`Gemfile:33`) for bytecode and load-path caching.
2. **`config/application.rb:1-79`**:
   - Loads selective Railties (`active_model`, `active_job`, `active_record`, `action_controller`, `action_view` at lines `3-8`).
   - Prepends keg-only `ffmpeg-full/bin` to `ENV["PATH"]` (lines `12-18`).
   - Requires `app/services/pipeline_config_service.rb` and sets `ENV["JUST3WS_PUBLIC_SURFACE_SCANNER"]` (lines `22-23`).
   - Calls `Bundler.require(*Rails.groups)` (line `27`).
   - Configures `config.load_defaults 8.1` (line `41`), query log tags including GraphQL fields (`config/application.rb:31-39`), `config.solid_queue.connects_to = { database: { writing: :queue } }` (line `44`), `config.solid_queue.time_zone = "America/Chicago"` (line `47`), `config.autoload_lib(ignore: %w[assets tasks])` (line `52`), and Lograge LTSV formatting with OpenTelemetry `trace_id`/`span_id` correlation (lines `58-77`).
3. **`config/environment.rb`**: Invokes `Rails.application.initialize!`, which loads `config/environments/#{Rails.env}.rb` followed by all 12 initializers in lexical order:
   - `config/initializers/00_ruby_llm.rb`
   - `config/initializers/ahoy.rb`
   - `config/initializers/assets.rb`
   - `config/initializers/content_security_policy.rb`
   - `config/initializers/error_telemetry.rb`
   - `config/initializers/filter_parameter_logging.rb`
   - `config/initializers/inflections.rb`
   - `config/initializers/marginalia.rb`
   - `config/initializers/mime_types.rb`
   - `config/initializers/mission_control.rb`
   - `config/initializers/opentelemetry.rb`
   - `config/initializers/solid_queue_otel.rb`
4. **`config/puma.rb:28-42`**: Configures `threads 16, 16` (`RAILS_MAX_THREADS`), binds `port 32000`, activates `plugin :tmp_restart`, and embeds `plugin :solid_queue` when `SOLID_QUEUE_IN_PUMA` or `development` is active.

## Rack Middleware Stack

Verified via `bin/rails middleware` (top to bottom):

```text
1.  Rack::Events
2.  ActionDispatch::HostAuthorization
3.  Rack::Sendfile
4.  ActionDispatch::Static
5.  Propshaft::Server
6.  ActionDispatch::Executor
7.  ActionDispatch::ServerTiming
8.  ActiveSupport::Cache::Strategy::LocalCache::Middleware
9.  Rack::Runtime
10. Rack::MethodOverride
11. ActionDispatch::RequestId
12. RequestStore::Middleware
13. ActionDispatch::RemoteIp
14. Propshaft::QuietAssets
15. Rails::Rack::Logger
16. ActionDispatch::ShowExceptions
17. WebConsole::Middleware
18. ActionDispatch::DebugExceptions
19. ActionDispatch::ActionableExceptions
20. ActionDispatch::Reloader
21. ActionDispatch::Callbacks
22. ActiveRecord::Migration::CheckPending
23. ActionDispatch::Cookies
24. ActionDispatch::Session::CookieStore
25. ActionDispatch::Flash
26. ActionDispatch::ContentSecurityPolicy::Middleware
27. Rack::Head
28. Rack::ConditionalGet
29. Rack::ETag
30. Rack::TempfileReaper
31. Bullet::Rack
32. MediaPipeline::Application.routes
```

## Zeitwerk Autoloading Paths

Application and local engine autoload roots (`Rails.autoloaders.main.dirs`):

- `lib` (ignoring `assets`, `tasks` per `config/application.rb:52`)
- `app/controllers`, `app/controllers/concerns`
- `app/graphql`
- `app/helpers`
- `app/jobs`, `app/jobs/concerns`
- `app/models`, `app/models/concerns`
- `app/services` (146 service classes)
- `engines/ztranscribe/app/controllers`, `helpers`, `models`, `services`

## Mounted Rails Engines

| Engine Class | Mount Path | Environment Gate | Source |
| :--- | :--- | :--- | :--- |
| `GraphiQL::Rails::Engine` | `/graphiql` | `Rails.env.development?` | `config/routes.rb:2-4` |
| `PgHero::Engine` | `/pghero` | `Rails.env.development? \|\| Rails.env.test?` | `config/routes.rb:6-8` |
| `MissionControl::Jobs::Engine` | `/jobs` | All environments | `config/routes.rb:33` |
| `Ztranscribe::Engine` | `/ztranscribe` | All environments | `config/routes.rb:34`, `Gemfile:117` |

Additional loaded railtie/gem engines (unmounted or asset-only): `ActionView::Railtie`, `Importmap::Engine`, `Turbo::Engine`, `Stimulus::Engine`, `SolidCache::Engine`, `SolidQueue::Engine`, `Graphql::Dashboard`, `Ahoy::Engine`, `Chartkick::Engine`.

## Background Queue Topology (`config/queue.yml`)

| Process Role | Queues | Concurrency | Polling Interval | Source |
| :--- | :--- | :--- | :--- | :--- |
| Dispatcher | All scheduled/delayed jobs | `batch_size: 500` | `5s` | `config/queue.yml:2-4` |
| Media Worker | `media_hydrate`, `media_processing`, `media_publish` | `1 process x 2 threads` | `5s` | `config/queue.yml:6-9` |
| Default Worker | `default`, `mailers`, `solid_queue_recurring` | `1 process x 2 threads` | `5s` | `config/queue.yml:10-13` |
