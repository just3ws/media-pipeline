# Editorial and publication review

Every asset created after the editorial-review migration must receive a review
before publication. Existing catalog records are grandfathered; they are not
represented as having passed this review. The asset page records the decision
and blocks publication until every required check passes.

## Decisions

- **Publish**: complete recording suitable for the normal series format.
- **Publish as a short**: intentionally short, coherent, and useful on its own.
- **Hold for edit**: a cut, audio repair, metadata correction, or more context is
  needed. This remains blocked until a new review clears it.
- **Private candidate**: do not publish through this pipeline. This records
  intent only; it does not change YouTube visibility.
- **Discard candidate**: do not publish. This records a recommendation only;
  it does not delete or cancel the source.

## Required checks for publication

1. **Recording quality**: choose complete or intentional short form. Choose
   incomplete for a failed start/stop, accidental fragment, or capture that
   cannot support the claimed topic. Duration alone does not decide this.
2. **Consent**: confirm consent when other identifiable participants are
   present, or record that it does not apply. Uncertain consent remains held.
3. **Rights**: confirm the recording and included third-party material are
   cleared for the intended publication, or record that third-party rights do
   not apply. Uncertain rights remain held.
4. **Sensitive content**: clear the recording, hold it, or require an edit when
   it exposes private information, credentials, personal records, or material
   that should not be public. Review visible addresses, bystanders, screens,
   and precise capture location as well as spoken content.
5. **Metadata**: approve the title, description, privacy choice, and tags as an
   accurate representation of this recording. Titles should name the central
   subject, avoid unsupported claims, and use the series format. Descriptions
   should preserve useful provenance and transcript links without inventing
   production details.
6. **Rationale**: record a short reason for the decision. Keep it factual and
   avoid putting private participant details in the rationale.

Only `publish` and `publish_short` with every required check clear release an
asset to the publisher. A correction or changed edit requires a fresh review.
The current local cockpit records the actor as `local_operator`; that is an
operator audit label, not authenticated proof of a person's identity.

## Evergreen and privacy meanings

`evergreen_candidate` is editorial intent for an unpublished asset. It does not
mean that YouTube or the public site has a pinned item. `evergreen_requested` is
the desired state for a published video. `evergreen` is the last confirmed
YouTube and playlist state. A failed pin keeps its request so ephemerality
reconciliation can retry it. An unpin request leaves the last confirmed state
visible until reconciliation applies the rolling horizon.

For a new upload, the catalog `privacy` field is the requested value. For an
existing YouTube video, the operator action changes the remote value first and
updates the catalog only after YouTube confirms the requested visibility. The
last observed YouTube value remains available through sync validation.

This checklist is an operational review record. It does not substitute for
obtaining permission or resolving rights questions that require outside
judgment.

## Transcript profanity treatment

The asset's editorial review includes **Bleep Chapel**, a local transcript scan
configured in `config/pipeline_stages.yml`. It flags configured profanity for
review and automatically replaces configured F-word terms with an 880 Hz tone
in a temporary upload copy. Matching caption words become `[bleep]`; the
catalog transcript, source recording, and content identity remain unchanged.
The word position is estimated within its WebVTT cue because most transcript
cues do not contain word-level timestamps. Review the displayed cue time when
the exact cut matters. A failed tone render blocks that upload attempt rather
than silently sending the unbleeped copy. The automatic term list and tone
settings can be changed in the pipeline configuration; other configured
profanity is surfaced for human review without automatic censoring.

## Location and cockpit privacy

QuickTime GPS metadata is retained in the local catalog and shown in the
operator cockpit. The public-site manifest and YouTube API snippet do not
include those coordinates, but the publishing path uploads the source media
file and does not strip embedded GPS metadata. Treat a location-bearing source
as potentially disclosing its precise location in the published media. If that
location is sensitive, keep the asset held until an edited, location-scrubbed
upload copy is prepared and reviewed. Keep LAN cockpit access limited to
trusted operator devices; the cockpit exposes location and transcript context.
