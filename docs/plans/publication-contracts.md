# Publication contracts and RBS

The first typing increment covers publication inputs and companion-post outcomes.
It uses Ruby's RBS signatures, the RBS runtime signature checker in tests, and
plain Ruby validation at external-data handoffs. It does not claim whole-app
static type coverage.

## Context and scope

This is a cross-module change with operational consequences. The existing
`PublishMediaAssetJob` checks transcript presence, constructs a YouTube snippet,
and coordinates upload, captions, archival, and site synchronization.
`PatreonCompanionPostService` stages a draft; `PostPublishDispatcher` currently
communicates that outcome through a free-form hash. These are the first seams
to make explicit.

The closest existing result pattern is `VideoTitleCurationService::Result`.
The existing contract test surface is `spec/contracts/schema_contract_spec.rb`.
New publication value names follow the media-publication domain and live beside
the services that consume them. Immutable Ruby `Data` values expose validated
fields; RBS describes their interfaces and the allowed result variants.

## Invariants

- A new video upload requires nonblank transcript text and WebVTT text.
- Upload metadata has a nonblank title of at most 100 characters, a description
  of at most 5,000 characters, and no more than 20 string tags.
- Validating metadata must happen before a YouTube upload attempt.
- Existing uploaded video IDs and resumable sessions retain their recovery path.
- A staged Patreon draft is awaiting manual publication. It is never evidence
  that a remote post exists.
- Hook failures remain separate from the required video-publication result.
- External JSON and persisted data require runtime validation even when local
  method signatures are correct.

## Validation

Validate the RBS signatures, execute focused contract examples with RBS runtime
instrumentation, and run publication and companion-hook regression tests.
Include the signature check in the existing CI gate. Keep negative examples
that demonstrate rejection of invalid handoff values and incorrect result
variants. Do not add a second Ruby type language or a broad Rails signature
generation dependency for this increment.

## Deferred work

Full static checking with an RBS consumer can follow after these contracts have
proved useful. Database state constraints, atomic job dispatch, and a broader
publication lifecycle refactor require separate changes; RBS does not provide
those guarantees on its own.
