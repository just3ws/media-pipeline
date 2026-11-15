# External transcription-ingestion bundle isolation

`CanonicalTranscriptionEnqueueService` already clears the parent Gemfile,
Ruby options, and frozen setting before invoking an external Ruby application.
Both the direct brain and fallback ingestion paths need the same treatment for
`BUNDLE_LOCKFILE`.

Bundler 4 exports its resolved lockfile path to child processes. Selecting a
different Gemfile without clearing that path can direct a child application's
dependency resolution into the media pipeline's lockfile. The installed
Bundler's `SharedHelpers.default_lockfile` explicitly honors this variable.

Follow the existing `child_env` convention in both subprocess paths. Preserve
the current working-directory isolation, trace environment, stdin payload, and
result handling. Verify with real synthetic Ruby children using Bundler's own
lockfile resolver: each child must write only its own temporary lockfile while
the parent sentinel stays unchanged. No production ingestion is needed to
exercise this behavior.
