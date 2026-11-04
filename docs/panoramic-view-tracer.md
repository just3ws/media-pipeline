# Panoramic View Public Tracer

## Purpose

This public synthetic recording is the control test for the same permanent
instrumentation carried by ordinary media-pipeline runs. It verifies the path
that carries a known asset from filesystem intake through publication. Panoramic View records
the run identity and checkpoints so an operator can inspect the observed route,
gaps, failures, and terminal state without inferring success from a later state.

The tracer uses computer-generated narration and a generated title-card video.
It is an original process demonstration, not a personal recording or interview.
YouTube publication is public by design.

## Public playlist

**Title:** Panoramic View Tracer: Public Synthetic Workflow Verification

**Description:**

> Public synthetic recordings used to verify the Panoramic View media publication workflow. Each tracer uses computer-generated narration and a generated visual fixture. The run demonstrates filesystem intake, source hydration and verification, local audio extraction, transcription, metadata enrichment, public YouTube upload, captions, playlist insertion, cloud archive, and synchronization to the just3ws.com media index. Panoramic View evidence shows the checkpoints observed for each run and makes failures or missing evidence visible. These are process-verification artifacts, not interviews or personal recordings. No patient, customer, or private source material is used. Synthetic media is disclosed in each video's title, description, narration, and YouTube disclosure metadata.
>
> Panoramic View: https://www.just3ws.com/panoramic/

The playlist is public and is isolated from the five production series. The
YouTube API creates it only after an authenticated account check and a quota
preflight. The resulting playlist ID is stored in the site's canonical target
configuration and synchronized to the local MediaTarget record.

## Target contract

The canonical target is `panoramic-view-tracer` in
`just3ws.github.io/_data/media_intake_targets.yml`:

- `test_only: true` distinguishes it from production targets.
- `default_privacy: public` and a dedicated playlist are required.
- Ephemerality is disabled so a successful tracer remains available for review.
- Titles, narration, video description, and transcript identify the fixture as
  synthetic. Upload requests set YouTube's `containsSyntheticMedia` field.
- Site synchronization labels the speaker as `Synthetic voiceover`; it must
  never attribute the generated voice to Mike or a guest.
- `PublishMediaAssetJob` fails closed if a test-only target does not have the
  tracer run intent, expected slug, or public privacy. A tracer intent cannot
  publish through a production target.

Local files use the normal target storage layout:

```text
~/ai/media-pipeline/whoistechcmty/panoramic-view-tracer/
  staged/
  pending/
  processing/
  processed/
  failed/
  blocked/
```

Only a generated fixture belongs in this target. Never copy a personal or
production source into it.

## Run procedure

1. Confirm the pipeline service, local transcription tools, disk headroom, and
   both YouTube quota buckets. A public publish reserves one video-insert call
   and 501 other-endpoint units for captions, playlist lookup, insertion, and a
   possible title correction. Playlist creation has its own 50-unit cost.
2. Sync the canonical target configuration and verify its playlist ID and
   public privacy.
3. Create a short generated video with a static graphic and local generic TTS.
   The spoken script must identify it as a synthetic Panoramic View tracer and
   name the workflow stages it is demonstrating.
4. Place the fixture in this target's `pending/` directory and let the normal
   scanner and workers process it. Do not start an additional worker to force
   progress.
5. Follow the `public_synthetic_panoramic_tracer` run in Panoramic View. Verify
   intake, hydration, enrichment, upload, captions, playlist, archival, site
   sync, transcription, and the terminal processed state from recorded
   evidence. A later state does not fill a missing checkpoint.
6. Confirm the public YouTube playlist contains the video, the video is public
   and marked synthetic, and the site manifest and transcript use synthetic
   attribution. Confirm the cloud archive exists and the local source was
   released according to the pipeline contract.
7. Record any missing checkpoint or failed assertion as a tracer finding. Do
   not call the process clean when evidence is incomplete.

## Quota and public disclosure

YouTube's playlist creation endpoint costs 50 quota units. The video upload,
captions, and publication operations use the normal pipeline quota gate. The
video disclosure is set using YouTube's `status.containsSyntheticMedia` field.
The visible title and descriptions also state that narration is synthetic.

## Evidence limits

Panoramic View uses a stable opaque journey identity, a distinct run identity
for each execution, and a correlation identity across asynchronous work. The
canonical Context Engine handoff stores those identifiers in a separate
many-to-one correlation ledger, so re-use of a canonical source does not merge
different journeys. Context Engine owns its stage records and does not claim
that they share the Panoramic OpenTelemetry trace. Legacy source-ID matches
remain clearly labeled fallback links. Any absent expected event remains an
evidence gap.

## Dashboard layout

The run detail uses a two-axis evidence matrix. Expected checkpoints run from
left to right in contract order; emitting components occupy rows from top to
bottom. Each marker carries its persisted event ID, timestamp, outcome, and
available trace/span IDs. Multiple markers in one cell remain visible as
separate attempts or entry/exit events. Empty cells distinguish a branch that
was not reached from a missing expected marker. Observed point IDs outside the
flow contract appear after the expected path and are labeled as out of
contract. The matrix scrolls in both directions while keeping the checkpoint
and component headings visible.

The canonical transcription section remains a linked system view below the
matrix. It is matched by canonical source ID and reports the Context Engine's
own stage state; it does not claim that those stages share the Panoramic run's
OpenTelemetry trace.

## Tracer round: November 2, 2026

- Public video: https://youtu.be/Qqv9QcAb1M0
- Playlist: https://www.youtube.com/playlist?list=PLGFa67DrGfg4
- Panoramic View run: `01590321-02ab-4090-af62-33cf7f8232f4`
- All 11 expected checkpoints were observed, with none missing or not reached.
- Media publication completed. The first canonical-ingest enqueue returned a
  failure; a manual retry queued the same YouTube source, and all eight
  canonical stages later reached `done`. Panoramic View retains the error and
  the recovery instead of presenting the run as an uninterrupted success.
- The video is public and present in the dedicated playlist. Its title,
  description, narration, and transcript identify synthetic narration. The API
  accepted `containsSyntheticMedia: true` in the update response, but a later
  `videos.list` response omitted that field. Treat the visible synthetic label
  as confirmed and the field's readback as an API evidence limitation.
- The initial child-process failure did not retain a safe exit code. Future
  failures now record only the child exit status, never child stderr.

## Separate control execution: November 2, 2026

A later synthetic execution is a separate run from the completed tracer round
above. Its durable Panoramic record is:

- Run: `64e3927d-70c0-4737-9afd-413806ffc87c`
- Journey: `af67e72e-7920-40d0-bc32-6db4ed4b34a3`
- Correlation: `4e5c2dda-546c-4bc0-aa91-e0015ae866b9`
- Intent: `public_synthetic_panoramic_tracer`
- Run state: `failed`
- `enrichment.title_review_gate` recorded `review_required` with reason
  `title_review_required`.
- `transcription.canonical_enqueue` recorded an error. This run does not prove
  a later manual approval or successful canonical-stage completion.
- A `publication.complete` exit marker is present, but it does not erase the
  canonical-enqueue error or change the failed run status.

This record is useful because the title hold and enqueue failure remain
visible in one synthetic journey. Do not merge it with the earlier completed
round when comparing outcomes or counting successful runs.
