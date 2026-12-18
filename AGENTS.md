<!-- ═══════════════════════════════════════════════════════════════════════
     CURRENT FOCUS - last updated 2026-12-18
     Cold-start resume state, canonical for every agent tool. Whoever closes
     a session rewrites this block in place - step one, before the wrap-up.
     Backlog + git log are truth for exact task status / SHAs; if this block
     contradicts them, trust them and fix the block.

     PUBLICATION SAFETY: This block may become world-readable - keep
     it to "what content/feature is being built". Anything about employment
     status, targeting, or career narrative goes ONLY in the local deep
     handoff, never here.

       - TRANSCRIPT PROFANITY REVIEW, CONFIDENCE GATES & CONFIGURED BLEEPS (2026-12-18):
         Media enrichment uses the configured ztranscribe `max-accuracy` profile
         (`ggml-large-v3.bin`) and `--json-full` token confidence/timestamps. Bleep Chapel
         flags configurable profanity in editorial review, auto-bleeps configured F-words
         only above the confidence threshold, and requires an operator Bleep/Keep decision
         plus adjustable boundaries for uncertain and legacy VTT-only candidates. Delivery
         bleep/caption redactions use ephemeral upload copies; source media and original
         transcripts stay intact. Panoramic media-publication DAG records detection,
         confidence, operator review, bleep, and fail-closed render gates. See
         `docs/editorial-policy.md` and `docs/audit/08-panoramic-view-cartography.md`.
         Editorial-only holds #633, #639, #640, #643, and #657 were released with hash-bound
         Mike-said-so audit records after title/description treatment and are now published.
         Asset #656's eight reviewed F-word cues were bleeped with operator-confirmed boundaries;
         together with its one qualifying automatic bleep, the delivery has nine bleep windows and
         is published. Regression fixes removed an unsupported FFmpeg sine-source option and
         clear stale YouTube `publishAt` when changing scheduled private videos to public.
         Assets #658 and #659 also completed publication. The blocked UI shows titles and specific
         hold labels, and `mp blockages` reports profanity cue timestamps/confidence. F-word cue
         badges link directly to their review rows. Asset review shows a BLEEPED record tag and
         timestamp links only after a confirmed bleep-render event. Asset #660 is public with
         captions, and its canonical zdots ingest completed all stages after correcting UUID
         validation and the zdots publisher executable path. Both the media-pipeline service and
         zdots worker are healthy after their respective code reloads.

       - PENDING QUEUE CATALOG CLARITY (2026-12-18):
         The Pending column is catalog-status based, while the scanner claims eligible files
         directly from `pending/` into Hydrating. Already-cataloged assets in another lifecycle
         state are skipped to prevent duplicate processing. Asset #610 is processed; its same-name,
         same-size copy remains in `ramblin-amblin/pending/` and was left untouched for identity
         reconciliation. Dashboard empty-state and `docs/operations.md` now explain this behavior.

       - LOW-DIALOGUE RAMBLIN' & AIMBLIN' FIELD NOTES (2026-12-17):
         Curated public titles and descriptions for assets #641, #642, #644, and #645 from
         current six-frame visual descriptions, capture timestamps/media-format metadata,
         and passing stereo-track grades. Their original audio and sparse transcripts remain
         intact. Each has a hash-bound “Mike said so” override and no remaining publication
         guard. They are enriched and awaiting YouTube quota; the daily reset is 02:00 CT.

       - PANORAMIC FLOW PILLAR, BOUNDARY ENVELOPES, ERROR LEDGER & SUBPROCESS ISOLATION (2026-12-15):
         Implemented the 5 Panoramic View boundary and cartography upgrades across the pipeline:
         (1) Added `AddPanoramicFlowBoundariesAndErrorOccurrences` migration (`observation_uuid`,
         `boundary_role`, `paired_ingress_id`, `causation_id`, `boundary_uri`, `trace_id`, `span_id`
         on `panoramic_observations`; `ingress_id`, `terminal_observation_id`, `causation_id`,
         `ingress_boundary_uri`, `terminal_boundary_uri` on `panoramic_runs`; and immutable
         `pipeline_error_occurrences` ledger via `PipelineErrorOccurrence` and `PipelineError.record_occurrence!`);
         (2) Added `PanoramicFlowPillar` with 18 discrete flows and 5 intersection hubs achieving
         100% census coverage across all 23 jobs, 54 mutating HTTP routes, 4 GraphQL mutations, and
         2 MCP write tools (`bin/mp panoramic flows`, `ApplicationController#with_panoramic_http_pillar`,
         `Mutations::BaseMutation#resolve_with_support`, `MediaPipelineMcpServer`, `ApplicationJob`);
         (3) Added dual boundary coordinates (`PanoramicTrailService.record_effector!`,
         `sanitize_boundary_uri`) and async `panoramic_envelope` causation propagation across
         `ApplicationJob#serialize/deserialize`, `StagingPromotionService`, `ScanIntakeQueuesJob`,
         `HydrateMediaAssetJob`, `EnrichMediaAssetJob`, `PublishDispatchJob`, `PublishMediaAssetJob`,
         and `IntakeQuarantineService`;
         (4) Isolated `ztranscribe.v1` subprocess child runs (`PanoramicTrailService.run_subprocess!`)
         from parent publication settlement;
         (5) Updated `/panoramic`, `/panoramic/:run_id`, `/panoramic/atlas` (`docs/atlas/index.html`),
         `/panoramic/orbit`, `/panoramic/graph.json`, `docs/proofs/01_fk_dag_acyclicity.smt2`,
         `conformance_ledger.json`, and `proof_certificate.json`, with coverage in
         `spec/services/panoramic_flow_pillar_and_boundaries_spec.rb` and
         `spec/requests/panoramic_visualizations_spec.rb`.
         Verified: `bin/mp-lint` (13/13), `bin/mp-analyze dependencies`, `bin/mp-typecheck` (36/36),
         `bin/mp diagrams check`, `bin/mp verify-proof` (6/6 unsat), `rake docs:verify` (7/7 PROVED,
         delta=0), `rake docs:nist` (10/10 PASS), `bin/mp capabilities --check`, full `bundle exec rspec`
         (1003/1003), and restarted `com.just3ws.media-pipeline` (`200 OK`, fresh workers alive).

       - PANORAMIC SYSTEM AUDIT, /_DOCS PORTAL, Z3 PROOFS, GRAPHQL DATALOADER & NIST CONTROLS (2026-12-14):
         Fixed GoogleDriveWorkspaceService#write_cloud_file Errno::EDEADLK on dataless
         FileProvider placeholders, EpisodeWorkbenchService alternate-source fallback,
         EpisodeRenderBundleService title truncation/angle-bracket sanitization,
         EpisodeNarrationBundleService macOS say fallback, and EpisodeAutomatedArtifactReviewService
         Markdown fence stripping. Cleared #620/#629/#630, published #631 (CXGlsdHLaAU) and #632
         (KaFbK_QtGMI), reconciled Drive/YouTube drift, and set studio-workbench default_privacy
         to public. Built the development/test /_docs portal (Internal::DocsController) with 10
         audit chapters (docs/audit/), 21 compiled SVGs (docs/diagrams/rendered/), live mandoc
         man pages (docs/man/mp-audit.1), YARD portal, Pandoc HTML bundle, live PG telemetry,
         Ponytail Debt Ledger, GraphQL SDL Explorer, and NIST SP 800-53 / CSF 2.0 control plane
         (config/nist_controls.yml, NistComplianceService, 10/10 PASS). Added Z3 SMT-LIB 2
         generator and proof harness (lib/panoramic_view/, 7/7 PROVED, delta=0), rake
         docs:build|prove|verify|nist, additive PG query indexes (AddAuditQueryIndexes),
         GraphQL::Dataloader + cross-context queries (docs/schema.graphql), OpenAPI 3.1
         json_schemer contract specs, Tombstone dead-code gate (lib/tombstone.rb), SimpleCov
         branch coverage, actionlint in bin/mp-lint, and .agents/skills/panoramic-system-audit/SKILL.md.
         Built the 3D Panoramic Orbit & Journey Sequencer (/panoramic/orbit, /panoramic/graph.json,
         PanoramicOrbitTopologyService) with Path A vs B divergence comparison, sequence playback,
         Follow Camera, 3D Latency Heatmap, live gate pass-through stats, SSE pulse, Cmd+Shift+K
         docs/diagram/3D navigation, and 180-to-1 batched PanoramicCalibrationService SQL.

       - PUBLISH-LANE RECOVERY, PECHAKUCHA PULL, SCMC CURATION & SYNTHESIS BUNDLE (2026-12-02):
         Fixed orphaned `publishing`/`uploaded` deadlock in `PublishDispatchJob`
         (`reconcile_orphaned_publish_assets!`) and stale conditioned-session 400
         size-mismatch on retry in `PublishMediaAssetJob` (`stale_conditioned_upload_session_cleared`).
         Updated Cockpit `Ready / quota wait` and `Publishing` cards (`_tab_queue.html.erb`,
         `_scripts.html.erb`) to show `title` above `filename`.
         Built `bin/mp-pechakucha-pull` (wired into `bin/mp`, `man/man1/mp-pechakucha-pull.1`,
         and `PipelineInquiryService.capabilities`) and staged/enriched Mike's 2013 PechaKucha (#593).
         Added `episode-synthesis-bundle` skill/playbook + `docs/specs/synthesis-bundle-experiment-plan.md`,
         synthesized `2026-11-30-angine-de-poitrine.bundle/` into #594 (`1920x1080`),
         curated `Angine de Poitrine with zouz - 2026-11-30` (`PLaoHNywA8owE`, public) and
         10 SCMC videos into `UGtastic Marginalia` (`PLCun5kLIQkSQ`), and archived/transcribed
         `q-zss3t-uIE` into `_external_archive/scmc/` and `just3ws.github.io`.

       - MORNING PIPELINE SNAPSHOT (2026-11-30 05:07 CST):
         The report preview tallied 13 UGtastic YouTube deliveries since 06:00 CST
         November 29, including five RailsConf interviews after today's quota reset.
         Both workers were alive. The live API showed 7,426 YouTube units remaining,
         no quota waits, 12 enriched, one pending (#559), and one hydrating (#513).
         Editorial holds #494 and #505 and silent source failure #457 remain open.

       - UGTASTIC ARCHIVE RECOVERY AND WAYBACK WRITING RESTORATION (2026-11-29):
         The expanded reconciliation probed 1,008 vault media files and
         checked historical IDs against the authenticated channel and site.
         Wave 1 assets #551-557 are public, and their interview pages,
         transcripts, and seven YouTube IDs are published in just3ws.github.io.
         Restored 17 Mike Hall UGtastic posts, eight James Chesters written
         interviews, and Sean Massa's essay from the local Wayback corpus.
         CareerOS indexes 227 publications. The forensic matrix reclassifies
         three Chesters interviews from lost video to written interviews; only
         Dan Rose (WebVisions 2013) and Mike Lee (GOTO Chicago 2014) remain
         confirmed lost videos. Chet Hendrickson and Ron Jeffries, Update #1,
         Update #2 linkage, and seven anonymous/raw vault files remain open.
         Media-pipeline commits `f0b2d7c` and `77ad6ed` and site commits
         `e56fc86`, `3091abc`, and `bf7831b` are pushed to their respective
         branches. See `docs/specs/ugtastic-lost-media-matrix.md` and the local
         handoff for evidence and resume steps.

       - NIGHT 2 COMPLETION, ASSET #512 RECOVERY, PHALANX 33/33 SYNC & JUST3WS PLAYLIST AUDIT (2026-11-28 09:18 CST):
         Night 2 published 21 enriched videos with 0 YouTube API errors (`processed`: 454 -> 475,
         9,736/10,000u, 264u remaining), pulling `#546` (ep-33) and `#547` (3-min demo) forward from
         Night 3 so all 33 Phalanx Duel tutorials + demo are live and `MP-009` AC #3 is unlocked.
         `YoutubeDatalakeSyncJob` synced 42 playlists / 460 owned videos (8,725 views, +100/24h) and
         auto-created `The Sound Above: Companion Conference Talks & Keynotes` (`PLcScjeWvM7NA`).
         Diagnosed `#512` (`VID_20261121_095232.mp4`) HTTP 400 size mismatch (`FieldAudioConditioningService`
         skipped conditioning when resuming an existing upload session URL), cleared the stale session URL,
         and reset `#512` to `enriched` alongside `#548` (2 videos, ~1,002u for Night 3 `2026-11-29 02:00 CT`,
         leaving ~8,900u spare). Evicted 21 settled Drive files (`49.42 MB`); total `media-pipeline` local
         footprint is ~3 GB (`#512` holds 1.15 GB until published).
         Cross-verified playlist distribution and title/description normalization against `just3ws.localhost`
         (`just3ws.github.io/_data/interviews.yml` + `video_assets.yml`) and updated
         `docs/specs/public-playlist-cleanup-and-reassignment-plan.md` and
         `docs/specs/overnight-publishing-and-cleanup-plan.md` with 4 newly found missing conference
         interviews (`NbeAYnAgURU`, `Bp2lAiqGEMk`, `pOl23zYt_Nw`, `KJQcItcowbs`), 1 misfiled SCNA 2012
         duplicate in SCNA 2013 (`dDtdxSmfwtE`), 2 missing community interviews (`RaCRLFLgbR4`, `Mn2T9LUsA1M`),
         verify-first edge cases (`PeyzIoZh6tw`, `D8KqeuEBhvc`), and title/description normalization guardrails.
         Synced `phalanxduel/site` to 33/33 live tutorials (`./bin/sync-tutorials`), fixed YAML colon in
         `guide.md` and redundant `require "pathname"` in `spec/spec_helper.rb`; Jekyll, RSpec (5/5),
         HTML-Proofer (40 routes), and RuboCop all pass (uncommitted for 1Password-signed commit).

       - DOCS-AS-CODE VISUALIZATION & CANONICAL MONOGRAPH PUBLISHING (2026-11-27 18:22 CST):
         Implemented four off-hot-path docs-as-code visualization and publishing integrations:
         (1) D2 topology generator (`PanoramicD2Renderer`, `bin/mp-diagrams build|check`) compiling
         `config/panoramic_flows/media-publication.v3.yml` and `ztranscribe.v1.yml` into tracked
         `docs/diagrams/*.d2` and `*.svg` with CI freshness verification in `.github/workflows/ci.yml`;
         (2) Graphviz DOT lineage & batch DAG exporter (`PipelineLineageGraphService`,
         `bin/mp-diagrams lineage|batch`);
         (3) Typst PDF + Pandoc EPUB3 canonical transcript & oral-history monograph publisher
         (`TranscriptMonographExporter`, `templates/typst/transcript.typ`, `bin/mp-export transcript|monograph`),
         strictly excluding quarantined or unapproved AI drafts;
         (4) Markmap interactive episode chapter/topic mind map exporter (`EpisodeMindmapExporter`,
         `bin/mp-export mindmap`, `markmap-cli` devDependency in `package.json`);
         (5) Formal mathematical proof of Panoramic View (`docs/panoramic-view-formal-proof.{md,typ,pdf}`)
         and machine-checked Z3 SMT-LIB2 proof suite (`docs/proofs/panoramic_view.smt2`, `bin/mp-verify-proof`,
         6/6 `unsat` obligations + YAML gateway decision-totality model checks), wired into
         `PipelineInquiryService.capabilities`, `Brewfile`, `bin/mp`, and `.github/workflows/ci.yml`.
         Verified live exports against processed catalog Asset #550 (SVG lineage, SVG batch, Typst PDF,
         Pandoc EPUB3, Markmap HTML), 12/12 `bin/mp-lint` gates, 36/36 `bin/mp-typecheck`, and full RSpec.

       - INQUIRY MCP/CLI, SOVEREIGN YOUTUBE DATALAKE, QUOTA OPTIMIZATION & OVERNIGHT PLAN (2026-11-26 23:35 CST):
         Built the shared `PipelineInquiryService`, upgraded `MediaPipelineMcpServer` (18 tools,
         11 resources, 3 prompts, JSONL inquiry logging to `log/mcp_inquiries.jsonl`), added
         `bin/mp-inquire` (`mp ask`), `bin/mp-capabilities` (`GET /api/capabilities`,
         `/.well-known/media-pipeline-capabilities.json`), and `bin/mp-datalake`
         (`status|sync|seed|drift|plan|taxonomy|export`).
         Eliminated redundant 50-unit `YoutubeClient#set_video_privacy` writes (0-unit no-op
         short-circuit + `part=status`-only updates), added cross-process `Rails.cache`
         read-through + write-through persistence, batched `EphemeralityService` and
         `SyncValidatorService` reads, and added 403 cooldown recording + `remaining_units`
         guards (`8635a49`).
         Shipped PostgreSQL YouTube datalake (`youtube_videos`, `youtube_video_snapshots`,
         `youtube_playlists`, seeded 431 published videos at 0 API units, `490aadd`), quota-aware
         multi-day `YoutubePublishPlannerService` + drift audit (`bc792bf`), cockpit **Datalake
         & plan** tab (`b9735fa`), daily `02:15 CT` `YoutubeDatalakeSyncJob` (`8895a6e`),
         `MP-008` 3-tier `YoutubePlaylistTaxonomyService` (`912f96f`), and cross-repo export
         (`aad8e54`).
         Synced `the-sound-above` locally to `default_privacy: public` (`bin/mp sync`).
         Restarted `com.just3ws.media-pipeline` (`PID 59345`, `/up` 200 OK, 2/2 fresh Solid Queue
         workers ALIVE, `youtube_datalake_sync` confirmed registered in `SolidQueue::RecurringTask`).
         Documented the adaptive publishing-first overnight plan in
         `docs/specs/overnight-publishing-and-cleanup-plan.md` (Priority 1: drain 42 enriched
         videos across 3 nights; Priority 2: 02:15 CT ~25u datalake sync; Priority 3: approval-gated
         `MP-008` and `PLVcmLmfz2uyA` cleanup from spare quota, with `P3c` ephemerality guardrails).

       - LIVE PUBLICATION QUEUE RECHECK (2026-11-26 07:11 CST):
         Web health returned 200 and both workers had fresh heartbeats. The
         status API reports pipeline state BLOCKED with no stalled assets;
         publication quota is depleted (10,057/10,000 units, 0 remaining),
         expected to reset at 02:00 CST November 27. Queue: 42 enriched (35
         Phalanx Duel, 7 Ramblin' & AImblin'), 1 hydrating, 2 editorial
         blocked, 1 failed, and 435 processed. Phalanx #514 is public; #515–547
         and Short #548 await quota. Shorts #549–550 are enriched and await
         quota. Hydration #513 is deferred with zero bytes received. The two
         editorial holds (#494, #505) and silent failed source (#457) remain.

       - PHALANX DUEL GUIDE RELEASE AND SHORTS REVIEW (2026-11-26):
         Verified 34 updated masters, including 33 hash-bound tutorial bundles. Preserved
         the staged producer originals and earlier uploads. Queued assets #514 through #547
         under distinct release filenames with public metadata and the supplied captions.
         Audited the titles, repaired two broken companion links, and verified episode order
         in the dispatcher. All 34 reached enrichment without a hold. YouTube confirmed
         public visibility, companion description, and playlist membership for episode 1
         (#514). The remaining releases follow the single-worker lane and daily quota.
         After operator approval, queued three Shorts (#548 to #550) with source provenance
         and captions. All enriched with good AV grades. Field derivatives use bounded
         sections of the public editions, leaving full archived masters online-only.
         Quota is exhausted until 02:00 CST on November 27. Updated titles for #494 and
         #505, which remain in review for editorial and audio follow-up.

       - PIPELINE HEALTH RECHECK (2026-11-26):
         Intake, publication dispatch, and the scheduled morning report completed.
         Three assets reached cloud archive closeout after the quota reset. At 06:08 CST,
         4,209 YouTube units remained. The web status endpoint answered twice and timed out
         once during the check. Two editorial holds (#494 and #505), one failed silent
         source (#457), 34 staged Phalanx bundles, and 10 historical failed executions remain.
         #494 and #505 retain stored per-asset review requirements. The publish guard found
         no recorded approval for either when dispatch resumed.

       - PIPELINE FIX-FORWARD AUDIT (2026-11-25):
         Daily report generation now returns the winning same-date snapshot when concurrent
         generators collide. Publication dispatch excludes historical failed job executions
         from its in-flight limit. Asset-level editorial review flags and prior holds survive
         target default changes. An exact-recording waiver ceases to clear review if its
         evidence changes. Recurring clip discovery skips an unconfigured target and limits
         sources to public catalog assets with a video ID.
         The interrupted private episode cycle was marked held after its window expired.
         Four historical media job failures were superseded by later work, and both report
         failures already had a saved report. The seven failed executions remain as evidence.
         All 827 RSpec examples, 12 lint gates, and 36 type contract checks passed.
         Deduplicated intake roots and removed redundant alias enumeration from status and
         quota scans. After service recycle, /up and worker heartbeats are healthy, but web
         status and recurring filesystem scans still wait in native directory opens.
         The CLI sees 34 staged, 13 enriched, one failed, and 428 processed at zero quota.
         Resolve the service-context File Provider wait before relying on post-reset dispatch.
         Of 34 staged Phalanx Duel masters, 22 have catalog filename matches with different
         SHA-256 hashes (18 processed and four enriched), and 12 have no filename match.
         The later recordings remain staged pending a replacement decision.

       - PUBLISHING QUEUE HANDOFF AND HEALTH SNAPSHOT (2026-11-25):
         The morning report and unified operator queue have a specification and plan.
         Ordering, optional not-before timing, report delivery, metadata scope, and migration
         remain design decisions. The existing report and dispatcher still own their paths.
         Playlist review, synthetic-media disclosure, and staging changes are in the working
         tree. Preserve them and verify the combined diff before committing.
         At 23:16 CST the web app and both workers were healthy. The catalog showed 34
         staged Phalanx Duel bundles, seven enriched assets waiting for YouTube quota,
         one hydrating asset, one failed asset (#457, confirmed silent), and 428 processed.
         Mission Control showed seven failed job executions to reconcile separately.
         Review old versus replacement Phalanx assets before promoting the staged batch.
         Ramblin' & AImblin' remains in private recurring staging pending the five-cycle
         pilot and cadence decision. See MP-004.08 and MP-005 in Backlog.

       - PLAYLIST EDITORIAL CONTROL IMPLEMENTATION (2026-11-24):
         Added `bin/mp review list`, `inspect`, `clear`, and `batch`. Batch previews by default
         and applies only to eligible assets with passing reviews. The release service verifies
         source identity, resumes interrupted queue moves, and dispatches publication after commit.
         The six-tier policy covers all nine targets and preserves explicit editorial holds.
         Tier 1/2 enrichment accepts trusted signed sidecars bound to media, captions, and title
         after a current AV grade passes. Tier 3 retains its exact-hash release policy.
         The operator authorized scoped editorial exceptions for 22 Phalanx Duel and 10 Chicago
         Code Camp recordings. All cleared editorial review. Thirteen and four, respectively,
         were processed before the remaining budget fell to 126 units for a 501-unit publish.
         Retried the affected pruned jobs and restored the media worker after system sleep.
         Restored the verified Ramblin' & AImblin' Drive index, completed paired release for
         asset 466, and moved two verified duplicate intake copies aside. Existing AI releases
         require their paired article and current evidence before public visibility changes.
         See `docs/specs/playlist-editorial-control-levels-specification.md` for the release contract.

       - SOLIDQUEUE MISSION CONTROL FAILED JOBS TRIAGE AND CLOUD-STAGING RESILIENCE (2026-11-23):
         Evaluated and reconciled all 20 failed executions on Mission Control (`https://media-pipeline.localhost/jobs/failed/jobs`):
         (1) 10 stale `ProcessPrunedError` entries (assets #334, #445, #446, #453 already processed; #467 in editorial hold; recurring jobs);
         (2) 8 `ScanIntakeQueuesJob` `NoMethodError: undefined method 'unique_intake_roots'` entries from in-flight deploy during commit `2b20a5b`;
         (3) 1 `DailyActivityReportJob` `Errno::EPERM` during physical directory rename `whoistechcmty` -> `just3ws-mike` (report #18 regenerated 3m later);
         (4) 1 `ClipMontageExtractJob` `Errno::EDEADLK` from `FileUtils.cp` on dataless APFS cloud file.
         Hardened `ClipMontageBuilderService` to detect cloud-backed and dataless files, stage via `media_pipeline_coordinated_copy.swift`,
         chunk stream non-cloud files, and raise `MediaStaging::StagingDeferred` on FileProvider/APFS lock delays.
         Updated `ClipMontageExtractJob` to catch `MediaStaging::StagingDeferred`, logging a warning and retaining the manifest in queue.
         Hardened `PipelineStatusService.staged_card_payloads` to catch `SystemCallError` on staging directories.
         Cleanly discarded all 20 obsolete failed jobs via Mission Control ActiveJob API; verified `/jobs/failed/jobs` reports 0 failed jobs.
         Full verification green: 812 RSpec examples passed (0 failures), 12/12 `bin/mp-lint` gates passed (0 Brakeman warnings, 0 em dashes).

       - AUTOMATED AV QUALITY GRADING, EDITORIAL HOLD RATIONALE, AND SYSTEM-ONE REVIEW TRIAGE (2026-11-23):
         Built and shipped `VideoAutoGradeService` with step 5.5 hook in `EnrichMediaAssetJob`
         and cockpit card in `app/views/media_assets/show.html.erb` (`4b8f291`, `57d36ad`).
         Grader executes quota-free local `ffprobe` + `ffmpeg -af loudnorm` analysis, scoring
         video (resolution, codec, fps), audio (tracks, sample rate, EBU R128 integrated LUFS,
         true peak, LRA), and transcript density (WPM, word count, cue count). Enhanced
         `VideoAutoGradeService` and the cockpit view to explicitly itemize *why* an asset was
         held back for editorial review (target policy gates requiring human consent/rights/quality
         clearance, AV quality warnings such as true peak clipping risk, and title review gates).
         Resolved false `quarantine_operator_review` alert by adding `editorial_review_hold` to
         `PipelineClassifierService::ERROR_ACTIONS` and `ERROR_MARKERS`, rendering an amber
         Operational Review Gate notice rather than a fatal crash triage block. Backfilled and
         verified Asset #468 (`VID_20261120_081133.mp4`, true peak +3.82 dBFS) and Asset #493
         (`The Sound Above Ep 1: Sergio Pereira & Chicago Alt.NET`, -23.5 LUFS). Full verification
         green: 811 RSpec examples passed (0 failures), 12/12 `bin/mp-lint` gates passed (0 Brakeman
         warnings, 0 em dashes). Commits pushed to `origin/codex/ui-activity-first`.

       - OFFICIAL @JUST3WS-MIKE CHANNEL & STORAGE ROOT CONSOLIDATION (2026-11-22):
         Consolidated Mike Hall's official YouTube channel handle and storage
         directory root from `whoistechcmty` (`@whoistechcmty`) to `just3ws-mike`
         (`@just3ws-mike`, channel name `Mike Hall`), preserving UGtastic and
         WHOIS Tech Community as historical project provenance under Mike's
         canonical `just3ws` identity (while `@just3ws-archive` retains the
         legacy `/user/just3ws` archive account). Renamed the physical intake
         and Google Drive root `~/ai/media-pipeline/whoistechcmty` ->
         `~/ai/media-pipeline/just3ws-mike`, re-anchored all 195 `MediaAsset`
         `file_path` rows and all 9 `MediaTarget` `channel_handle` rows in
         PostgreSQL to `just3ws-mike` / `@just3ws-mike`, updated
         `TargetSyncService` to persist `channel_handle`, and regenerated the
         Google Drive Mobile Cockpit (`just3ws-mike/README.md` + `index.html`,
         `0` drift, `0` orphan sidecars). Aligned YouTube channel, project
         playlists (`PLNtb969T2-l0`, `PLBL0frEzrqqQ`, `PLHsdpV47tSqk`,
         `PLVcmLmfz2uyA`, `PLKPAHha6I990`, `PLHenvAZhJjHo`, `PLFRktsUF3P4o`,
         `PLCun5kLIQkSQ`), GitHub Sponsors, and Patreon (`patreon.com/c/just3ws`)
         across `media-pipeline`, `just3ws.github.io`, `just3ws/just3ws`,
         `phalanxduel/site`, `phalanxduel/game`, `just3ws/ccs`, `just3ws/dehum`,
         `just3ws/ztranscribe`, and `zdots`.

       - GOOGLE DRIVE & WORKSPACE CONTROL PLANE, MOBILE DOSSIERS, NOTEBOOKLM CORPUS, AND SSD EVICTION (2026-11-22):
         Audited and reconciled the Google Drive / Apple FileProvider topology
         (`GoogleDriveWorkspaceService`, `GoogleDriveClient` v2, `bin/mp-drive`):
         fixed a latent `YoutubeQuotaService.unblock_maildir_queues!` bug that
         swept editorial/title-held files out of `blocked/` back into `pending/`
         every 60s; deduplicated `PipelineConfigService.unique_intake_roots` by
         `File.realpath` so the `My Drive/ai` Drive shortcut is never double-
         scanned; added `"enriched"` to `REQUIRED_QUEUES` and expanded
         `MediaAsset::COMPANION_EXTENSIONS` to include `.vtt`, `.manifest.json`,
         `.metadata.json`, and `.card.md`. Reconciled all 56 misplaced video
         assets (`24` blocked into `blocked/`, `13` duplicate into `duplicates/`,
         `19` canceled into `canceled/`) and 138 companion/orphan sidecars (`0`
         drift, `0` orphan sidecars), adopted stray `My Drive/VID_20261116_063721.mp4`
         into `ramblin-amblin/staged/`, generated 48 mobile `<stem>.card.md`
         Share & Review Cards, channel root `whoistechcmty/README.md` +
         `index.html` mobile cockpit, and 7 per-series NotebookLM / Gemini
         transcript anthologies in `whoistechcmty/_notebooklm_corpus/`.
         Reclaimed `940.8 MB` of local NVMe storage via macOS
         `FileManager.default.evictUbiquitousItem` (`mp drive evict` + automatic
         post-publish eviction in `PublishMediaAssetJob`). Authorized dedicated
         OAuth token `~/.config/just3ws/google_drive_oauth.json` (`drive`,
         `documents`, `spreadsheets` scopes on `http://localhost:8080`).

       - ARCHITECTURAL CONSOLIDATION, AOP SEAMS, DRIFT GUARDRAILS, AND ZTRANSCRIBE.DOCTOR.V1 (2026-11-22):
         Consolidated cross-cutting configuration, binary resolution, and private
         persistence seams (`2b20a5b`): centralized `ffmpeg_bin`, `ffprobe_bin`,
         `public_surface_scanner_path` (15 services + `config/application.rb`),
         `site_build_root`, `context_engine_*`, `dry_run?`, and `apfel_chat_url`
         in `PipelineConfigService`; extracted the `PrivateJsonStore` AOP mixin
         across all 6 private atomic JSON stores and centralized `Ramblin' &
         AImblin'` paths/policies/voices in `EpisodeConfig`; retired dead
         OpenObserve and phantom `media_enrich` queue config; fixed `mp-status`
         exhausted quota display and `mp-query` `hydrating` parity; added CI
         Gate 12 in `bin/mp-lint` to prevent configuration and binary drift.
         Adopted `ztranscribe doctor --json` (`ztranscribe.doctor.v1`, including
         `binaries.diarize`) in `ZtranscribeSubsystemHealthService` and aligned
         `config/panoramic_flows/ztranscribe.v1.yml` to port `11500` (`c7cef28`).
         Full verification green: `bin/mp-lint` (12/12 gates, 0 Brakeman
         warnings), `bin/mp-typecheck` (36/36), `bundle exec rspec` (797/797).

       - CLIP-MONTAGE TOOLCHAIN, STRATEGY C AUDIO CONDITIONING, AND PAIRED RELEASE ROLLBACK (2026-11-21):
         Built and deployed the archive-wide clip-mining and vertical Shorts
         montage subsystem (`ClipMontageBuilderService`, `ClipMontageDiscoveryService`,
         `ClipMontageExtractJob`, `bin/mp-clip-montage`, `docs/clip-montages.md`):
         supports catalog VTT search + 15-year `just3ws` UGtastic/Coderwall archive
         search (`--archive`/`--all`), deterministic seeded AI discovery via
         `EpisodeAgyProvider` with fail-closed DB/VTT validation, auto-pillarbox
         `16:9` blurred framing (verified on `studio-workbench` `#401`), auto-wrapped
         2-line headers, VTT boundary contraction cleanup, guest-attribution
         provenance (`guest_review_required`), and a daily `7am America/Chicago`
         extraction schedule (`clip_montage_extract_cycle`) with 7 queued Shorts.
         Added `FieldAudioConditioningService` (`MP-007` Done, Strategy C
         `broadcast_level` default, lossless `-c:v copy` derived upload copy for
         `ramblin-amblin`). Fixed `zdots-brain` Ruby 4.0.10 self-heal canary
         (`dotenv`) and privacy-safe `CanonicalTranscriptionEnqueueService`
         failure logging. Audited Backlog.md (`MP-003`, `MP-004.01`, `MP-006`,
         `MP-007` Done); confirmed `#457` (`MP-005`) is a genuine silent video
         (1 stream video-only via `ffprobe`); implemented resumable paired
         `just3ws.com` + YouTube release transaction and cross-system rollback
         (`EpisodePairReleaseStore`, `EpisodePairReleaseService`) for `MP-004.06`
         / `MP-004.08` (recurring schedule remains `private` pending 5-cycle pilot).

       - RAMBLIN' & AIMBLIN' AGY SHORTS, DITKO/PD MONTAGE, AND 13H STAGING CADENCE (2026-11-20):
         Upgraded the automated Ramblin' & AImblin' pipeline on Ruby 4.0.10
         (Brakeman 8.1.1, 0 warnings) with: opt-in `agy` CLI structured JSON
         provider (`EPISODE_LLM_BACKEND=agy`), two-voice Archivist/Skeptic local
         macOS neural TTS (`macos:Zoe (Premium)` + `macos:Daniel (English (UK))`)
         with `config/episode_pronunciations.yml` TTS mapping, Steve Ditko /
         Kirby Ben-Day halftone fractured-portal hybrid montage backed by a
         curated local PD/CC0 vault (5 NASA `PD-USGov` visuals) and content-
         addressed Google Drive asset archive (`whoistechcmty/ramblin-aimblin/assets/`),
         burned-in safe-zone ASS captions, integrated Shorts closing credits,
         EBU R128 loudness + FFmpeg `blackdetect` visual sanity QC, "Vinyl Liner
         Notes" full-disclosure YouTube descriptions, and a prime `every 13 hours`
         private staging cadence (`ramblin_aimblin_episode_cycle`, persisted in
         `config/com.just3ws.media-pipeline.plist` with `EPISODE_AUTO_PREWARM=true`).
         Two live end-to-end `agy` episodes succeeded and staged privately:
         (1) Anchor *"Nine Steps to Fix One Field: The 2009 db4o Rebellion"*
         (`2026-11-20T13`, processed as catalog asset `#464`) and
         (2) 99.45s vertical Short *"Written Up for Fixing the Keyboard"*
         (`2026-11-20T15`, 4 NASA PD images, 2 neural voices, Vinyl Liner Notes,
         visually inspected keyframes). Follow-up polish fixed closing-beat
         credits/caption overlap, stripped `Archivist:`/`Skeptic:` prefixes from
         TTS and burned-in captions, and deduplicated liner-notes locators.
         Recurring runs remain `privacy: "private"` until `MP-004.08` paired
         `just3ws.com` release and rollback criteria are completed.

       - AUDIT BACKLOG AND REPOSITORY CHECKPOINT (2026-11-20): The live
         operational audit found healthy services with one operator-review
         warning, 13 blocked assets (10 editorial, 3 title), one failed
         no-audio asset (#457), and 384 processed assets. MP-003 records the
         surface-count caveat and period-report discrepancy for follow-up.
         MP-005 tracks #457's technical failure separately from its editorial
         hold; no bypass or retry was performed. MP-006 tracks stale operator
         and auditor override guidance. MP-004's unattended schedule remains
         disabled pending its paired-release, rollback, and five-cycle pilot
         criteria. Repository checkpoint commits `130ccd4` and `cbea085` are
         pushed; full RSpec (756 examples) and `bin/mp-lint` pass. Local
         Graphify interpreter/learning caches remain untracked.

       - EPISODE AUDIOVISUAL DESIGN AUDIT (2026-11-19): The current render
         path uses one eSpeak NG `en-us` voice, static citation-card scenes,
         and synthetic narration. Voice is schema-locked; automated review
         clears media checklist items without actually listening to audio or
         reviewing frames. A more expressive FOSS voice and source-specific
         animated collage are feasible, but require an audition step and
         evidence-based media review before unattended release.

       - VERTICAL THREE-MINUTE AI SHORTS (2026-11-19): The daily AI media
         cycle now requests vertical Short renders rather than landscape
         anchors. The renderer and automated technical-media gate accept
         15–180-second vertical 1080p Shorts, with format-aware dimensions and
         duration checks. Seeded Ken Burns movement gives each still-card or
         source-image beat a reproducible drift direction. Focused renderer,
         automated-review, and daily-cycle specs pass (20 examples). Automatic
         source screenshot/clip selection, collage, richer sound and voice
         treatments, and actual frame review remain open improvements.

       - LAST-KNOWN SOURCE LOCATION ACTION (2026-11-19): Asset detail pages
         show a prominent source-location card with the recorded path and a
         POST-only Show in Finder action. The action accepts no path parameter,
         restricts resolution to configured intake/staging roots, and opens the
         nearest existing folder when the file is missing. Online-only File
         Provider items are revealed without forced hydration.

       - TRANSCRIPT CORRECTIONS (2026-11-19): Corrected four Ramblin' &
         Amblin' catalog records for the Chicago station name Ogilvie,
         corrected the context-specific “the L” transcription and “back
         steering” wording, and recorded content-free correction events with
         transcript hashes. Added the station-name and train-context guidance
         to the media metadata curator skill. The current YouTube caption
         integration inserts tracks and cannot safely replace an existing one;
         remote captions were left unchanged.

       - DAILY EPISODE CYCLE AND OWNED-REPOSITORY RIGHTS (2026-11-19, IN PROGRESS):
         MP-004 is active. Added a private, content-free daily cycle ledger and
         coordinator for public-source research, automated package selection,
         local narration/render review, and Drive staging. Scheduling remains
         disabled until paired site/video release and rollback are implemented
         and exercised. The public source catalog now records Mike Hall's narrow
         standing authorization for public GitHub repositories owned by
         `just3ws`, with revision-pinned file sources inheriting that rights
         decision; third-party repositories, interviews, public videos, and
         explicit holds retain their separate review requirements. Catalog
         refresh: 829 records, 40 changed. The 2026-11-19 cycle remains held at
         content review and was not retried. Full RSpec: 736 passed; `bin/mp-lint`
         passes with zero Brakeman warnings. A metadata-only gate check confirms
         one pinned code source is ready under automated screening and another
         remains held. Operator docs and the research skill now describe the
         narrow rights policy without conflating it with content clearance.
         Authorized 134 public just3ws article records under the existing
         host/path policy. Rails startup now resolves the local surface scanner
         with explicit overrides preserved and fail-closed validation intact.
         One newly authorized article passed local pattern and automated source
         review. The LaunchAgent restarted healthy with an empty active queue.

       - FIRST AI PILOT PAIRED RELEASE (2026-11-19, COMPLETE):
         Rendered a 65-second, 1080p pilot, verified its exact-hash automated
         media review, and staged it with captions, thumbnail, disclosure, and
         public source manifest in the Ramblin' & AImblin' Drive pending folder.
         It is now catalog asset #458, locally processed and uploaded to YouTube
         as video `blAPEE_SK3E`; the exact-hash pipeline release check and
         paired preflight pass. The companion article and generated episode
         page build, pass 8 generator specs, and return HTTP 200 from the public
         site with `noindex,follow`. Three independent
         content/privacy/readability reviews pass after removing private policy
         IDs and evidence hashes from the public registry and clarifying that
         the historical collage is not a timeline. YouTube confirms playlist
         membership and the companion article URL plus AI disclosure in the
         video description. Public article and episode routes both return HTTP
         200 and contain the reciprocal video/article links and disclosure.
         Preserve normal title and editorial review holds on ordinary recordings.

       - SECOND AI EPISODE PAIR RELEASE (2026-11-19, COMPLETE):
         Published “The Dashboard That Couldn’t Hear” as YouTube video
         `f9bJCB_ToYk` in the Ramblin' & AImblin' playlist and paired it with
         the just3ws.com article and episode page. The source is the public
         essay “The Power of People, Not Just AI.” The final render passed
         automated media review and independent provenance, privacy, and
         mobile-readability reviews. YouTube confirms public visibility,
         playlist membership, AI disclosure in the description, and the
         companion article URL. Both public site routes return HTTP 200 with
         reciprocal links and `noindex,follow`. The upload-job focused spec
         passes (15 examples). A superseded earlier upload remains private;
         do not alter it or clear unrelated queue holds.

       - HEADLESS RAMBLIN' & AIMBLIN' EXPERIMENT (2026-11-18, IN PROGRESS):
         Mike Hall explicitly authorized unattended daily generation and
         publication for this series so successful episodes can be a surprise.
         The series' prime editorial directive is **BE INTERESTING. DO NOT BE
         BORING.** Candidate selection should favor vivid, specific,
         humanly resonant supported angles over generic summaries or filler.
         This is not permission for clickbait, fabrication, or overstatement.
         Backlog MP-004 now specifies a series-scoped automated decision
         contract: exact-hash and policy-version provenance, fail-closed
         uncertainty, reciprocal-pair rollback, bounded local-first inference,
         and no per-episode approval on successful cycles. Exact-hash automated
         package/media review and a target-scoped pipeline release policy now
         exist for the pilot; paired publish preflight has cleared. Recurring
         scheduling and unattended daily operation remain incomplete. Other
         targets retain human review gates.
         An opt-in exact-hash contextual source-review
         service now records automated decisions separately and is available
         only when the exact Ramblin' & AImblin' policy ID is supplied. It does
         not clear factual, package, render, or publication review. Do not add a recurring public-release schedule
         until the target-scoped policy and resumable release transaction are
         implemented. Other targets retain current review gates.
         Research and writing prompt versions are now stored with package
         provenance; article drafts expose draw ID, seed, catalog snapshot, and
         question so iterative prompt changes can be compared. Mike authorized
         his own likeness for this series alone; generated depictions require
         explicit labeling and cannot imply documentary events. Other real
         people and voice imitation remain excluded. Every rendered video now
         requires a persistent watermark identifying the series, AI perspective,
         Mike Hall, just3ws, and mike@just3ws.com.

       Recent completed work:
       - PLAYFUL FIRST EPISODE PACKAGE AND FULL VERIFICATION (2026-11-18):
         Reworked the private first episode into a machine-perspective treatment,
         “Hall Pass to Roam: The Ghost of Cardboard Cutouts,” grounded in three
         revision-pinned public article/code sources. The paired article and
         script preserve exact citations, separate source facts from the AI's
         interpretation, and explicitly leave broadcast and contribution
         outcomes unknown. Automated artifact scans are clear. The package is
         selected for fact-checking; its article/script revision reset factual,
         privacy, rights, and editorial decisions, so it is not render-ready.
         No voice track or episode render exists. Full verification: 687 RSpec
         examples pass; `bin/mp-lint` passes including Brakeman with zero
         warnings. The Ramblin' & Amblin' queue has 0 pending, 1 processing,
         and 8 held assets; no eligible queued publication was found.

       - RESEARCH STRUCTURED OUTPUT AND FIRST LIVE DRAW (2026-11-19, IN PROGRESS):
         EpisodeResearchProvider now uses RubyLLM structured output against the
         research-result schema and reports redacted JSON/schema/source/locator
         failure codes. The first local draw succeeded as private candidate
         `episode-run-4eadbbcac9be754e1be153de9a2569a8`; its three angles were
         generic, and one claimed an unsupported invitation-to-infrastructure
         arc. That candidate is not selected for writing or release. Research
         prompt v3 explicitly guards chronology, causation, adoption, impact,
         stock angles, and invented visual assets. Structured output improves
         format reliability; independent factuality and quality checks remain
         necessary. Focused provider/workbench/package specs: 26 passed;
         RuboCop and Markdown lint passed. No render or publication.

       - FIRST PUBLIC-ARCHIVE EPISODE DRAFT (2026-11-18, IN PROGRESS):
         Created a private candidate for “The Invitation Was the
         Infrastructure,” pairing archived Chicago developer-group and Code
         Camp writing with a revision-pinned Code Camp Server schedule view.
         The draft includes a companion article, two-voice medium-length
         script, optional Short, evidence ledger, source citations, AI
         disclosure, and experimental visual/audio notes. Five pinned public
         excerpts passed local pattern screening. Content-level TMI, factual,
         and editorial review remain pending; no render, Drive handoff, or
         publication occurred.

       - LOCAL EPISODE RENDERER AND HASH-BOUND MEDIA REVIEW (2026-11-18, IN PROGRESS):
         MP-004.05 now has a local render-plan schema and `mp episode-render`.
         The renderer revalidates exact package/catalog approval, accepts only
         mode-0600 media and captions under a mode-0700 private input root,
         checks source/beat bindings and hashes, renders original citation cards
         or cleared source footage/images, maps recorded source audio with
         mandatory storyboard time ranges, merges bound VTT cues, creates the
         anchor/Short MP4, thumbnail, phone preview, metadata, and output/source
         manifest, and strips location-bearing metadata. Every result is
         burned with a high-contrast persistent watermark naming Ramblin' &
         AImblin', its AI perspective, Mike Hall, just3ws, and
         mike@just3ws.com. The package contract requires the fixed watermark
         identity; render holds if the overlay cannot be composed. Every result is
         pending human review and no stage/publish action exists. `mp
         episode-render-review` verifies bundle output hashes and current
         package/catalog, requires the full human media checklist, and records
         a hash-bound clear or moves a held bundle into private quarantine.
         Ten renderer integration/service examples pass against a valid
         package and catalog, including actual
         ffmpeg-full output, source-video clipping, deterministic MP4 hash,
         privacy checks, tamper detection, and TMI hold. `bin/mp-lint` passes
         all gates with zero Brakeman warnings. No approved source package
         exists yet; no real episode was rendered or published.

       - REVISION-PINNED PUBLIC GITHUB CODE EVIDENCE (2026-11-18, IN PROGRESS):
         Added a source-review path that starts from an approved public
         just3ws repository and creates a separate code-file candidate bound
         to its immutable commit, repository-relative path, and selected line
         range. The file requires its own rights approval before retrieval.
         Retrieval uses only the fixed raw GitHub host, rejects redirects,
         binaries, unsafe paths, and invalid/out-of-file ranges, scans the
         bounded excerpt before display/storage, then requires exact-hash human
         TMI review before model input. Catalog refresh preserves these pinned
         file records while the parent repository remains public and removes
         them if it disappears. Code locators pass through the workbench and
         episode-package citation path. Focused catalog/content/review/workbench/
         package specs pass 105 examples; bin/mp-lint passes all gates with
         zero Brakeman warnings. Live catalog still has 689 candidates and
         zero approved; no real GitHub code was retrieved or sent to a model.

       - PHONE-READABLE SERIES GUIDE AND LOCAL SURFACE AUDIT (2026-11-18):
         Reworked the Ramblin' & AImblin' Google Drive root README and added a
         responsive `index.html` start guide with in-page navigation,
         train-ride reflection prompts, source/AI disclosure guidance, human
         release checklist, and lifecycle-folder meanings. The guide says
         folder moves do not clear review gates. HTML parsing confirms the
         mobile viewport, all five section links, and balanced semantic tags.
         The series page on `just3ws.localhost` returns 200, carries the
         expected playlist and daily editorial target, discloses AI use, and
         remains `noindex,follow`. The registered media-pipeline target and
         Drive lifecycle directories are present. Read-only operational audit
         reports healthy workers and services; eight blocked assets are all
         on the separate `ramblin-amblin` field-notes target (two title,
         five editorial, one duplicate-identity review), with no failed
         assets. The episode source catalog still has zero approved entries;
         no episode was staged or published.

       - PAIRED EPISODE SITE RELEASE CONTRACT (2026-11-18, IN PROGRESS):
         The companion just3ws site now has an empty public-only episode
         registry, a release-record validator, generated noindex episode pages,
         and a post-write check that the built article links to its anchor,
         playlist, sources, Shorts, and AI disclosure. Records require
         human-cleared package/render hashes and the confirmed playlist ID.
         Six synthetic specs pass; targeted RuboCop is clean; the site built
         1,165 pages and installed locally. The series hub returns 200 and
         remains noindex with the truthful no-episodes state. The site check
         does not verify remote YouTube state or perform publication/rollback;
         those release gates remain open. No real record or publication was
         added.

       - PAIRED EPISODE READ-ONLY RELEASE PREFLIGHT (2026-11-18, IN PROGRESS):
         Added `mp episode-pair-check` to bind the approved package hash and
         cleared render bundle to the built article and remote YouTube anchor,
         Shorts, disclosure, and playlist state. Confirmation and shared quota
         preflight precede read-only API calls; the result is hash-bound in a
         private store. The YouTube API cannot verify Short Related video
         settings, so the check requires a human attestation. Seven focused
         specs pass; `bin/mp-lint` passes all gates with zero Brakeman warnings.
         This is a preflight only: no release mutation, Drive staging, rollback,
         real episode, or external publication was exercised.

       - RAMBLIN' & AIMBLIN' EPISODE PACKAGE CONTRACT AND PUBLIC SOURCE CATALOG (2026-11-18, IN PROGRESS):
         Added a versioned public-source episode package schema, a stdin-only
         validator with redacted stable error codes, release-state gates, and
         focused synthetic contract specs. Added a stdin artifact scanner adapter
         for the just3ws public-surface detector; it emits finding codes only,
         never clearance. Added a local catalog refresh from public just3ws
         sitemap and GitHub repository metadata, stable source IDs, revision
         tracking, candidate-only rights/consent states, and schema support for
         verified dates, transcript confidence, topics, and evidence locators.
         Repository roots are typed as repositories, and all 40 indexed public
         GitHub repositories have immutable HEAD commit locators. Local catalog
         has 689 unapproved candidates and contains metadata only. Revision-
         pinned code-file evidence retrieval is now implemented for manually
         selected paths after separate repository and file review.
         Transcript/timecode and audiovisual locators, authenticated review,
         and the full query/coverage workbench remain required. Added
         `EpisodeModelInputGate`, deterministic seeded source draws, and a
         loopback-only research provider that screens the question, sources,
         and generated draft, validates structured output, and checks source
         and locator references. The live catalog has no approved entries. No
         episode was staged or published. Valid seeded draws now write
         reproducibility metadata and source IDs only to a private, ignored
         JSONL ledger; persistence failure blocks the draw.
         Added a local mobile-friendly `/episode_sources` surface for source
         eligibility review. Decisions are bound to catalog snapshots, use
         locked atomic mode-0600 writes, and stale forms fail closed. The UI
         labels `local_operator` as a self-declared unauthenticated reviewer;
         approval means source eligibility only and does not clear content for
         model input or publication. Latest public metadata refresh: 689
         candidates, zero approved; live review route returns HTTP 200.
         Approved article, interview, and public-video entries can now be
         retrieved from allowlisted canonical just3ws pages for local review.
         Redirects, unsupported types, oversized bodies, scanner findings, and
         scanner errors fail closed before content storage. Scanner-clean text
         uses private mode-0600 storage and exact-hash human TMI review; a TMI
         hold discards the stored text. A mobile `/episode_workbench` now ties
         reproducible seeded draws to exact-hash reviewed article, interview,
         and public-video content, then calls the gated loopback research
         provider. Candidate drafts use private mode-0600 run records, hashes,
         and explicit human review; “develop” only selects for fact-checking,
         while “hold” removes the question and draft. The live catalog remains
         689 candidates and zero approved, so no live model request or real-source
         episode package was made. Public GitHub metadata remains separate from
         manually selected, revision-pinned file evidence; no code body is in the
         current catalog.
         Retrieved article/interview/video pages now preserve heading context in
         numbered passages; locators are bound to the reviewed content hash.
         The research provider and package contract reject unlisted passage
         locators, improving claim traceability without treating a citation as
         independent verification. A candidate selected for separate fact-checking
         can now be turned into a private, AI-disclosed article and short
         episode-script candidate using the loopback model. The writer re-gates
         every exact-hash reviewed source, screens prompt and structured
         response, and requires exactly one treatment per existing evidence
         claim ID. The package formatter adds citations and disclosure, then
         screens both complete artifacts. Claim mapping and clean scans do not
         verify generated wording; every claim is unverified and human
         artifact privacy/rights/editorial review remains pending.
         Pattern scans are recorded separately from human TMI review. Package
         records are mode 0600 in a mode 0700 directory; hash-bound hold removes
         article and script text, retaining only source IDs and redacted state.
         The package page now records individual claim verification and package
         privacy, rights, and editorial decisions against the current package
         hash. Each decision updates the hash; a privacy, rights, claim, or
         editorial hold scrubs package text. Release-ready validation requires
         every claim and review category to pass. The local UI explicitly marks
         reviewer identity as self-declared; this workflow is not an
         authenticated approval system.
         Selected packages can be edited as an article/script pair. Both edits
         are screened before storage; flagged submissions are not echoed or
         persisted. Clean revisions must retain the disclosure, claim IDs,
         cited public URLs, and passage locators; they reset claim verification
         and all human release reviews. Rails filters the revision parameters.
         A package revision route and private editor now support this flow.
         Contract integrity checks enforce disclosure and every claim's cited
         source URL and locator in both artifacts. The latest focused
         service/contract/request suite passes 46 examples; `bin/mp-lint`
         passes with zero Brakeman warnings. No live source/model output or
         publishing was used.
         Rendering groundwork now requires each storyboard beat to say what
         viewers see, what they hear, and why it matters. Source-footage beats
         require time ranges. Human rights review must confirm source rights
         and consent and marks context preserved. A separate hash-bound
         “approve for local rendering” gate checks every human review and the
         current approved source-catalog snapshot; it does not stage or publish.
         Focused package/contract/workbench specs pass 49 examples; full lint
         passes with zero Brakeman warnings. The renderer and final media-review
         record were subsequently implemented in MP-004.05 on 2026-11-18; see
         the current focus above. The live catalog still has zero approved
         entries, so rendering has only been exercised with synthetic fixtures. Nothing was
         staged or published. Release-ready package validation requires human
         verification records for factual claims; interpretation claims must
         remain separately labeled.

       - EPISODE READING STRUCTURE AND STATUS SURFACE PARITY (2026-11-17):
         Split the private fieldbook into a short root guide and focused topic,
         era, media, and history booklets while preserving the complete edition
         and stable episode IDs. Added editorial evaluation and a smaller
         starting list. Editorial artifacts remain outside this repository.
         GraphQL now exposes quota-wait counts, JSON/OpenAPI lifecycle enums
         match current states, and the served OpenAPI copy matches canonical
         documentation. Operational skills clarify PostgreSQL, separate quota
         ledgers, bounded audits, and mandatory publication review. Verification:
         519 RSpec examples, 36 RBS contracts, and all lint/security gates pass;
         live GraphQL and core HTTP surfaces respond correctly. Guarded
         recovery restored worker claims for two abandoned executions while
         retaining the upload session and publication-review requirements.

       - PRIVATE EPISODE RESEARCH WORKFLOW (2026-11-17):
         Created a private episode fieldbook with source references, era and
         media indexes, and mobile HTML, Markdown, and PDF editions. Reusable
         research guidance and agent briefs keep source locations outside the
         portable reading bundle. Editorial artifacts remain outside this repo.

       - DATABASE BACKUP INTEGRITY & OPERATOR PRIVACY (2026-11-15):
         PostgreSQL backups now use the active Rails database, stream to a
         private temporary archive, fail closed on command/empty-output errors,
         verify gzip integrity, install atomically, and retain private file
         permissions. `mp backup --list` includes PostgreSQL and legacy SQLite
         formats. Service doctor warns when the active environment lacks a
         valid backup or its newest archive is more than 36 hours old. Solid
         Queue wall-clock schedules now use America/Chicago, matching the
         documented maintenance times. A production-format snapshot restored
         successfully into an isolated temporary PostgreSQL database. Editorial
         guidance now calls out retained GPS metadata and sensitive LAN cockpit
         context. The remaining disaster-recovery gap is a separate encrypted
         backup destination. Full verification: 511 RSpec examples, 36 RBS
         contract examples, static analysis, and Brakeman with zero warnings.

       - SERIES-AWARE PATREON DRAFTS & EDITORIAL CORRECTION (2026-11-15):
         Post-publish drafts now use an explicit target policy: structured
         series may stage local manual-publication companion drafts, while
         Ramblin' & Amblin' is digest-only and receives a monthly summary of
         public YouTube feed activity. Drafts are no longer mirrored into the
         public-site data tree. The digest covers the prior complete Chicago
         calendar month, falls back to completion-event timestamps when
         `published_at` is absent, and is idempotent by month. It recommends
         public/free audience review without publishing remotely. A single
         evergreen Start Here draft links the archive and project context.
         Asset 405's confirmed
         Folkbrook -> Oak Brook typo was corrected locally in description,
         transcript text, and WebVTT with version and hash/count audit records.
         YouTube description sync was deferred because the daily quota ledger
         has no remaining units; remote caption updates remain unavailable
         through the current insert-only caption integration.

       - EDITORIAL HOLD REPORTING SAFETY (2026-11-15):
         Queue reports and service health separate mandatory publication review
         holds from title review and other blocked causes. `mp retry --force`
         cannot bypass the editorial publication gate. New staged assets can
         finish hydration, transcription, and enrichment before awaiting the
         required operator decision. Patreon companion drafts remain a manual
         publication handoff; the pipeline does not claim remote Patreon posts.

       - OPERATOR COCKPIT HUMAN-FACTORS PASS (2026-11-15):
         Streamlined the queue view around video activity: plain-language title
         and navigation, primary find/scan/system-health actions, infrequent
         diagnostics under Tools and More, and a compact directional flow map
         linking into the swimlanes. The swimlanes now follow staged, pending,
         hydration, processing, ready, publishing, and published order, with
         quota waits, other holds, and failures separated. Quota-wait counts
         use the same cooldown, daily-unit, and upload-call gates as publish
         dispatch; enriched cards show the reason and reset time. The status
         API schema includes the quota-wait count. Flow counts update from live
         telemetry. Static analysis passed; headless browser inspection
         confirmed separate quota and other-hold indicators with no JavaScript
         errors. Extended the human-factors pass to asset detail pages: metadata
         editing is the primary action, recovery and external tools are grouped,
         and editorial review, supporting analysis, provenance, and lifecycle
         history are progressively disclosed. The asset template and styles pass
         static analysis; the local app was restarted and `/up` returned 200.
         Follow-up cockpit and Patreon policy changes, refreshed Graphify maps,
         and deterministic YouTube reconciliation ordering are committed and
         pushed on `codex/ui-activity-first`. Full verification passed: 505
         RSpec examples, 36 RBS contract examples, static analysis, and
         pre-push checks. The local service restarted healthy.

       - ANALYSIS SIGNAL INTEGRATION (2026-11-15):
         Replaced inactive Overcommit configuration with one native hook path and
         added bin/mp-analyze profiles for static, dependency, contract, Bullet,
         CI, and full operational checks. CI and bin/ci now run PostgreSQL/pgvector
         RSpec plus Bundler and Importmap audits; ShellCheck and pinned Prettier
         are deterministic gates, with Markdown lint expanded to project docs and
         GitHub templates. Ahoy records anonymous visits and fixed low-cardinality
         cockpit page/tab events on safe routes, stores normalized paths, disables
         automatic browser visits/click capture, validates event names/properties,
         and prunes after 90 days. PgHero renders
         through Propshaft and is smoke-tested in development/test; Bullet has an
         opt-in failing test lane and no longer duplicates findings to an unbounded
         file. Verification: unified CI profile passes 502 RSpec examples, 36 RBS
         examples, lint, both dependency audits, and Brakeman; focused Bullet tests
         pass. The service restarted healthy; live PgHero returned HTTP 200 and a
         server-side Ahoy event persisted; Ahoy.js and PgHero assets return HTTP
         200 from the live app. Service doctor reports zero errors and
         one existing operator-review warning for thirteen blocked assets. Graphify
         remains advisory and Groma lacks Rails route/job/data scan coverage.

       - EDITORIAL REVIEW & EVERGREEN STATE CLARITY (2026-11-15):
         Added a durable editorial review gate for unpublished assets covering
         recording quality, consent, rights, sensitive content, metadata approval,
         disposition, reviewer, and rationale. Existing completed history and
         assets with YouTube IDs are grandfathered; thirteen unpublished active
         records now require review, including three formerly enriched assets.
         Evergreen candidate intent is separate from requested and last-confirmed
         YouTube/playlist state; reconciliation retries pin requests and completes
         unpins. Remote privacy updates now persist locally after YouTube confirms.
         Added docs/editorial-policy.md and updated workflow and operations docs.
         Migrations applied; bin/mp-lint passes; service restarted with HTTP 200,
         workers healthy, and doctor reports zero errors plus thirteen blocked
         assets (nine title, one identity, and three editorial review holds).
         Focused review/evergreen specs pass; full RSpec passes 495 examples with
         zero failures. RuboCop, ERB lint, Brakeman, and the full mp-lint gate pass.
         Curated Groma project/system summaries and browser component records,
         including controller boot relationships. Two scans created no new
         components and duplicate lint is clean. Groma has only a JavaScript
         scanner configured, so its map explicitly says Rails, data, jobs,
         integrations, and storage remain outside scan coverage.

       - STANDALONE ZTRANSCRIBE BACKEND ROUTING & CONTRACT CLARITY (2026-11-14):
         The standalone ztranscribe recipes support local, Apfel, and gateway
         summary backends. Missing --ai-backend values now fail with a clear
         validation message and have Bats contract coverage. Verification docs
         match current repository files. ShellCheck, syntax, manpage, CLI, and
         six Bats checks pass; the media-pipeline integration resolves the
         standalone executable and reports healthy transcription prerequisites.

       - CHILD BUNDLER LOCKFILE ISOLATION (2026-11-14):
         Canonical transcription ingestion now clears inherited BUNDLE_LOCKFILE
         for both brain and fallback script subprocesses, alongside the existing
         Gemfile and Ruby-option isolation. Real synthetic Ruby children reproduce
         the parent lockfile overwrite before the fix and preserve it afterward.
         Complete verification passes: 490 RSpec examples and 36 RBS contract
         examples, including scheduling and MCP checks. No platform scripts or
         credentials were modified.

       - DIRECT PENDING INTAKE SAFETY & ZTRANSCRIBE INTEGRATION (2026-11-14):
         Direct pending intake now admits only staged/pending records and checks
         both byte size and modification time for stability. Existing uploads,
         review holds, cancellations, and completed assets remain protected.
         Identity registration propagates cached review/duplicate decisions,
         transfers unique fingerprints safely, and preserves published canonical
         assets. Unverified name/size matches are held rather than assumed equal;
         dataless aliases are not read as local archives. Verified the complete
         pending-to-hydration identity gate with synthetic fixtures. No live
         staged recording was moved or promoted. Full RSpec: 488 examples pass;
         the 36-example RBS contract gate and complete lint/security checks pass.
         Service doctor reports zero errors with existing editorial holds retained.
         The actual pipeline transcription method used the standalone ztranscribe
         executable to transcribe synthetic speech and produce valid WebVTT in
         8.4 seconds. Current subsystem checks and HTTPS health pass.

       - RBS PUBLICATION CONTRACTS & EDITORIAL AUDIT (2026-11-14):
         Added validated Ruby Data values and RBS signatures for transcripts,
         upload metadata, upload responses, and staged/failed/skipped companion
         hook results. bin/mp-typecheck exercises official RBS runtime checks;
         CI and mp verify include the new gate. Full RSpec: 466 examples pass;
         RBS contract suite: 36 examples pass; mp-lint passes with zero warnings.
         Independently verified fourteen YouTube editorial changes, one evergreen
         promotion, and two private dispositions with public-site retraction.
         Patreon generates local drafts, not remote posts: manual publication
         status is explicit, unsupported boilerplate and tier claims removed,
         private draft mirroring prevented, and support links use just3ws.
         Public-readiness and editorial audit reports are in docs/. Historical
         scan findings require review before changing repository visibility.

       - OPERATIONAL HEALTH CHECK & PUBLICATION RECOVERY (2026-11-14):
         Verified HTTPS cockpit, PostgreSQL, OpenTelemetry, media workers,
         storage paths, and ztranscribe prerequisites. Service doctor reports
         zero errors. Retried network-failed publications #426 and #427 using
         existing transcripts and the preserved upload session where available.
         Assets #425, #426, and #427 subsequently completed publication.
         Google Drive subsequently resumed; asset #423 passed source staging
         and entered publication, with ten enriched assets still buffered.
         Five editorial holds and one
         content-identity hold remain for review. A historical pruned-worker
         EphemeralitySweepJob failure remains recorded.

       - AUTOMATED INTAKE DEDUPLICATION & CANONICAL STAGING PROMOTION (2026-11-13):
         Hardened staging promotion and content identity registration against
         redundant mobile copy uploads:
         - Added pre-promotion staged duplicate pruning in StagingPromotionService:
           detects and prunes "(1)" and "copy" file suffixes when a clean
           canonical sibling sits in staged/ with identical byte size.
         - Added find_existing_or_canonical_asset in StagingPromotionService to
           reconcile matching stem, byte size, and SHA candidates before
           creating duplicate records.
         - Hardened MediaContentIdentityService with canonical ranking to
           prioritize clean filenames over copy suffixes, promote clean originals
           to canonical when arriving second, and resolve same-size candidates
           via SHA-256 fingerprinting instead of deadlocking in blocked review.
         - Promoted and cleared 8 staged files; verified conveyor hydration,
           processing, and YouTube resumable upload completion for asset #408.
         - Added unit test coverage across MediaContentIdentityService and
           StagingPromotionService.
         - Verification: 425 RSpec examples passed (0 failures); bin/mp-lint
           100% clean with zero em dashes.

       - FFMPEG-FULL CANONICAL CODEC & FILTER ALIGNMENT (2026-11-12):
         Aligned media-pipeline, ztranscribe, zdots daemons, and dehum to prefer
         keg-only Homebrew ffmpeg-full (/opt/homebrew/opt/ffmpeg-full/bin) ahead
         of core ffmpeg across all runtime surfaces:
         - Updated Brewfile and docs/owners-manual.md to declare ffmpeg-full.
         - Prepended /opt/homebrew/opt/ffmpeg-full/bin in config/application.rb
           and config/com.just3ws.media-pipeline.plist so all Rails jobs,
           container probes, and ztranscribe subprocesses resolve ffmpeg-full.
         - Updated ZtranscribeSubsystemHealthService and bin/mp-service doctor
           to prioritize and verify keg-only ffmpeg-full binaries.
         - Updated zdots (recipes/yt-transcribe, bin/zdots-ingest-media,
           bin/zdots-worker, bin/zdots-swiftbar) and dehum (fix_video.sh) to
           prepend ffmpeg-full/bin even in non-login daemon environments.
         - Added .githooks/commit-msg guard enforcing the No AI Attribution rule.

       - END-TO-END OTEL W3C TRACEPARENT & SPAN PROPAGATION (2026-11-12):
         Unified OpenTelemetry trace and span propagation across Solid Queue job
         boundaries, CLI subprocesses (ztranscribe, ffmpeg, zdots-brain), and
         downstream Context Engine stage runs:
         - PanoramicTrailService.with_run_span restores the run's origin W3C
           traceparent across asynchronous Solid Queue jobs (HydrateMediaAssetJob,
           EnrichMediaAssetJob, PublishMediaAssetJob) so all checkpoints of a
           single run share one unified 32-hex trace_id, and wraps both entry
           and exit observations inside the active checkpoint span.
         - PanoramicTrailService.subprocess_otel_env and trace_metadata inject
           TRACEPARENT, ZDOTS_TRACE_ID, and ZDOTS_PARENT_SPAN_ID into subprocess
           environments (ffmpeg, ztranscribe, zdots-brain) and JSON payloads.
         - Upgraded zdots (lib/svc-health.bash, recipes/yt-transcribe, bin/ai-query,
           lib/zdots/bounded_run.rb, lib/zdots/jobs/base.rb, lib/zdots/jobs/ingest_media.rb,
           sbin/zdots-brain) and context-engine to propagate parentSpanId, emit
           stage child spans, and expose stage trace_id/span_id on Panoramic views.
         - Audited PipelineOperationsService to physically move recovered assets
           into enriched/, scrub stale .error.log/.state.json sidecars, and wire
           Web Cockpit requeue actions and MCP tools to PipelineOperationsService.
         - Polished and aligned all 12 documentation and man-page surfaces.
         - Verification: 420 RSpec examples passed (0 failures); bin/mp-lint 100%
           clean with zero em dashes.

       - SWIFTBAR OWNERSHIP & STATUS AUDIT (2026-11-12):
         Corrected the hardcoded Patreon creator link to just3ws, aligned
         transcription with ztranscribe, and corrected asset-count, hold,
         offline, scan-action, and failed-asset inspection labels and links.
         Quota status uses the configured publish reserve and daily video
         insert limit. Installed plugin symlink verified; live menu confirmed.
         Four focused RSpec examples pass. Explicit RuboCop inspection finds
         the same 17 pre-existing alignment offenses as committed HEAD.

       - PIPELINE OPERATIONS SERVICE & OPERATOR CLI RECOVERY SUITE (2026-11-12):
         Implemented domain services and first-class CLI commands for repeated
         queue diagnosis and intelligent asset recovery:
         - Created PipelineOperationsService: encapsulates queue_report,
           retry_asset, retry_all_failed, and resume_publishing.
         - Created CLI tools:
           - bin/mp-query and bin/mp-queue: inspects queue breakdowns, worker
             heartbeats, failed asset error details, and blocked hold causes.
           - bin/mp-retry: automatically selects optimal recovery strategy:
             Strategy A (resumes interrupted YouTube upload from session URL
             without re-transcribing), Strategy B (dispatches publication for
             enriched assets), and Strategy C (re-hydrates raw sources).
           - bin/mp-resume: unpauses Solid Queue lanes and enqueues publish jobs.
         - Successfully executed mp retry 408: recovered interrupted upload,
           preserved 613 VTT cues and transcripts, and cleanly transitioned asset
           to enriched buffer awaiting quota reset.
         - Updated docs/operations.md and .agents/skills/media-pipeline-operator/SKILL.md.
         - Verification: 415 RSpec examples passed (0 failures); bin/mp-lint 100% clean
           with zero em dashes.

       - DIRECT SOVEREIGN DATALAKE SEEDING & SOURCE ID PRESERVATION (2026-11-12):
         Eliminated fragile yt-dlp re-scraping and resolved cross-system source
         ID and Panoramic run correlation loss:
         - Diagnosed root cause of Context Engine 404: CanonicalTranscriptionEnqueueService
           was invoking zdots-ingest-media with public YouTube URLs, which triggered
           yt-dlp over the internet to rediscover metadata for videos authored locally.
           For private/unlisted videos, yt-dlp failed, aborting before database entry.
         - Upgraded CanonicalTranscriptionEnqueueService to directly seed zdots-brain
           via JSON over STDIN with local authoring metadata (source ID, title, duration,
           tags, publication context, and complete Panoramic correlation tuples).
         - Fixed PanoramicController checkpoint lookup bug where post_publish.complete
           outcome exit masked transcription.canonical_enqueue failure.
         - Verification: 409 RSpec examples passed (0 failures); bin/mp-lint 100% clean
           with zero em dashes; pre-commit and pre-push verified.

       - ZTRANSCRIBE AS CANONICAL SOVEREIGN STT & MANDATORY PUBLISH GATE (2026-11-12):
         Unified transcription cartography and enforced strict pipeline failure
         invariants around ztranscribe:
         - Established ztranscribe as the sole canonical STT engine across
           all diagrams, views, visualizers, and state charts, replacing
           fragmented "Metal Whisper STT" labels with canonical ztranscribe.
         - Enforced hard fail-closed publication invariant: PublishMediaAssetJob
           strictly requires verified ztranscribe transcript_text and transcript_vtt
           prior to video upload. If missing or failed, publication fails immediately.
         - Clarified downstream Context Engine boundary in Panoramic trail view,
           distinguishing local on-device ztranscribe master authoring from
           secondary background datalake ingestion.
         - Verification: 408 RSpec examples passed (0 failures); bin/mp-lint
           100% clean with zero em dashes.

       - PANORAMIC NEST ARCHITECTURE & COGNITIVE ANALYZER CLARITY (2026-11-12):
         Enhanced PanoramicRunVisualizer nest diagram to make containment
         hierarchy, reading order, and cognitive analyzer metrics transparent:
         - Added Cartographic Pipeline Execution Order ribbon at the top
           mapping (1) Ingress Airlock -> (2) Metal Whisper STT -> (3) Cognitive
           Analyzer -> (4) Gates & Publish.
         - Numbered all major enclosures with step tags and explanatory
           subtitles describing subsystem roles.
         - Fixed SVG text rendering by replacing invalid HTML strong tags with
           SVG tspan elements, resolving the missing text and gap on the
           Nominal Delivery and Tempo metrics.
         - Clarified cognitive scoring: replaced confusing "0.0/100" with
           contextual classification ("Conversational Narrative (Baseline)")
           and explicit explanations for conversational dossiers without
           pinned heuristic takeaways.
         - Integrated live observed run evidence (durations, word counts, gate
           decisions) onto enclosure cards. RSpec: 407 examples, 0 failures;
           bin/mp-lint 100% clean with zero em dashes.

       - PANORAMIC WATERFALL MONOTONICITY & CAUSAL CONSOLIDATION (2026-11-12):
         Diagnosed and resolved non-causal zig-zag patterns and backwards time
         shifting in PanoramicRunVisualizer execution waterfalls (e.g. run
         396188da-b8a9-429a-8a75-72c0c6b8a322). Consolidated disjoint entry
         and exit checkpoint fragments into cohesive task spans with true start
         and end timestamps. Routed inter-stage Solid Queue wait periods into
         explicit transition rows bridging stage handoffs chronologically
         instead of subtracting latency backward into negative offsets. Left
         labels now feature human-readable titles, monospace checkpoint tags,
         and component badges. RSpec verification: 407 examples, 0 failures;
         bin/mp-lint 100% clean with zero em dashes.

       - HTML5 INTERACTIVE CANVAS & ZTRANSCRIBE DRILLDOWN (2026-11-12):
         Implemented hardware-accelerated HTML5 2D Canvas rendering engine
         for BPMN 2.0 process representations across parent workflow
         (media-publication.v3) and subprocess (ztranscribe.v1). Features
         Retina DPI scaling, interactive hit testing, pan dragging, mouse
         wheel zoom, and node selection. Added clickable Call Activity
         expanding box marker [+] on Metal Whisper STT and Canonical Enqueue
         nodes that navigates directly to /panoramic/ztranscribe, plus return
         action on exit nodes. Preserved SVG vector diagram view as an
         alternative. Verification: 406 RSpec examples passed (0 failures),
         bin/mp-lint clean with zero em dashes.

       - PANORAMIC CANVAS WATERFALL & NEST ARCHITECTURE (2026-11-12):
         Introduced PanoramicRunVisualizer to render interactive SVG process
         flow waterfalls and hierarchical nested architecture diagrams for
         Panoramic View runs. The waterfall canvas visualizes stage duration,
         queue wait latency, and handoff overhead across each observed
         checkpoint with interactive scrubbing and inspection drawer. The nest
         diagram maps run containment: parent run enclosure, ztranscribe.v1
         call activity subprocess (Apple Silicon Metal GPU, CoreML, pgvector),
         cognitive insight analyzer (affective tone, tempo, mindfulness review,
         pinnable takeaways), and gate decisions. Main BPMN canvas received
         pan/zoom controls. Verification: 406 RSpec examples passed (0 failures),
         bin/mp-lint clean with zero em dashes.

       - DAILY ACTIVITY REPORTS & TIMELINE (2026-11-12):
         Implemented automated daily activity reports and historical timeline
         tracking (DailyActivityReport model, DailyActivityReportService,
         DailyActivityReportJob, bin/mp-report CLI, and Web Cockpit reports tab).
         Tracks 24-hour morning observation windows (06:00 CT to 06:00 CT),
         production YouTube deliveries, rate limit cooldown timestamps, quota
         consumption breakdown, failures, and queue snapshots. Dual persistence
         in database and local disk state (~/.local/state/just3ws/daily_reports/).
         Backfilled past 7 days history.

       - STAGED AIRLOCK CURATION & BATCH PREP (2026-11-12):
         Hardened StagingPromotionService to prune redundant staged copies of
         previously processed assets without touching archived cloud masters,
         promoted candidate recordings into the pending pipeline, and cleared
         legacy failed Solid Queue executions.

       - OPERATOR DUPLICATE RESOLUTION (2026-11-06):
         Asset detail pages can mark a reviewed video private, link it to a
         canonical asset in the same target, and record operator and Panoramic
         provenance. YouTube must confirm private visibility before the local
         duplicate state is saved. Public site entries are retracted through
         the existing sync path. Source files and YouTube videos remain for
         deliberate pruning.

       - MARKDOWN LINT ENFORCEMENT (2026-11-04):
         Added `mdl` 0.18 to the development bundle and made `bin/mp-lint`
         invoke it through Bundler without a skip path. The first full run
         found and fixed a missing blank line before the Panoramic View
         operations heading. `bundle check` and the full `bin/mp-lint` now
         pass, including Markdown lint.

       - CANONICAL OWNER IDENTITY AND PROJECT LINEAGE (2026-11-04):
         Documentation identifies Mike Hall (`just3ws`, `mike@just3ws.com`)
         as owner, records UGtastic and WHOIS Tech Community as one project
         under historical branding, and distinguishes the configured YouTube
         channel handle from legacy Patreon and Drive labels. Existing project
         brands, repository organizations, and storage paths remain stable.
         Current community support priorities are UGtastic / WHOIS Tech
         Community and Phalanx Duel. No external channel or account settings
         were changed.

       - PANORAMIC WORKFLOW CONTEXT PROPAGATION (2026-11-04):
         Commit `c16a41a` introduces `media-publication.v3`, with a durable
         entry context, bounded gate history, stable gateway IDs, and
         repository-relative checkpoint locations. Historical context and
         known gate IDs are backfilled by the new migration; historic call
         sites remain unknown. Web, CLI, owner docs, and the BPMN export use
         the current contract. `bin/mp-lint`, Ruby syntax, YAML, Mandoc, and
         diff checks passed; RSpec was not run. Migration activation remains
         pending.

       - RUBY 4.0.9 BASELINE AND CI PARITY (2026-10-31):
         `.ruby-version` is the single Ruby pin; the active media-pipeline
         process is confirmed running Ruby 4.0.9, and the installed LaunchAgent
         matches repository source. CI follows the same pin, provisions pgvector
         and ffprobe, and skips only NSFileCoordinator integration examples on
         Linux. Local macOS RSpec: 291 examples, 0 failures. Remote run
         41254070566: lint and RSpec checks passed. Service doctor now reports
         worker health as unverifiable when its configured DB role cannot read
         Solid Queue process rows; it only recommends restart after a successful
         query confirms no fresh worker.

       - STATUS, INTAKE, AND TELEMETRY READ OPTIMIZATION (2026-10-30):
         Reused staged-file cards within each API/SSE status snapshot and the initial dashboard render, queried only latest lifecycle events for active cards, and narrowed failed-card event reads to badge-relevant events. Intake scanning now lists each pending directory once, quarantines corrupt local files during that pass, and batches asset lookups before FIFO candidate selection. YouTube telemetry reads now seek backward for recent entries and requested time windows; log timestamps are assigned while holding the append lock so new records remain ordered for bounded reads. Verification: 291 RSpec examples, lint and security gates passed; service doctor passed with one warning for the existing editorial hold.

       - YOUTUBE TITLE RECONCILIATION AND POST-UPLOAD CONSISTENCY (2026-10-30):
         Added title-only synchronization after upload and on publication retries, so the persisted approved title is checked before captions, playlist, archive, and site finalization. Human-review holds stop finalization without discarding the uploaded video ID. `bin/mp titles reconcile --target <slug>` compares approved titles read-only by default and can preflight all required write quota before applying repairs. The publish reserve is 2,101 units to cover a possible 50-unit correction. Live Ramblin' & Amblin' reconciliation checked 22 eligible linked videos with zero title drift; eight review-held assets were skipped. Verification: 291 RSpec examples, lint and security gates passed; service restarted and `/up` returned 200.

       - APFEL TITLE CURATION AND RESUMED QUEUE STATUS (2026-10-29):
         Confirmed the Homebrew `apfel` launch agent is started and the local Foundation Model endpoint responds. Apfel is a candidate generator followed by deterministic title normalization and validation, not an unreviewed publisher. Retitled asset 290 and synced its stable transcript identity. Asset 288 remains held for human title review after on-device alternatives identified different central subjects. The web app and media worker are healthy, with 28 staged files intentionally held. Camera filenames provide the recording date when older assets lack `recorded_at`.

       - ON-DEVICE TITLE CURATION AND TRANSCRIPT FRESHNESS (2026-10-29):
         Title curation now tries the installed Apfel Apple Foundation Model service first, normalizes sentence case, validates candidate format, length, and database uniqueness, and falls back to the configured local model if Apfel is unavailable. Existing transcripts below the 40-word evidence threshold are re-transcribed from an available master before metadata curation; assets without a source remain held for review.
         Site sync preserves the published asset's stable transcript ID when titles change, so title-derived paths cannot orphan or mispoint transcript dossiers.

       - COORDINATED ON-DEMAND GOOGLE DRIVE HYDRATION (2026-10-29):
         Routed cloud-backed staging through an NSFileCoordinator read so File Provider materializes online-only sources when work starts. The local copy is installed atomically; hydration wait heartbeats keep a long external download distinct from inactive work. The heartbeat timeout is clamped at zero to avoid a negative IO.select timeout after a delayed wakeup. Recovery enqueue timestamps count as current work in the status CLI, which also reports enriched and publishing lanes as active. The service doctor verifies that a fresh Solid Queue worker subscribes to hydrate, enrich, and publish lanes. Regression checks cover coordinated copy, size mismatch preservation, and hydration telemetry.

       - PUBLICATION FINALIZATION AND AMBIGUOUS UPLOAD RECOVERY (2026-10-29):
         Hardened the finalization gates and added an operator path for ambiguous YouTube upload sessions:
         - Site synchronization requires an available site root and valid video_assets.yml; transcript and manifest writes are atomic and serialized.
         - Publication remains failed and retryable if archive verification or site sync fails. Processed now follows both required steps.
         - Expired resumable sessions retain their URL and fail closed. `bin/mp reconcile upload` lets an operator attach an existing video or explicitly confirm no video before another upload is dispatched.
         - This is a software and tooling change only; no real asset, YouTube video, or publication was modified.

       - APPLICATION-OWNED SWIFTBAR HEALTH (2026-10-28):
         Renamed the pipeline plugin to `bin/just3ws-media-pipeline-swiftbar` and aligned its menu with the site integration:
         - The pipeline plugin owns queue, quota, publishing, and lifecycle controls; it also reports just3ws site-context availability.
         - `bin/media-pipeline-swiftbar` and `bin/mp-swiftbar` remain compatibility entrypoints to the canonical plugin.
         - The companion `just3ws.github.io/bin/just3ws-site-swiftbar` reports site, The Sound Above, and pipeline dependency health.
         - Publication retries check playlist membership before insertion, so an ambiguous prior response does not create a duplicate. The 1-unit lookup and possible 50-unit title correction are included in the 2,101-unit preflight reserve.
         - Verification: 232/232 RSpec examples, `bin/mp-lint`, and service doctor passed; both live plugins report the site and pipeline READY.

       - TRANSCRIPTION, RESUMABLE PUBLISH RECOVERY & LOCAL SERVICE HEALTH (2026-10-28):
         Hardened publication recovery and restored the local cockpit after a pending database migration caused Rails requests to fail:
         - Enrichment now fails if ztranscribe is unavailable, exits unsuccessfully, or does not produce non-empty transcript and WebVTT files.
         - YouTube resumable upload session URLs persist on MediaAsset. Retries query session state and recover/resume upload before creating another session.
         - Caption and playlist failures now use the publish retry path. Completed caption work is recorded, successful playlist insertion is recognized, and retry retains the uploaded video ID.
         - bin/mp service status now queries the GUI launchd domain and bypasses proxies for loopback health checks.
         - Verification: focused RSpec 14 examples, 0 failures; test and development migrations applied; local HTTPS dashboard, status API, and health endpoint returned HTTP 200 after nginx restart.

       - YOUTUBE API REQUEST LOGGING, TELEMETRY & OPTIMIZATION (2026-10-27):
         Implemented structured logging, telemetry, and bottleneck analytics for outbound YouTube Data API v3 calls:
         - YoutubeRequestLoggerService:
           - Records timestamp, request ID, operation, HTTP method, endpoint, sanitized URL, query parameters, sanitized headers (Authorization: Bearer [REDACTED]), status code, latency (ms), quota cost (units), payload sizes, request/response summaries, and error messages.
           - Appends JSON lines with flock(File::LOCK_EX) to ~/.local/state/just3ws/youtube_requests.jsonl.
           - Emits OpenTelemetry trace events (youtube.api_request) on active spans and logs structured summaries.
           - Analyzes rolling window access patterns: detects redundant metadata queries (get_video repeat calls), upload latency bottlenecks, dominant quota consumers, and HTTP 403 quota exhaustion events.
         - YoutubeClient Full Instrumentation:
           - All token exchanges (fetch_access_token!), API requests (make_request), video queries (get_video, get_channel_info), updates (update_video), playlist management (add_playlist_item, delete_playlist_item, get_playlist_items), resumable chunked video uploads (upload_video), and WebVTT caption uploads (upload_caption) measure latency and log telemetry automatically.
         - CLI Commands:
           - bin/mp-youtube and bin/mp youtube:
             - Supports default overview, --recent (-r), --stats (-s [DAYS]), --errors (-e), --operation (-o), --tail (-f), --json (-j), and --clear.
         - Web Cockpit & API:
           - Endpoint GET /api/youtube_requests for programmatic telemetry feeds.
           - Outbound YouTube Data API v3 Telemetry & Optimization deck in Analytics & Intelligence tab of web dashboard.
         - Verification Status:
           - 226/226 RSpec tests passing (10 new specs for YoutubeRequestLoggerService and YoutubeClient instrumentation).
           - bin/mp-lint: 0 offenses, 0 errors, 0 Brakeman warnings, zero em dashes.
           - bin/mp service doctor: 0 errors, 0 warnings (100% healthy).
           - Daemon reloaded and active on port 32000.

       - STAGED ENQUEUE & RECORDING DATE INSPECTOR (2026-10-27):
         Enabled full UI promotion and contextual inspection of staged video recordings:
         - StagingPromotionService & Date Extraction:
           - Parses camera timestamps directly from filename (VID_YYYYMMDD_HHMMSS), companion sidecars (.yml), or APFS birthtime.
           - Extracts full metadata including recording date, relative age, file size, duration, GPS coordinates, and companion notes.
           - Atomically moves video files and companion sidecars (.yml, .state.json, .txt, .prompt) from staged/ to pending/.
           - Registers or updates MediaAsset with status :pending and triggers background conveyor processing.
         - Web Cockpit Integration:
           - Staged (Hold) column in Dashboard queue renders recording date badges (e.g. Oct 26, 2026, 12:14 PM), relative time, and series targets.
           - Added direct "⚡ Enqueue to Pending" buttons to cards and "⚡ Enqueue All" header button.
           - Added interactive Staged Recording Context & Promotion modal with full inspection, target series selector, and promotion trigger.
         - Verification Status:
           - 216/216 RSpec tests passing (8 new specs for StagingPromotionService and operations endpoints).
           - bin/mp-lint: 0 offenses, 0 errors, 0 Brakeman warnings, zero em dashes.
           - bin/mp service doctor: 0 errors, 0 warnings (100% healthy).
           - Daemon reloaded and healthy on port 32000.

       - TWO-PRONGED COGNITIVE ANALYZER (AFFECTIVE TONE & PINNABLE INSIGHTS) (2026-10-27):
         Implemented Classy Classifier (SentimentInsightClassifierService) across enrichment pipeline and CLI:
         - Prong 1 (Affective Tone Classifier):
           - Detects speaker emotional tone across 5 classes (frustrated_agitated, insightful_breakthrough, reflective_grounded, constructive_optimistic, neutral_pragmatic).
           - Flags anger, annoyance, and cognitive friction for mindfulness review before publication.
           - Provides concrete mindfulness reasons, delivery tempo (WPM) correlation, and friction excerpts with timestamps.
         - Prong 2 (Pinnable Insight Extractor):
           - Identifies high-value heuristics, mental models, epiphanies, and principles.
           - Maps soundbites to WebVTT cues or cadence-interpolated timestamps.
           - Generates ready-to-pin YouTube comments with discussion questions and social hooks for LinkedIn/Mastodon.
         - Pipeline & Model Integration:
           - Integrated into Lane 1 EnrichMediaAssetJob; persists structured sentiment analysis into MediaAsset#sidecar_data and sidecar YAML files.
           - Auto-populates lessons_learned and social_copy when empty.
           - Added MediaAsset helper methods (emotional_tone, mindfulness_flag?, pinnable_candidate?, etc.).
         - CLI Commands:
           - bin/mp-sentiment and bin/mp-classify (bin/mp sentiment, bin/mp classify).
           - Supports --flagged (-f), --insights (-i), --all (-a), --backfill (-b), and deep-dive asset inspection.
         - Cockpit Integration:
           - Added Affective Tone and Pinnable Insights card to app/views/media_assets/show.html.erb.
         - Verification Status:
           - 208/208 RSpec tests passing (11 new specs for SentimentInsightClassifierService).
           - bin/mp-lint: 0 offenses, 0 errors, 0 Brakeman warnings, zero em dashes.
           - bin/mp service doctor: 0 errors, 0 warnings (100% healthy).
           - Service active on port 32000; backfill completed for 252 transcribed assets.
     ═══════════════════════════════════════════════════════════════════════ -->

# AGENTS.md: Media Pipeline Agent Profile & Architecture

This document defines the agent architecture, system responsibilities, and operating boundaries for the standalone Rails 8 `media-pipeline` microservice.

## No AI Attribution, Anywhere

Never add AI-tool attribution to anything you produce - no `Co-Authored-By:` trailer naming an AI tool or model, no "Generated with ..." line or robot badge, no session links, and no "written by AI" note. This covers commits, PR titles and bodies, PR and issue comments, code comments, docs, tickets, and messages in every repository and session, and it overrides any tool default that adds attribution. Canonical text: zdots `AGENTS.md`. `.githooks/commit-msg` enforces this rule for commits.

---

## 1. Place in the Ecosystem

Mike Hall operates a personal operating system ("zdots") across interconnected repositories. His canonical owner identity is Mike Hall (`just3ws`, `mike@just3ws.com`). `media-pipeline` is an integration under that identity: it processes and publishes to his official YouTube channel `@just3ws-mike` (`Mike Hall`, consolidated from `@whoistechcmty`) and synchronizes the associated oral-history and engineering projects.

UGtastic and WHOIS Tech Community are the same community and oral-history project under historical name and branding changes, owned by Mike Hall (`just3ws`). The former `@whoistechcmty` YouTube handle and Patreon-era `whoistechcmty` identifier are preserved as historical project provenance, while the active channel handle (`@just3ws-mike`) and storage directory root (`just3ws-mike`) are consolidated under Mike's canonical identity. For community development and support, Mike's current priorities are UGtastic / WHOIS Tech Community and Phalanx Duel. Repository organizations and project branding remain intact.

```text
+-------------------------------------------------------------------------+
|                                  zdots                                  |
|         (Root local system platform: ~/.config/zsh, daemons, OTel)       |
+--------------------+--------------------------------+-------------------+
                     |                                |
                     v                                v
+-----------------------------------+  +----------------------------------+
|               adots               |  |              dehum               |
| (~/.homegit: global rules,        |  | (~/github.com/just3ws/dehum:     |
|  handoffs in ~/.config/adots/     |  |  forensic audio DSP restoration, |
|  handoffs/)                       |  |  60 Hz harmonic notch filters)   |
+--------------------+--------------+  +--------------+-------------------+
                     |                                |
                     +---------------+----------------+
                                     |
                                     v
+-------------------------------------------------------------------------+
|                       media-pipeline (This System)                      |
|  - Sole engine for video intake, ztranscribe STT, pgvector indexing     |
|  - Manages two-lane workflow: Quota-free enrich vs quota-gated publish  |
|  - Publishes to the official @just3ws-mike YouTube channel              |
|    as a Mike Hall / just3ws-owned project integration                   |
|  - Runs on https://media-pipeline.localhost:32000 (launchd daemon)      |
+------------------------------------+------------------------------------+
                                     |
                                     v Synchronizes canonical outputs
+-------------------------------------------------------------------------+
|                        just3ws.github.io                                |
|  - Static portfolio site, Jekyll build (https://www.just3ws.localhost)  |
|  - Consumes: _data/video_assets.yml, _data/transcripts/                |
|  - Authoritative source for: series definitions, CareerOS datalake,     |
|    historical interviews, and knowledge graph (_data/knowledge_graph)   |
+-------------------------------------------------------------------------+
```

### Companion Repositories & Their Roles
1. **`zdots` (`~/.config/zsh`)**: Platform root. Hosts core shell infrastructure, local daemons (OpenTelemetry collector on port 4318, OpenObserve on 5080, Jaeger on 16686/14318), and platform tools.
2. **`adots` (`~/.homegit`, bare repo, work-tree `$HOME`)**: Tracks dotfiles and stores cross-tool agent handoff logs in `~/.config/adots/handoffs/`.
3. **`just3ws.github.io` (`~/github.com/just3ws/just3ws.github.io`)**: Portfolio site and CareerOS datalake. Defines canonical media intake targets in `_data/media_intake_targets.yml` and receives synced video assets and transcripts from `media-pipeline`.
4. **`dehum` (`~/github.com/just3ws/dehum`)**: Specialized forensic audio DSP engine for 60 Hz electromagnetic hum elimination, impulse micro-arcing de-clicking (`adeclick`), and linear clock-drift correction (`fix_video.sh`).
5. **`wwworkremote` (`~/github.com/wwworkremote/wwworkremote`)**: Remote engineering market datalake and career matching platform.
6. **`phalanx-duel` (`~/github.com/phalanxduel/phalanx-duel`)**: Game engine and media assets.
7. **`ugtastic` (`~/github.com/ugtastic/ugtastic.github.io`)**: Community oral history archive and legacy interview transcripts.

---

## 2. Where to Find Information & Context

When working in `media-pipeline`, do not guess or perform blind filesystem searches. Use these authoritative context retrieval mechanisms:

### Cross-Tool Handoffs (Immediate Working Context)
- Read the most recent file in `~/.config/adots/handoffs/` at the start of every session before assuming context is missing.
- Format: `~/.config/adots/handoffs/YYYY-MM-DD[-N].md`. Shared across Antigravity, Claude Code, and Codex CLI.

### System & Architecture Knowledge Graphs (`graphify`)
- **Local Media Pipeline Graph**: Query `graphify-out/graph.json` (AST nodes, dependencies, method calls, call graphs):
  ```bash
  graphify query "<topic or symbol>" --graph graphify-out/graph.json --budget 800
  graphify explain "<node>" --graph graphify-out/graph.json
  graphify path "<source>" "<target>" --graph graphify-out/graph.json
  ```
- **Global Ecosystem Graph**: Query `~/.graphify/global-graph.json` to find cross-repo connections between `media-pipeline`, `just3ws`, `dehum`, and `wwworkremote`.

### CareerOS Datalake & Historical Content (Transcripts & Dossiers)
- To search 218 past video transcripts, 28 engineering roles, and 185 writings:
  ```bash
  ruby ../just3ws.github.io/bin/query_career_datalake.rb -s "<query>"
  ```
- To inspect curated entity relationships (interviews, episodes, concepts):
  Inspect `../just3ws.github.io/_data/knowledge_graph.json`.

### Centralized Pipeline Configuration (`PipelineConfigService`)
- All system paths, storage roots, ports, and companion repo paths resolve through `PipelineConfigService` backed by `config/pipeline_stages.yml`:
  - `PipelineConfigService.site_root`: Points to `~/github.com/just3ws/just3ws.github.io`.
  - `PipelineConfigService.dehum_root`: Points to `~/github.com/just3ws/dehum`.
  - `PipelineConfigService.local_root`: Points to `~/ai/media-pipeline`.
  - `PipelineConfigService.cloud_root_pattern`: Points to `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline`.

---

## 3. How to Get Help & Diagnostics

### Fast Diagnostic Doctor
```bash
bin/mp service doctor
```
Verifies launchd plist, Ruby shims, storage conventions across all series targets, PostgreSQL 18, OpenTelemetry on port 4318, port 32000 bindings, and disk space.

### Status, Queue Diagnosis & Intelligent Recovery
```bash
# Check queue counts, worker state, and YouTube quota units remaining
bin/mp status
bin/mp status --tsv

# Query detailed queue breakdowns, worker heartbeats, failed root causes, and blocked holds
bin/mp query
bin/mp queue
bin/mp query --failed
bin/mp query --blocked

# Intelligently retry or resume assets (Strategy A: resume upload, B: publish enriched, C: re-hydrate)
bin/mp retry <ID>
bin/mp retry <ID> --force
bin/mp retry --all-failed

# Resume paused queues and dispatch pending publications
bin/mp resume

# Daily activity reports and 24-hour observation window timeline
bin/mp report
bin/mp report -t 7

# Full manifest of all assets across database and disk queues
bin/mp inventory manifest
bin/mp inventory manifest --tsv

# Two-pronged affective tone & pinnable insight inspection
bin/mp sentiment --flagged      # Filter videos flagged for mindfulness review (frustration/anger)
bin/mp sentiment --insights     # Filter videos with pinnable takeaway candidates
bin/mp sentiment <ID_OR_FILE>   # Deep dive scores, friction quotes, and YouTube pinned comment
bin/mp sentiment backfill       # Backfill sentiment and insight extraction across all assets

# Outbound YouTube API telemetry, quota audits, and pattern optimization
bin/mp youtube                  # Overview of past 7 days usage, quota, and recent 10 requests
bin/mp youtube --stats          # Deep statistical breakdown, latency percentiles, and optimization tips
bin/mp youtube --recent 50      # Tabular history of recent outbound requests
bin/mp youtube --errors         # Filter exclusively to failed or quota-blocked requests
bin/mp youtube --tail           # Stream live YouTube API requests in real time

# Cross-reference an external directory or re-uploaded video
bin/mp inventory check /path/to/folder
bin/mp inventory retry <FILE_OR_ID>
bin/mp reconcile upload <ID> --video-id <VIDEO_ID> # attach an operator-verified upload without re-uploading
bin/mp reconcile upload <ID> --confirm-no-video # clear an expired session only after checking YouTube Studio

# Real-time daemon and process inspection
bin/mp service status
bin/mp service logs
```

### Web Cockpits & Observability Endpoints
- **Web Cockpit**: `https://media-pipeline.localhost` (Port 32000)
- **Solid Queue Mission Control**: `https://media-pipeline.localhost/jobs` (inspect, retry, or discard background jobs)
- **Database Profiling**: `https://media-pipeline.localhost/pghero`
- **GraphQL / GraphiQL Explorer**: `https://media-pipeline.localhost/graphiql`
- **Health Check**: `https://media-pipeline.localhost/up`
- **Capabilities & Discovery Manifest**: `https://media-pipeline.localhost/api/capabilities` and `https://media-pipeline.localhost/.well-known/media-pipeline-capabilities.json` (CLI: `bin/mp capabilities`, `bin/mp-capabilities`)
- **Sovereign YouTube Datalake Endpoints (0 API units)**: `https://media-pipeline.localhost/api/datalake`, `/api/drift`, `/api/plan`, `/api/taxonomy` (CLI: `bin/mp datalake <status|sync|seed|drift|plan|taxonomy|export>`)
- **Unified Read-Only Inquiry CLI**: `bin/mp inquire <topic>` (alias `bin/mp ask`)
- **YouTube API Telemetry Feed**: `https://media-pipeline.localhost/api/youtube_requests`
- **OpenTelemetry Traces**: Jaeger query at `http://127.0.0.1:16686`, OpenObserve at `http://127.0.0.1:5080`

### AI Agent stdio Protocol (MCP)
- Stdio MCP server registered in `mcp.json` and `.agents/mcp_config.json`, executable at `bin/mp mcp` (`bin/mcp_server.rb`), backed by `MediaPipelineMcpServer` and `PipelineInquiryService` (supports `initialize`, `server/discover`, `ping`, `tools/*`, `resources/*`, `prompts/*`, with JSONL audit logging to `log/mcp_inquiries.jsonl`).
- Tools exposed (18): `media_pipeline_status`, `media_pipeline_list_assets`, `media_pipeline_inspect_asset`, `media_pipeline_search_transcripts`, `media_pipeline_youtube_inquiry`, `media_pipeline_datalake`, `media_pipeline_drift`, `media_pipeline_publish_plan`, `media_pipeline_playlist_taxonomy`, `media_pipeline_query_queues`, `media_pipeline_blockages`, `media_pipeline_targets`, `media_pipeline_reports`, `media_pipeline_health`, `media_pipeline_capabilities`, `media_pipeline_read_context_doc`, `media_pipeline_trigger_scan`, `media_pipeline_retry_asset`.
- Resources exposed (11): `media-pipeline://status`, `media-pipeline://youtube`, `media-pipeline://datalake`, `media-pipeline://plan`, `media-pipeline://taxonomy`, `media-pipeline://targets`, `media-pipeline://blockages`, `media-pipeline://reports/latest`, `media-pipeline://capabilities`, `media-pipeline://docs/purpose-specification`, `media-pipeline://docs/architecture`.
- Prompts exposed (3): `pipeline_health_briefing`, `investigate_video`, `youtube_quota_and_queue_check`.

---

## 4. Required Invariants & Ground Truth

### Canonical Entity Naming
- **SCMC** is strictly **Software Craftsmanship McHenry County**. It is NEVER "Software Craftsmanship Movement", "Software Craftsmanship Meetup", "Software Craftsmanship Midwest", or "Supply Chain Management". Co-founded in late 2009 by Mike Hall, Ryan Gerry, and Jim Suchy.
- **Panoramic View** is a technique: the system-cartography investigation method.
- **Panoramic View Labs** (short code `PVL`, pronounced "Pavel") is the initiative name and organizational umbrella.
- **Pavel** is the Panoramic View specialist agent.
- **zdots** is the root local-system platform for the Panoramic View initiative and capabilities.

### Storage Conventions & On-Demand Invariants
- **Channel Drive Root**: strictly `just3ws-mike` (renamed from the legacy `whoistechcmty` directory root during the `@just3ws-mike` identity consolidation).
- **Local Ingress Symlink**: `~/ai/media-pipeline` is a symbolic link pointing directly to `~/Library/CloudStorage/GoogleDrive-mike@just3ws.com/My Drive/ai/media-pipeline`.
- **Cloud Base Pattern**: `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline/just3ws-mike/<series_slug>/<lifecycle_dir>/`.
- **Google Drive Sync Invariant**:
  `$HOME/ai` MUST NOT be registered under "Folders from your computer" (`My Mac`) in Google Drive Preferences. Google Drive's "My Mac" engine does not support on-demand dataless files and forces complete local SSD downloads of all files in the tree. On-demand streaming operates exclusively through Google Drive's "Folders from Drive" (`My Drive` / Apple FileProvider).
- **Target Series Slugs**:
  1. `the-sound-above` (The Sound Above)
  2. `errata` (The Sound Above: Errata)
  3. `ramblin-amblin` (Ramblin' & Amblin')
  4. `phalanx-duel` (Phalanx Duel)
  5. `marginalia` (UGtastic Marginalia)
  6. `studio-workbench` (Studio Workbench)
  - `panoramic-view-tracer` is an isolated public synthetic test target, not a
    production series. It must remain `test_only: true`, public, and bound to
    its dedicated tracer playlist. Only generated fixtures may enter its queues.
- **Lifecycle Queues**:
  `staged/`, `hydrating/`, `pending/`, `processing/`, `enriched/`, `processed/`, `failed/`, `corrupt/`, `blocked/`.
- **On-Demand Archive Residency**: Raw video uses local NVMe staging during active processing. Masters move into `processed/YYYY-MM/` in the Google Drive tree after publication verification. The move alone does not prove macOS has released local file data. Confirm the files are `dataless` and check free space before claiming storage was reclaimed. Never manually delete queue or archive masters as a space-recovery shortcut.

### Storage Triage & Incident Runbook
If local SSD space degrades or Google Drive triggers a flood of downloads:
1. **Immediate Pause**: Open Google Drive menu bar icon and select "Pause Syncing".
2. **Verify My Mac Roots**: Check `sqlite3 ~/Library/Application\ Support/Google/DriveFS/root_preference_sqlite.db "SELECT * FROM roots;"`. The table MUST be empty. If `ai` is present, remove it in Google Drive Preferences > My Mac > Stop syncing.
3. **Purge Temp Buffers**: Delete any partial download chunks: `rm -rf ~/ai/.tmp.drivedownload`.
4. **Verify Symlink Integrity**: Ensure `~/ai/media-pipeline` points to `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline`.
5. **Triage Perceived Corrupt/Failed Files**:
   - Check quarantine ledger: `cat ~/.local/state/just3ws/corrupt_intake.ltsv`.
   - Test container validity: `ffprobe -v error -show_entries format=duration <FILE>`.
   - If ffprobe succeeds, the file was quarantined due to a disk space stall (< 10 GB safety floor in `MediaStaging`), not actual corruption.
   - Restore using `bin/mp inventory retry <FILENAME_OR_ID>` or move from `corrupt/` back to `pending/`.

### The Ponytail Principle
Premature abstraction is the most expensive technical debt because you pay maintenance, testing, and cognitive taxes on code that serves zero real callers.
Climb the 4-rung ladder from the ground up:
1. **Rung 1: Omission (YAGNI)**: If speculative, zero lines of code carry zero bugs.
2. **Rung 2: Inlining (Constants Over Config)**: Hardcode sane defaults directly in place.
3. **Rung 3: Standard Library & Procedural Simplicity**: Use language built-ins before reaching for heavy abstractions.
4. **Rung 4: Annotated Seam (`# ponytail: <rationale>`)**: When taking a deliberate shortcut, mark it explicitly with upgrade trigger.

### Zero Em Dashes
Strictly zero em dashes (`\u2014`) allowed in any code, templates, documentation, or commit messages. Use colons, commas, semicolons, or parentheses.

---

## 5. Background Jobs & Two-Lane Decoupled Workflow

1. **Quota-Free Enrichment Lane (`EnrichMediaAssetJob`)**:
   - Audio extraction to 16kHz WAV mono.
   - `ztranscribe` Apple Silicon Metal GPU transcription (RTF < 0.15).
   - Metadata generation following Kent Beck rules and zero em dashes.
   - Cadence tempo (WPM), archetype, affective tone, and pinnable insight classification.
   - Vector chunking and pgvector embeddings.
   - Promotes master video to cloud `enriched/` buffer with 0 bytes left on host SSD.
2. **Quota-Gated Publishing Lane (`PublishMediaAssetJob`)**:
   - Supervised by `PublishDispatchJob` and `RoundRobinPublishSelectorService`, which checks `YoutubeQuotaService.can_afford?(:publish)` (501 endpoint units + 1 video insert call from the 100-call daily bucket).
   - Hard fail-closed transcription invariant: requires verified `ztranscribe` `transcript_text` and `transcript_vtt` prior to upload.
   - Resumable video upload (1,600 units / 1 insert call) and WebVTT captions upload (400 units).
   - Series playlist insertion (50 units) with membership lookup (1 unit) and title reconciliation (50 units).
   - Scheduled ephemerality sweep and duplicate playlist item removal (`EphemeralityService`).
   - Mirror master to cloud archive `processed/YYYY-MM/` and evict staging copy.
   - Synchronize `_data/video_assets.yml` to `just3ws.github.io` via `SiteSyncService`, and directly seed `zdots-brain` via `CanonicalTranscriptionEnqueueService`.

### Agent guardrails for user-directed publication

- `PublishDispatchJob` uses `RoundRobinPublishSelectorService` across active targets in ring priority order, selecting the oldest candidate within the winning target queue (`recorded_at`, then `created_at`). It is not scoped to a dashboard selection, source folder, or the assets in a title-review batch.
- Before dispatching or resuming a user-directed batch, inspect the full
  `MediaAsset.publish_ready` list in FIFO order, including asset IDs and title
  review states. A status count is not enough. The read-only command and
  interpretation are in `docs/operations.md` under **Publication batch preflight**.
- `generated` is not human approval. It is nevertheless eligible under the
  current publisher. `review_required` is the title state that causes a hold.
  Approval applies only to the specific IDs reviewed by the user.
- If the global list includes assets outside the requested group, do not
  assume that "all" means the whole database. Show the ordered candidates and
  ask which scope the user intends before allowing further dispatch. If an
  unrelated upload is already claimed, do not terminate or reset it. The
  operations pause control stops future claims across all lanes but does not
  cancel active work.
- `processed` does not prove canonical transcript registration. Check the
  per-asset `canonical_transcription_submitted` or
  `canonical_transcription_enqueue_failed` event. A `failed_exit_N` result
  lacks the child stderr, so report the failure without guessing its cause.
  Never inspect cookie files or browser credential stores for an agent.

---

## 6. Pre-Commit Verification Contract

Before every commit, run:
1. `bin/mp-lint`: Runs RuboCop, ERB Lint, Prettier, mdl, YAML validation, JSON validation, Mandoc lint, Brakeman (0 warnings), and zero em dashes check.
2. `bundle exec rspec`: 415 examples, 0 failures.
3. `bin/mp service doctor`: All 10 preflight categories passing.

@RTK.md

## Panoramic View instrumentation

Read `.agents/skills/panoramic-view/SKILL.md` before inspecting or changing
Panoramic evidence. Panoramic View is permanent instrumentation for normal
runs; the synthetic tracer is its control test. Preserve separate operational
and control cohorts. Compare by workflow and stable checkpoint ID, and retain
version, journey, run, and correlation identities. Calibrate representative
operational samples before proposing numeric SLO targets. `mp panoramic runs`,
`journey`, `compare`, and `calibrate` are read-only. `evaluate-slos` writes
window results; the default calibration policy has no targets or Alerts.

<!-- groma:start -->
## Groma

This project uses Groma. Before you scan, inspect, or curate architecture, or change files for a Backlog task, run `groma agent-instructions` and read the guide it names for that job. When it reports a first scan, ask the user whether they want you to curate the architecture. Do not edit Groma-owned architecture files directly.
<!-- groma:end -->
