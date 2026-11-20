---
id: doc-001
title: 'AI 8-Ball: Public Archive to Paired Video Series'
type: specification
created_date: '2026-11-18T13:21:00Z'
updated_date: '2026-11-19T01:28:00Z'
tags:
  - ai-8-ball
  - research
  - video
  - publishing
---
# AI 8-Ball: Public Archive to Paired Video Series

## Purpose

## Editorial Prime Directive

**BE INTERESTING. DO NOT BE BORING.** Within the Three Laws of Robotics and ordinary safety, respect, truthfulness, and privacy, the series should actively look for the vivid, surprising, specific, humanly resonant idea in the public record. Prefer a real tension, odd detail, unexpected connection across eras, memorable image or sound, unresolved question, or useful contradiction over a generic summary. Make a deliberate creative choice about what the viewer sees and hears; the audiovisual form should carry the thought, not merely decorate narration.

Interesting does not mean sensational, fabricated, manipulative, or forced. Do not overstate novelty, invent causation, turn a person into a prop, or withhold necessary context for a hook. When evidence supports several possible readings, make the strongest compelling reading legible as interpretation and show its evidence and limits. If a candidate is accurate but dull, keep searching the authorized archive for a more alive angle instead of publishing filler. If the archive cannot support an interesting treatment safely, hold it and draw again.

## Iterative discovery

Treat the serendipity question, research synthesis, writing prompt, and audiovisual grammar as evolving experiment inputs. Keep each draw reproducible with its seed, catalog snapshot, draw ID, model/provider, and prompt version. Compare outcomes across versions and retain concise notes about what felt vivid, generic, confusing, or unsupported. Improve prompts from observed results; do not claim novelty or learning that has not been evaluated. A prompt revision changes the experiment record, not the evidence standard.

Mike Hall has authorized use of his own likeness for this series. This is a narrow exception for Mike alone: a generated depiction must be clearly disclosed as AI-created and must not be presented as documentary footage or imply an event or action unsupported by source material. Do not generate or alter another real person's likeness. The current package storyboard defaults to abstract graphics and does not yet implement likeness generation; any use must be explicit in the shot plan and supported by the required screening and editorial checks. This permission does not authorize voice cloning.

Every rendered video carries a persistent, high-contrast on-video watermark identifying **Ramblin' & AImblin' · AI perspective** and **Mike Hall · just3ws · mike@just3ws.com**. The watermark is part of the rendered pixels, not metadata alone, remains visible in previews and thumbnails derived from the master, and must survive every export/re-encode. Package validation requires this exact series and owner identity; render validation holds if watermark artwork cannot be built or composited.

Build a repeatable, local-first toolchain that lets Mike, another human editor, or a compatible AI agent “shake the 8-ball” against an explicitly public archive and discover a source-grounded question worth exploring.

The machine proposes connections. It does not certify novelty or author personal intent. Mike Hall has explicitly authorized an unattended publishing experiment for the Ramblin' & AImblin' target; release may therefore be automatic only when a versioned policy passes every required evidence, privacy, rights, factuality, disclosure, pairing, and delivery check. Any ambiguity or failed check holds automatically. Automated decisions must never be described as human review.

