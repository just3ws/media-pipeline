# Pending intake safety

Direct filesystem moves from staged to pending must enter the same verified
hydration and identity gate as operator-promoted recordings. Staged files stay
on hold until explicitly moved or promoted. No live recordings are moved by
this implementation work.

## Discovery

This change spans scanning, identity registration, and hydration handoff tests.
The main risks are reprocessing a completed upload, authorizing enrichment
after an identity hold, and accepting a file that is still being rewritten.

The existing interfaces are `ScanIntakeQueuesJob`,
`MediaContentIdentityService.register!`, and `HydrateMediaAssetJob`.
`StagingPromotionService` is the analogous operator entry point, while
`MediaStaging` supplies coordinated cloud materialization. Existing job and
service specs provide the regression patterns. No new intake framework or
automatic target reassignment is needed.

Findings:

- Pending scanning schedules hydration; hydration verifies bytes and container
  validity, then registers content identity before scheduling enrichment.
- The scanner uses a list of excluded statuses, which omits `uploaded`.
  Restrict automatic intake to staged and pending records instead.
- One cached-fingerprint branch discards an identity decision and returns
  success even after a review hold. Propagate the actual disposition.
- Transferring a fingerprint to an established canonical asset must release its
  previous unique-index owner within a transaction.
- Matching filename and byte size without readable canonical bytes does not
  establish identical content. Preserve the recording for review in that case.
- Stable byte size alone does not detect a same-size rewrite. Include file
  modification times in the stability samples.

## Preserved behavior

- Do not scan or promote the staged directory automatically.
- Keep the selected series; content-based reassignment requires an explicit policy.
- Do not hydrate cloud archives during scanning merely to compare filenames.
- Retain source and archive masters when rejecting or holding duplicates.
- Keep title review and other editorial decisions before publication. Content
  classification requires transcript evidence and cannot be inferred from an
  untranscribed recording's filename.

## Verification

Cover direct pending intake through verified hydration, duplicate and uncertain
identity outcomes, same-size distinct recordings, upload/cancellation holds,
and changing files. Use temporary synthetic files and test-database assets;
do not run a live batch scan to test these changes.
