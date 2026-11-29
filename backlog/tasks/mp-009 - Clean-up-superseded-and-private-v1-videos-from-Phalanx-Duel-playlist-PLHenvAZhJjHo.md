---
id: MP-009
title: >-
  Clean up superseded and private v1 videos from Phalanx Duel playlist
  (PLHenvAZhJjHo)
status: Done
assignee: []
created_date: '2026-11-27T15:32:38Z'
labels:
  - request
  - agent-reported
  - playlists
dependencies: []
priority: medium
ordinal: 17000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Audit of https://www.youtube.com/playlist?list=PLHenvAZhJjHo on 2026-11-27 (live yt-dlp vs media-pipeline datalake vs phalanxduel/game scripts/tutorials/manifest.json).

Live playlist currently has 26 items (22 public + 4 hidden private):
- 14 valid v2 guide episodes (ep-01, ep-03..ep-15) — KEEP
- 2 historical standalone demos (eH6VQa2Od3E #160, CdYwA0SG34M #159) — KEEP (note: description drift)
- 4 superseded v1 public duplicates — REMOVE NOW (204u API or 0u Studio):
  * Fax9WCreY8c (#475, old ep-06) -> superseded by Sao2I-__G10 (#519)
  * 56IffXxKVbM (#479, old ep-10) -> superseded by gP3FiiiWxIE (#523)
  * vzGigTVqByc (#482, old ep-13) -> superseded by 33vPLRXX8D4 (#526)
  * U1u8AwF_OmI (#484, old ep-15) -> superseded by FtxsBV0n9FA (#528)
- 4 private/unavailable v1 ghost items causing hidden-video warning — REMOVE NOW (204u API or 0u Studio):
  * YAnBdzdvQxQ (#472, old ep-03, private) -> superseded by cIgBZrdDVE0 (#516)
  * MucIU1Hq2G8 (#483, old ep-14, private) -> superseded by SsEbO-zg9bw (#527)
  * yg8-nTqxdd8 (#485, old ep-16, private) -> v2 #529 enriched
  * em4h4DQrDUw (#488, old ep-19, private) -> v2 #532 enriched
- 2 legacy v1 public items whose v2 replacements are enriched/queued — REMOVE AFTER Night 2 publishes #530 & #531 (102u API or 0u Studio):
  * g_kIYFa4FP4 (#486, old ep-17) -> wait for #530
  * 4dv7ViR10ZY (#487, old ep-18) -> wait for #531

Missing from live playlist (21 enriched v2 assets in Priority 1 queue, auto-publish on Night 2-3):
- #515 (ep-02), #529-#546 (ep-16..ep-33), #547 (demo guide), #548 (four suits)

Exact CLI commands (run after Priority 1 publishing drains or apply in YouTube Studio at 0u):
1. Immediate batch (8 items, 408u):
   bin/mp playlists remove --from PLHenvAZhJjHo Fax9WCreY8c 56IffXxKVbM vzGigTVqByc U1u8AwF_OmI YAnBdzdvQxQ MucIU1Hq2G8 yg8-nTqxdd8 em4h4DQrDUw --apply
2. Post-publish batch after #530 and #531 publish (2 items, 102u):
   bin/mp playlists remove --from PLHenvAZhJjHo g_kIYFa4FP4 4dv7ViR10ZY --apply
3. Datalake reconciliation (~25u or wait for 02:15 CT YoutubeDatalakeSyncJob):
   bin/mp datalake sync
4. Optional metadata hygiene: resolve description drift on #159 (CdYwA0SG34M) and #160 (eH6VQa2Od3E), and reorder playlist ep-01..ep-33 in Studio (0u).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Remove 4 superseded public v1 duplicates (Fax9WCreY8c, 56IffXxKVbM, vzGigTVqByc, U1u8AwF_OmI) from PLHenvAZhJjHo
- [x] #2 Remove 4 private/unavailable v1 ghosts (YAnBdzdvQxQ, MucIU1Hq2G8, yg8-nTqxdd8, em4h4DQrDUw) from PLHenvAZhJjHo
- [x] #3 Remove legacy v1 ep-17 (g_kIYFa4FP4) and ep-18 (4dv7ViR10ZY) after enriched v2 replacements #530 and #531 publish
- [x] #4 Confirm all 21 enriched v2 Phalanx Duel assets (#515, #529-#548) publish to PLHenvAZhJjHo and reconcile datalake via bin/mp datalake sync (Note: #548 canceled by operator 2026-11-28; all 33 tutorials + 3-min demo live, PLHenvAZhJjHo reconciled at 36 items with 0 privacy drift on 2026-11-29)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
