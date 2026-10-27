# GEMINI.md: Gemini CLI & Antigravity Project Guidance

<!-- COLD-START RESUME STATE lives in the CURRENT FOCUS block at the top of
     >>> AGENTS.md <<< (read it first. Closing a session = rewrite that
     block in AGENTS.md, then commit). -->

## Required Project Context

Before changing this repository:
1. Read `AGENTS.md` for master agent profile, system architecture, background jobs, and registered tools.
2. Read `README.md` for operational cockpit endpoints, subsystems, and CLI references.
3. Read `docs/purpose-specification.md` for the six non-negotiable architectural tenets.
4. Read `docs/architecture.md` for the two-tier local NVMe and cloud storage hierarchy.
5. Read `docs/enrich-publish-partition-specification.md` for the decoupled two-lane pipeline specification.

Do not treat this repository as an isolated web application. Its installed localhost service (`media-pipeline.localhost:32000`) is part of Mike's local system and is the sole ingestion and YouTube publication engine for the `@whoistechcmty` channel.

### Non-Negotiable Canonical Entity Naming & Ground Truth

- **SCMC** is strictly **Software Craftsmanship McHenry County**. It is NEVER "Software Craftsmanship Movement", "Software Craftsmanship Meetup", "Software Craftsmanship Midwest", "Supply Chain Management", or anything else. Mike Hall co-founded SCMC in late 2009 with Ryan Gerry and Jim Suchy, hosted at Follett Software Company in McHenry, IL.
- **Media Pipeline Storage Hierarchy & Conventions**:
  - Channel Root: strictly `whoistechcmty`.
  - Local NVMe Base: `~/ai/media-pipeline/whoistechcmty/<series_slug>/<lifecycle_dir>/`.
  - Cloud Base Pattern: `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline/whoistechcmty/<series_slug>/<lifecycle_dir>/`.
  - Target Series Slugs: `ramblin-amblin`, `the-sound-above`, `errata`, `phalanx-duel`, `marginalia`.
  - Lifecycle Queues: `staged/`, `pending/`, `processing/`, `processed/`, `failed/`, `corrupt/`, `blocked/`.
  - Invariant: Mobile phone and desktop uploads into Google Drive land in `My Drive/ai/media-pipeline/whoistechcmty/<target>/staged/`. The cloud path MUST target the `ai/` namespace.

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
2. **Deterministic Automated Tests**: Run `bundle exec rspec` (197 examples, 0 failures).
3. **Diagnostics & Doctor Preflight**: Run `bin/mp service doctor` to verify system health, database connectivity, and Section 10 storage conventions.
4. **Maintain 100% Em-Dash-Free Compliance**: Never use `\u2014` in any code, templates, documentation, or commit messages.
