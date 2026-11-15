# Analysis tooling and signal response

This repository uses a small set of official, maintained tools behind explicit
`mp analyze` profiles. Git hooks, CI, and on-demand runs call the same scripts so
the result does not depend on which entrypoint was used.

## Tool inventory

| Tool | What it checks | Where it runs | Signal and response |
| --- | --- | --- | --- |
| RuboCop and ERBLint | Ruby conventions and ERB template issues | `mp analyze static`, pre-commit, CI | Fix findings in the changed code; do not blanket-autocorrect unrelated files. |
| Prettier | JavaScript and CSS formatting | `mp analyze static`, pre-commit, CI | Pin is in `package-lock.json`; install with `npm ci`. Missing formatter is an error. |
| ShellCheck and shfmt | Shell entrypoint correctness, common portability errors, and consistent formatting for analysis gates | `mp analyze static`, pre-commit, CI | ShellCheck runs on tracked shell entrypoints; shfmt gates the analysis scripts and Git hooks to avoid unrelated formatting churn. |
| mdl, Ruby YAML/JSON parsers, Mandoc | Markdown style, configuration/data syntax, manual pages | `mp analyze static`, pre-commit, CI | Treat parser errors as contract failures; generated Graphify output is excluded from Markdown lint. |
| Brakeman | Rails security patterns | `mp analyze static`, pre-commit, CI | Review each finding for exploitability and add a regression spec for confirmed issues. |
| Bundler Audit and Importmap audit | Vulnerable Ruby and JavaScript dependencies | `mp analyze dependencies`, CI | Upgrade affected dependencies or add a narrowly justified audit exception. Dependabot supplies weekly update PRs. |
| RBS validation plus runtime contract examples | Declared publication boundary signatures and runtime value validity | `mp analyze contracts`, pre-push, CI | Add signatures at stable adapters/state transitions; this does not provide general call-site checking. |
| RSpec with PostgreSQL/pgvector and ffmpeg | Behavior, persistence, and media prerequisites | `mp analyze ci`, pre-push, CI | Reproduce against the same PostgreSQL-backed setup before changing operational behavior. |
| Bullet | N+1 and unused eager-load observations | Development logging; `mp analyze bullet <spec path>` on demand | Establish a focused baseline, then fail the selected test lane on new findings. Duplicate `log/bullet.log` output is disabled to stop unbounded growth. |
| Ahoy | Anonymous visits plus allowlisted low-cardinality cockpit page and tab events | Rails requests and explicit Ahoy.js tab events | 90-day daily retention; JavaScript visit tracking and automatic click capture are disabled. Event names and values are validated server-side. |
| PostgreSQL PgHero | Query, index, and database health inspection | Development cockpit | Use after query/pool latency signals; the route is absent outside development and test. |
| OpenTelemetry traces, structured logs, Panoramic SLOs and reports | Cross-job/subprocess causality, stage duration, queue delay, and publication outcomes | Continuous runtime plus on-demand CLI/dashboard | Investigate repeated stage or queue regressions with trace/run evidence. The installed Ruby SDK setup is trace-oriented; metrics instrumentation is deferred until supported metric export and a concrete alert question are selected. |
| Graphify and Groma | Static relationship graph and C4 navigation map | Graphify rebuilds asynchronously after commits; query on demand | Use as navigation evidence, then verify important relationships in source/runtime. Current graph has weakly connected nodes and Groma coverage is incomplete for Rails jobs, routes, and database behavior. |
| Native `.githooks` | Fast static checks before commit and the CI profile before push | Local Git lifecycle | Hooks call first-party `bin/mp-analyze`; avoid installing a second hook manager over the tracked scripts. |

## Profiles and cadence

- `bin/mp-analyze static`: fast source and configuration checks before commits.
- `bin/mp-analyze dependencies`: dependency advisories on demand and in CI.
- `bin/mp-analyze contracts`: RBS validation and executable publication contracts.
- `bin/mp-analyze ci`: static checks, dependency audits, contracts, and RSpec.
- `bin/mp-analyze verify`: full local operational check, including live database and scheduler assumptions.
- `bin/mp-analyze bullet spec/...`: opt-in query regression checks for a bounded test set.
- GitHub Actions runs the portable CI profile on pull requests and pushes to `main`.
- `bin/ci` uses the same component scripts and also prepares the PostgreSQL test databases before RSpec.
- Dependabot checks Bundler and GitHub Actions weekly. Graphify runs asynchronously after commits; it is an advisory map, not a merge gate.

## Signals to add when justified

1. shfmt now gates only the analysis scripts and Git hooks. Expand after formatting the remaining shell entrypoints as a separate, reviewable change.
2. Broader RBS or a call-site checker: current contracts protect publication boundaries. Steep adds a static call-site checker but requires signatures for each checked dependency; evaluate it against a service boundary with meaningful callers before adding a permanent dependency or broad target.
3. Operational metrics: current traces and durable reports already answer stage/queue and publication questions. OpenTelemetry Ruby still lists metrics as in development, so retain traces and durable reports for now. Revisit low-cardinality metrics when a concrete missing alert or query emerges for queue age/wait, upload success/failure/quota, database pool/query latency, or transcription duration; never include media identity labels.
4. Architecture coverage: improve generated Ruby route/job/model relationships before treating Groma or Graphify output as a completeness claim. Keep generated relationship maps out of public-readiness assertions until source coverage is measured.