The first sample article, [What the Interviews Noticed About Community Work](https://www.just3ws.com/ai/2026/11/18/what-the-interviews-noticed-about-community-work/), is a useful source-trail prototype. It is not yet an episode in the paired series.

## Recommended ownership

This is a cross-repository initiative, not a reason to move all editorial logic into the media service. Backlog in media-pipeline is the tracking home because the final delivery enters that service. Code ownership stays with the private authoring coordinator, just3ws.github.io, or media-pipeline according to the surface each task changes.

| Area | Responsibility |
| --- | --- |
| Private authoring coordinator | Scheduled draws, public-only retrieval, candidate research, evidence ledger, draft generation, review workbench, provider routing, and release manifest. It reads only an allowlisted public archive projection. The authorized unattended mode is limited to Ramblin' & AImblin' and must record exact-hash automated policy attestations. |
| just3ws.github.io | Public series home, canonical article per episode, AI disclosure, source citations, playlist/video links, and the existing TMI, PII, PHI, public-surface, and provenance review contracts. |
| media-pipeline | Remains the only YouTube delivery route; handles intake, transcription, editorial/publication gates, metadata, quota, playlist membership, upload, rollback, and lifecycle reporting. A target-scoped automation attestation may satisfy the series editorial decision only after explicit integration; global gates and other targets remain unchanged. It does not choose the thesis or query private context. |

The handoff between the coordinator and media-pipeline is a versioned **Episode Package**. Keep credentials, local paths, private notes, and general context-engine results out of the package. The currently implemented package, renderer, preflight, and media-pipeline gates still require human review; unattended publication is not active merely because it is authorized.

The reusable researcher and contributor instructions live in the [Ramblin' & AImblin' episode research skill](../../../../.agents/skills/ramblin-aimblin-episode-research/SKILL.md). It applies this public-source boundary without exposing private system paths or creating a second privacy rubric. The machine-readable [Episode Package v1 schema](../../../../docs/schemas/episode-package.v1.schema.json) requires explicit public visibility, stable source locators, claim evidence, article/script bodies and hashes, screening and review state, AI disclosure, and redacted hold reasons. Candidate artifacts retain separate automated scan and human TMI review states. Release-ready validation requires human verification records for factual claims; interpretation claims remain identified as interpretation. Approved release state also requires clear source, privacy, rights, artifact, and editorial gates.

## What the machine should surface

Each draw should make four things distinct:

1. **What the sources say:** dated source records, speaker attribution, transcript passages, and timecodes where available.
2. **What recurs or conflicts:** a pattern, tension, omission, or connection across the selected public sources.
3. **What the machine proposes:** a question or thesis, clearly marked as interpretation rather than fact.
4. **What remains unknown:** missing context, transcript uncertainty, rights questions, privacy flags, and the next verification needed.

That is the voice of the series: “Here is a connection I noticed in the archive. Here is the evidence. Here is where my interpretation starts.” It keeps the human meaning in view without pretending the model knows more than the record.

The final form is audiovisual. Ask: who has something to say through this process, and what should the audience see while they speak? Let real voices, images, documents, places, code, sound, pacing, and visual juxtaposition carry the inquiry. An unexpected edit or image can make an association felt, but it must not invent evidence or obscure where the association came from.

## Public-source and privacy contract

### Source eligibility

- Build a dedicated public-only source manifest from approved material: public interview records and transcripts, published articles, YouTube assets whose catalog privacy is explicitly public, and public GitHub repositories owned by Mike or just3ws. Include code, README and documentation history, releases, and issues/PRs only when publicly accessible and relevant.
- Give repository evidence stable locators: canonical repository URL, commit SHA, file path and line range, or issue/PR/release URL. Distinguish authored code from evidence that other people used it. Claims of external use need direct public support such as documentation, a dependent project, a cited issue, or a release record; stars, forks, and download counts alone do not prove use.
- Keep a repository and a code passage as separate review records. After a public repository is approved, a human can add a repository-relative path and line range at its immutable commit. That creates a new file candidate with its own rights decision. Fetch only the bounded, text-only excerpt from the fixed raw GitHub host after both repository and file eligibility are approved; scan before local storage or display, then bind audience-specific TMI review and model input to the excerpt hash.
- Preserve manually selected file candidates across catalog refresh while their parent repository remains public. A removed/private parent removes its file candidates. A changed repository HEAD never silently retargets an existing file source: its permalink, commit, path, and line range stay pinned.
- Do not query the general local context engine, private conversation archives, unpublished work, private or unlisted assets, private repositories, employer-controlled records, credentials, or personal notes for this series.
- A public source is eligible for review, not automatically eligible for reuse. Guest consent, rights, transcript confidence, and sensitive passages still matter.
- Treat transcripts as evidence with possible recognition errors. Important wording, quotation, attribution, and timecode claims must be checked against the recording. Prefer paraphrase over quotes.

### Reuse the existing just3ws guardrails

The just3ws TMI auditor, public-surface auditor, AI disclosure policy, and editorial gates remain authoritative. Do not create a second competing TMI rubric. Phase 0 verifies how to invoke the existing checks from the authoring/release workflow.

Add a source gate before model prompts and a final-artifact gate after generation:

- Run local, deterministic PII/PHI and source-classification checks before retrieval excerpts can enter any model prompt. Withhold flagged or uncertain passages and log only a redacted finding and source ID.
- Re-run the local privacy screen on every generated artifact before handing it to another model or agent. A writer's output can introduce sensitive details even when its evidence packet was clean; pass only screened text or a redacted hold onward.
- Never send PHI-shaped text, credentials, private source material, or raw personal context to a remote model. Gemini, OpenRouter, Codex, or any other fallback receives only the approved, screened public evidence packet.
- Run the existing just3ws TMI and public-surface reviews on the article and the same rubric on the script, final audio transcript, subtitles, title, description, thumbnail, and rendered frames. Screen media metadata for location and identifying details.
- A PHI or consent concern is a hard hold. A TMI flag is a context question for Mike: retain, generalize, reframe, or remove. Do not silently rewrite a disclosure or turn it into an inspirational lesson.
- Preserve the communicative essence with an author-approved intent note, separate from source facts. A private detail may be generalized only after review; it does not enter the generator first.

## The reusable “8-ball” toolchain

All contributors use the same versioned contracts, whether the contributor is Mike, a local model, Gemini, OpenRouter, Codex, or another agent.

### Query and investigation surfaces

Start with a CLI and a mobile-readable local workbench:

- **Draw:** choose a reproducible random seed or accept a human-written question; choose one or more public-source collections, eras, themes, and exclusions.
- **Query builder:** let a person or agent propose a corpus query, show the exact filters and selected source IDs, and rerun it without changing the corpus boundary.
- **Evidence view:** inspect each claim beside its transcript passage, speaker, timestamp, public URL, transcript confidence, and rights/privacy status.
- **Connection map:** show source-to-theme relationships, contradictions, prior coverage, and what the current public archive has not covered. Call the result “underexplored in the reviewed corpus,” never objectively new.
- **Candidate review:** compare alternate theses, ask for another draw, add a human observation, reject a source, or preserve an unresolved question.
- **Package preview:** read the article and scripts, inspect the storyboard and rendered video, and review titles/descriptions/links on a phone.
- **Release board:** show candidate, researched, privacy review, author review, staged, media-pipeline, paired-link verification, published, and held states with reasons.

Every run records a corpus snapshot, source IDs, query, random seed, schema version, model/provider, prompt version, reviewer decisions, and output hashes. Keep the log free of raw sensitive text. Make a run reproducible and inspectable without making prompts or machine-generated claims authoritative.

### Agent and provider contract

Define small stateless roles over the screened Evidence Packet:

- **Question proposer:** offers candidate questions and cross-source connections.
- **Evidence analyst:** produces a claim ledger and reports contradictions or missing support.
- **Episode writer:** drafts the article and primary short- or medium-length episode-video script from approved claims, with optional derivative Short scripts.
- **Independent verifier:** checks every factual claim, attribution, date, quote, source link, and policy flag.
- **Media packager:** renders approved scripts and metadata into the Episode Package.

An agent cannot mark its own claims verified, clear a TMI/PHI hold, alter the public-source allowlist, or publish. At release, every factual claim must have a human verification record; an interpretation remains labeled as such and cannot be converted into an unsupported fact. A human and any AI use the same packet schema and review states. Provider adapters should be replaceable. Prefer local retrieval, embeddings, and generation; inventory the current OPM/local model path first. Use Gemini or OpenRouter only as a screened fallback. Codex can assist in deliberate review and iteration; do not assume an interactive coding agent is a reliable unattended inference service.

### Episode Package v1

Each package should contain:

- stable episode ID, series slug, corpus snapshot ID, random seed, and schema version;
- question, proposed thesis, source list, rights state, and evidence coverage;
- a claim ledger marking each item as source fact, speaker/interviewer statement, host statement, paraphrase, or interpretation, with a public URL and exact passage/commit/file/line/timecode locator; factual claims stay unverified until a human verifier records a clear review;
- privacy and TMI review outcomes, AI disclosure level, and named human review decisions;
- article Markdown/frontmatter and planned permalink;
- primary short- or medium-length episode-video script and optional derivative Short scripts;
- visual/audio storyboard with a source-linked cue sheet for every real image, clip, code view, sound, and speaker voice, including time range, attribution, rights/consent status, transformation, and why it serves the episode question;
- article and episode-script bodies with exact SHA-256 values and separate automated pattern-scan and pending human TMI review records;
- local render settings, subtitles, final media hashes, thumbnail, and media rights notes;
- YouTube title, description, tags, source citations, AI disclosure, playlist, article URL, primary episode-video ID, and any derivative Short-to-episode related-video IDs;
- full lifecycle state and redacted hold reasons.

## Editorial and media format

For the pilot, one selected thesis produces:

- one AI-generated, source-linked article in the matching just3ws series;
- one short- or medium-length primary episode video, formatted for the story and viewing context;
- optional distinct derivative Shorts when the episode supports them; do not require three Shorts for every daily package;
- one playlist entry for the primary episode video and each derivative Short, with the just3ws series name matching the playlist name.

Build the video as an audio and visual experience, not a narrated article with generic B-roll. Mike explicitly authorizes clipping and stitching his public-facing videos with voiceover. Use real, relevant images, archival frames, documents, code, field recordings, and voices when their source context, rights, consent, and privacy allow. Explain in the storyboard what each image or sound contributes. Keep each speaker in their own context: no fabricated dialogue, false response, or edit that implies an endorsement they did not make. Guest rights and privacy remain subject to review. One or more distinct, attributed human voices may carry the video with new narration; do not clone a voice. Mike's own likeness may be used only under his explicit series-specific permission; generated depictions must be labeled as AI-created and cannot imply documentary footage or unsupported actions. Do not depict any other real person with generated imagery. Use original graphics or clearly abstract generated visuals when source assets cannot be cleared, and label generated material so it cannot be mistaken for archive. Disclose synthetic narration and use YouTube's altered or synthetic setting when required. Burn accurate captions and retain a subtitle sidecar. Avoid unlicensed music and scrub GPS/EXIF metadata.

Every AI-generated article and video says it is AI-generated or AI-assisted at the level that accurately describes its production. The article page cites the sources, links to the primary episode video, and lists any derivative Shorts. The episode video's YouTube description links to the article and playlist, and cites primary sources.

YouTube does not make URLs in Shorts descriptions or comments clickable. Give each derivative Short a clickable **Related video** link to its paired episode video. Link the episode video directly to the just3ws article. The just3ws episode page links back to the episode video and lists any derivative Shorts. This preserves a clear path in both directions without promising a direct external link from the Short. The related-video feature requires advanced feature access and a public or unlisted target. External links in long-form descriptions also require advanced feature access. Confirm both before the pilot:
- [YouTube link-sharing rules](https://support.google.com/youtube/answer/13748639)
- [Add a related video to a Short](https://support.google.com/youtube/answer/14075157)
- [Three-minute Shorts eligibility](https://support.google.com/youtube/answer/15424877)

### Paired release transaction

Cross-platform publication cannot be a literal atomic transaction. Use a recoverable release sequence:

1. Build the article and media privately. The video begins private or unlisted.
2. Assign stable just3ws and YouTube URLs, attach the playlist, and write both sides’ cross-links.
3. Verify the article page, YouTube description, playlist, Short-to-episode links, disclosures, and all citations.
4. Apply the TMI/PHI/public-surface gate and required human editorial approval.
5. Publish the article and video in a coordinated window. If a step fails, keep the remaining asset private/unlisted, hold the article draft, and report the incomplete pair.

The existing media-pipeline editorial and quota gates remain mandatory. No retry, schedule, or agent can bypass them.

The operator created the playlist on the currently configured `@whoistechcmty` channel and recorded its canonical title and stable ID in the media-pipeline target, Drive structure, and just3ws hub metadata. The channel rename is a fix-forward task: preserve the stable channel target and update branding after the rename is available. A noindex series hub is installed locally; episode pages and paired article/video releases remain to be built.

Failure handling is compensating, not atomic: if the video upload fails, do not publish the article; if the site deploy fails, keep the video private or unlisted; if a later check fails after either side becomes public, take the failed side back to draft/private or unlisted, record the release as held, and resume only after links and privacy checks pass.

## Headless experiment and cadence

The target is **at most one short- or medium-length episode video with its companion article per approximately 24-hour cycle**, independent of the field-notes playlist. Mike explicitly wants successful cycles to publish without per-episode approval so that the result can surprise him. A scheduler must not create catch-up bursts after missed cycles. It must be idempotent across restarts and retries, and routine successful cycles must not wait for human approval.

This authorization does not make the current pipeline headless yet. The schedule and autonomous release transaction remain unimplemented. Until then, existing human gates stay in force and no automation should claim a release is approved. The implementation sequence is:

1. Define a versioned, target-scoped decision contract with `automated` provenance, policy version, source/package/render hashes, machine-check results, timestamp, and stable reason codes. Never create a human reviewer identity for a machine decision.
2. Keep source eligibility explicit and revision-pinned. Previously approved public sources may be reused; private, unlisted, unpublished, employer-controlled, or unapproved sources remain excluded. A clean pattern scan is not a privacy clearance.
3. Independent verification must validate factual claims against cited evidence; the writer cannot verify its own claims. Interpretations remain labeled. Unsupported, conflicting, or uncertain claims cause a hold.
4. Apply just3ws TMI/PHI/public-surface checks to inputs and every generated artifact. Rights, guest consent, identities, voice attribution, synthetic-media disclosure, metadata, captions, thumbnails, and media frames must pass. No cloned voice, fabricated archive, or generated depiction of an identifiable real person other than Mike under his explicit series-specific likeness permission.
5. Bind each decision to exact content and output hashes. Any change invalidates prior attestations and restarts the checks. A stale/missing scanner, review policy, provider, or artifact is a hold.
6. Use local inference and bounded compute first. Remote fallback is permitted only with a configured finite budget and the same screened public-evidence input gate. Budget exhaustion is a hold, not a reason to request routine approval.
7. Publish through just3ws and the existing media-pipeline only. Require reciprocal links, disclosure, playlist identity, quota, and a resumable release record. If only one side becomes public, automatically return the article to draft/held and the video to private/unlisted.
8. Scope the machine decision to `ramblin-aimblin`; all other targets retain their configured human-review rules. Queue, identity, quota, and global publication protections remain active.

An uncertain check should quietly hold that cycle; it must not prompt Mike for routine approval or loosen a gate. A later scheduled draw can continue independently. The hold report should contain redacted reason codes and source IDs, not private excerpts or internal system details.

The pilot should exercise approximately 24-hour cycles and measure whether the daily target is sustainable. Each episode package contains one primary short- or medium-length video and its article; additional Shorts may be derived when the episode supports them. The author reviews queued packages on a phone. The editorial cadence is independent, while the current operational publisher still uses a shared target round-robin and shared YouTube quota. Track queue fairness and quota deferrals; daily dispatch priority or isolation is a separate implementation decision if the shared ring cannot support the target.

| Phase | Dates | Outcome |
| --- | --- | --- |
| 0. Product, boundary, and provider inventory | Nov 23–27, 2026 | Confirm channel/playlist target, public-source contract, current TMI check invocation, rights rules, supported local and fallback providers, and episode schema. |
| 1. Public corpus and evidence records | Nov 30–Dec 4 | Build the allowlisted corpus snapshot, stable source IDs, query filters, transcript/timecode locators, and claim ledger format. |
| 2. Query workbench and 8-ball draw | Dec 7–11 | Implement reproducible seeded draws, human queries, coverage map, alternate candidates, and mobile evidence review. |
| 3. Research, writing, and privacy review | Dec 14–18 | Create provider-neutral agent roles, factual-claim checks, AI disclosures, and reusable TMI/PHI/public-surface gates. |
| Holiday pause | Dec 21, 2026–Jan 1, 2027 | No new delivery commitment. Preserve notes and resume from the backlog. |
| 4. Local editing and render package | Jan 4–8, 2027 | Produce a phone-previewable short- or medium-length episode video and companion article, with captions, thumbnail, metadata, and hashes; derive extra Shorts when useful. |
| 5. just3ws series and paired-link release | Jan 11–15 | Create the playlist-matched series hub and episode template; verify reciprocal article/video links and any Shorts related-video path. |
| 6. Drive staging and media-pipeline handoff | Jan 18–22 | Write approved packages to staged Drive intake, then promote only the human-approved media to pending; preserve all existing pipeline gates. |
| 7. Headless pilot and daily target | Jan 25–29 | Complete an end-to-end paired release, then exercise five approximately 24-hour unattended cycles; document automated holds, false positives/missed risks, shared-ring/quota effects, failures, and revisions. |

Dates are planning targets, not appointments. If the source, rights, privacy, or link gate is unresolved, that phase ends in a documented hold.

## Success measures

- Every factual statement in a proposed article/script resolves to a source locator. Interpretation is labeled as interpretation.
- No private-context source enters retrieval, model prompts, packages, logs, or release artifacts.
- All privacy, rights, consent, factuality, disclosure, and policy uncertainty stops release; machine decisions and their evidence are recorded as automated and hash-bound.
- A human can reproduce a draw and inspect the exact evidence from a phone.
- Every published episode video and article links to its counterpart. Any derived Short links to its episode video; the article lists related Shorts.
- A failed deploy or quota hold cannot leave an unnoticed partial release.
- Measure useful review outcomes, source diversity, correction rate, and time saved. Views are a signal, not proof that the thesis was right.

## Decisions to confirm during Phase 0

Working defaults for planning:

- Channel identity: the current configured channel is `@whoistechcmty`. The expected channel rename is pending; keep the channel target stable and fix forward after it is available.
- Playlist and matching just3ws series name: **Ramblin' & AImblin'**. Playlist ID: `PLBL0frEzrqqQ`. The playlist is public; episode uploads default to unlisted pending the required editorial review. Use **The AI 8-Ball** as the name of the discovery mechanic or segment.
- Query strategy: seeded semi-random selection, balanced across under-covered eras and topics, with an explicit “ask a question” path.
- Playlist creation: complete on the current configured channel. The ID and description are registered in the target config; the Drive target directory and lifecycle folders are present. The noindex just3ws hub shell is installed locally. Phase 5 completes episode pages and reciprocal article/video/Shorts links.
- Pilot package: one article and one primary short- or medium-length episode video; additional Shorts are optional derivatives.
- Voices: Mike, invited speakers, or source-cleared archival voices may carry an episode singly or together. Keep speakers attributed and in context; no voice cloning or fabricated dialogue. Any synthetic voice must be disclosed.
- Release target: no more than one paired short- or medium-length video and article per approximately 24 hours, independent of field-notes cadence. Mike explicitly authorizes unattended release under the Ramblin' & AImblin' policy; uncertainty and mandatory safety/rights/factuality/quota gates hold automatically. The current implementation is still human-reviewed until the target-scoped policy and release transaction are completed.
- External fallback: Gemini/OpenRouter may receive only screened public evidence. Local inference remains the first route.

## Current platform constraints

The YouTube Help Center says URLs in Shorts descriptions and comments are non-clickable; Related video links are clickable in the Shorts player. Related video requires advanced feature access and a public or unlisted target. Three-minute Shorts are supported for eligible square or vertical uploads. Confirm current channel eligibility before selecting the publishing contract.

The YouTube Data API uses separate quota buckets and method costs can change. Before scheduling daily publication, verify the live pipeline ledger against current official quota documentation and retain its preflight/defer behavior:
- [YouTube Data API quota calculator](https://developers.google.com/youtube/data/determine_quota_cost)
- [PlaylistItems insert](https://developers.google.com/youtube/data/reference/rest/v3/playlistItems/insert)
