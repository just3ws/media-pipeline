# Architecture and public-readiness assessment: November 14, 2026

The architecture is a reasonable basis for a public personal-operator project.
A rewrite or a microservice split is unnecessary. Keep the repository private
until the historical scan findings have been resolved and a publication-content
review has been completed. A broadly reusable or network-accessible release
also needs clearer installation and operator-security guarantees.

GitHub reported `just3ws/media-pipeline` as private during this assessment.
No repository visibility or access settings were changed.

## What is working

The Rails application has coherent intake, hydration, enrichment, and publishing
lanes. Solid Queue concurrency limits constrain expensive work. Resumable upload
sessions, transcript gates, required archive and site synchronization, and
separate quota-free enrichment are useful operational guarantees. Existing
tests cover failed finalization, interrupted upload recovery, source identity,
and operator cancellation.

The CLI, dashboard, and durable lifecycle observations provide strong operator
visibility. The monolith is an appropriate deployment unit for this workload.
The current refactor adds explicit publication values without introducing
another framework or a second Ruby type language.

## Release findings

| Priority | Finding | Evidence and implication |
| --- | --- | --- |
| Before public visibility | Two potential secret findings remain in historical generated cache content. | A redacted Gitleaks history scan reported two `generic-api-key` findings in `graphify-out/cache/stat-index.json`. They are not confirmed leaks. Resolve them locally before publishing history; values were not exposed in the review. |
| Before public visibility | Source publication needs a complete content review. | There are 503 tracked files, including episode content and generated graph artifacts. The review inventoried paths and selected implementation files; it does not certify every historical document or artifact as suitable for publication. |
| Before networked use | Administrative access assumes a trusted operator. | `ApplicationController` has no authentication gate; Mission Control authentication is disabled. Operations and GraphQL controllers skip CSRF verification for their exposed actions. Source publication alone does not expose the running service, but deployment guidance must not imply that this is a protected public application. |
| Before a reusable release | Startup depends on the owner's local platform. | Default paths resolve companion checkouts, Drive File Provider storage, launchd, and local inference binaries. `bin/setup` can start the development server and its queue supervisor. Supply a safe example installation that does not depend on the owner's catalog or dispatch real publications. |
| Structural improvement | Lifecycle rules have several authorities. | AASM events coexist with direct status updates in jobs, operations, and model methods. The status column has no database check constraint. A type annotation alone cannot make these transitions atomic or enforce their ordering. |
| Structural improvement | External confirmation and local intent can diverge. | `MediaAsset#toggle_evergreen!` updates local visibility and site state before remote synchronization. Future changes should distinguish requested state from confirmed state and preserve recoverable failures. |
| Structural improvement | CI has limited behavioral coverage. | CI runs lint, Rails boot, and now database-free RBS contract examples. The full database-backed suite still runs locally. Add a portable PostgreSQL test job before treating external contributions as fully verified. |

The history scan excluded environment, credential, and key-file paths according
to the operator's data-access policy. A separate history path inventory found
no matching plaintext environment or key paths. The currently tracked encrypted
Rails credentials file was not decrypted or inspected. These checks do not
constitute an exhaustive credential or content clearance.

## Type safety and contracts

RBS is the preferred foundation here. It is Ruby's type signature language, and
the [Ruby RBS project](https://github.com/ruby/rbs) provides signature validation
and [runtime checking for exercised calls](https://github.com/ruby/rbs/blob/master/docs/sigs.md).
It fits the existing Ruby code without changing frameworks.

The implemented increment covers:

| Handoff | Runtime guarantee | RBS interface |
| --- | --- | --- |
| Transcript to new upload | Transcript and caption text must be nonblank strings. | Validated transcript fields are strings. |
| Metadata to YouTube | Title, description, and tags satisfy the declared shape and limits. | The upload snippet has defined fields and optional language metadata. |
| Upload response to persisted video ID | The response must be an object containing a valid identifier string. | A validated upload exposes a string video ID. |
| Companion hook to dispatcher | Staged, failed, and skipped outcomes have distinct required data. | Result variants have literal statuses and typed fields. |

The values use Ruby `Data` and copy mutable input strings and arrays before
exposing them. Invalid external data is rejected before it can authorize the
corresponding next step. The new checks preserve existing upload-resumption and
finalization-retry paths.

`bin/mp-typecheck` validates signatures and runs contract examples under RBS
runtime instrumentation. An invalid category argument was separately confirmed
to raise a runtime signature error. This is real checking of exercised calls,
not whole-application static analysis. No Steep or Sorbet dependency was added.

## Recommended order after this increment

1. Resolve the historical scan findings and review the publication contents.
2. Define and enforce the supported local operator access model; add authentication
   and appropriate request protection before supporting networked deployments.
3. Concentrate lifecycle transition commands in one module shared by the CLI,
   controllers, and jobs. Add database constraints and failure-injection tests
   around state, filesystem, and job-dispatch handoffs.
4. Extend typed results to remote visibility confirmation, archive verification,
   and canonical transcript submission. Keep optional companion publication
   separate from required video finalization.
5. Add a safe sample installation and database-backed CI. Consider an RBS static
   checker once the pure interfaces have settled and coverage has practical value.

Avoid a blanket annotation pass over Active Record or a new generic workflow
framework. The greatest benefit comes from fewer ambiguous handoffs and one
place that owns each operational rule.

## Validation

The full RSpec suite passed: 466 examples, zero failures. RBS signature validation
and 36 runtime contract examples passed. The repository lint gate passed,
including Ruby, templates, Markdown, configuration syntax, and zero Brakeman
warnings. These results do not clear the historical scan findings or establish
authentication for the running application.
