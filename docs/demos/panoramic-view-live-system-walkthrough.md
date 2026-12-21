# Panoramic View Live System Demonstration

**Length:** 15 minutes
**Purpose:** Show how Panoramic View connects a declared workflow, an actual run, a nested transcription process, and the evidence operators use to understand a hold or completion.

## Demo contract

This is an inspection-only demonstration. Use the read-only Panoramic pages and CLI commands below. Do not scan intake queues, retry jobs, change editorial decisions, start workers, or publish media during the recording.

Before sharing the screen, check that the demo surface is healthy and that the window does not expose media titles, local paths, transcript text, account details, or unredacted run and journey IDs. Keep IDs visible only long enough to correlate a run locally. Prefer the run-detail UI with the identifier cropped or covered in the recording.

The live evidence can change between rehearsals. Do not write a run's status, duration, or counts into the article as a permanent fact. Read the current result aloud only if it is appropriate to show.

## Run of show

| Time | Show | Say |
| --- | --- | --- |
| 0:00-1:30 | `/panoramic` | Panoramic View describes how work crosses boundaries. The flow contract says what should happen; run evidence shows what happened on one execution. |
| 1:30-3:00 | `/panoramic/catalog.json` and `bin/mp panoramic catalog` | The governance catalog describes durable systems, contracts, gates, ownership slots, and relationships. Individual runs stay in the operational store. |
| 3:00-5:00 | `bin/mp panoramic staged`, then `/panoramic/atlas` | Check how observed staged files map to logical maildir boundaries and configured intake roots. Explain that they have no journey until promotion. Then point out the broader ingress, egress, and cross-system surfaces. |
| 5:00-8:30 | `/panoramic`, then one selected run detail | Choose an existing journey that has a media-publication run and a `ztranscribe.v1` child run. Trace its ordered checkpoints. Name the contract version, ingress boundary, handoff, gate decision, terminal state, and any error point that is actually present. |
| 8:30-10:30 | `/panoramic/ztranscribe` | Show that transcription has its own contract and boundaries. Path A returns a fast transcript to media enrichment; Path B handles canonical post-publication transcription. The parent records the subprocess handoff without folding child execution into parent settlement. |
| 10:30-12:30 | The editorial and bleep gate section of the flow | Explain that configured F-word candidates retain confidence and word boundaries. High-confidence candidates can be bleeped; uncertain matches need an operator Bleep or Keep decision. Delivery copies are redacted while source media and source transcripts stay unchanged. |
| 12:30-14:00 | A publication journey's conditioning, upload, caption, playlist, and archive checkpoints | Show confirmed upload bytes progressing in 5 percent milestones. Explain that upload acknowledgment, visibility, caption sync, playlist membership, and archive closeout are separate facts. |
| 14:00-15:30 | Phalanx Duel rules and a deterministic replay example | Compare a replayable rules transition with a workflow spanning queues, transcription, human review, quota, and publication. Phalanx Duel is a comparison, not a Panoramic-instrumented component in this catalog. |
| 15:30-16:00 | Return to the catalog and discussion prompts | Ask what belongs in a durable inventory, what belongs in runtime telemetry, and which owner or steward is still missing. |

## Read-only CLI path

Use these commands when the UI does not expose enough detail. Select a journey locally and do not copy the identifier into the public article, stream overlay, or screenshots.

```sh
bin/mp panoramic catalog
bin/mp panoramic staged
bin/mp panoramic runs 10
bin/mp panoramic journey <journey-uuid>
bin/mp panoramic calibrate media-publication --flow media-publication.v3
bin/mp panoramic calibrate media-transcription --flow ztranscribe.v1
```

Calibration reports are observations, not automatic proof that an SLO is met. The configured policy file currently has no objectives. Keep sample counts visible and do not infer targets from one run or a mixed cohort.

The staged-path command is read-only. It verifies that a file exists under a configured root and maps it to a logical staged URI. It reports the intake-to-hydration handoff as the expected next boundary and marks promotion as not observed. It does not create a catalog asset, a Panoramic run, or a promotion event. Promotion itself creates the asset identity and records the handoff. Keep private filenames covered when screen-sharing.

The browser surfaces used in the walkthrough are:

- `https://media-pipeline.localhost/panoramic`
- `https://media-pipeline.localhost/panoramic/catalog.json`
- `https://media-pipeline.localhost/panoramic/atlas`
- `https://media-pipeline.localhost/panoramic/ztranscribe`
- `https://media-pipeline.localhost/panoramic/<run-id>`

## Evidence to point at

Keep the explanation tied to visible fields rather than a generic architecture pitch:

1. **Identity:** `journey_id` follows the work item; `run_id` identifies one execution; `flow_id` identifies a versioned contract. These names are related but not interchangeable.
2. **Entry:** the run's trigger and ingress boundary show what started the work and where it entered.
3. **Handoff:** the parent and nested transcription run keep distinct workflow identities while retaining the causal connection.
4. **Decision:** a gateway observation records the stable gate identity and decision. A hold is a valid off-ramp, not necessarily a crash.
5. **Exit or error:** point to the recorded terminal boundary, or to an immutable error occurrence if the selected run has one. Never invent a missing historical location.
6. **Governance:** use the catalog for stable definitions and responsibilities. Use Panoramic run and observation stores for execution evidence and high-frequency measurements.
7. **Publication progress:** confirmed bytes come from YouTube's resumable protocol and are sampled at 5 percent milestones. Session URLs and credentials are excluded. An upload acknowledgment does not assert public visibility or completion of the later caption, playlist, and archive steps.

## Rehearsal and fallback

Rehearse the route order without triggering work. Choose a complete journey with enough evidence to show the parent and child. If no suitable journey exists, use the contracts and catalog only, and say that the live run sample is unavailable. If a route fails, switch to the CLI for read-only evidence and record the route failure as a demo issue. Do not restart the service during the presentation.

If someone asks whether the system is self-describing, answer precisely: it has versioned flow contracts, gate identities, source locations, and runtime evidence. It does not yet resolve every governance role, the SLO policy is not populated, and exact source links remain limited by what has been published to the repository.

## Public source references

- [Panoramic View system map](../panoramic-view.md)
- [Panoramic View cartography](../audit/08-panoramic-view-cartography.md)
- [Governance catalog and Collibra-pattern gap analysis](../panoramic-governance-catalog.md)
- [Phalanx Duel canonical gameplay rules](https://github.com/phalanxduel/phalanxduel/blob/main/docs/gameplay/rules.md)
