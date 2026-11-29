# UGtastic Lost-Media Matrix (Recovery & Restoration Ledger)

**Last Audited:** `2026-11-29`
**Canonical Sources:**

- Audit Snapshot: `~/.local/share/just3ws/ugtastic-audit/2026-11-29/matrix.json` (`272` historical rows)
- Vault Probe: `~/.local/share/just3ws/ugtastic-audit/2026-11-29/vault-media.jsonl` (`1,008` media files on `/Volumes/Dock_1TB/WITC`)
- Recovery Manifest: `config/ugtastic_recovery_manifest.yml` (`27` master-backed items)
- Reconciliation Spec: `docs/specs/ugtastic-wayback-historical-reconciliation.md`

This document isolates every UGtastic interview, video asset, and unidentified vault artifact that is **not** yet `PUBLISHED_PUBLIC` or `RECOVERABLE_MASTER` in the 27-item recovery manifest, so future recovery, outreach, and restoration sessions have exact forensic coordinates.

---

## 1. Confirmed Lost / Offline Interviews (No Master on `WITC`)

These recordings existed on third-party platforms or legacy YouTube IDs in Wayback captures, have no matching local master on `/Volumes/Dock_1TB/WITC`, and require external outreach, backup-drive discovery, or Wayback/archive-org media rescue.

| Matrix Key | Guest / Subject | Event / Era | Legacy Platform ID | Forensic Status & Notes |
| --- | --- | --- | --- | --- |
| `dan-rose-interview` | Dan Rose | WebVisions Chicago 2013 | `vimeo.com/85039494` | Exact Wayback capture (`2014-01-30`, WP post `2003`) embeds Vimeo `85039494`, which returns HTTP 404. Clip `176` on `WITC` is Jennifer Jones (`172`-`177` series). No named local media or transcript found. |
| `goto-2014-mike-lee` | Mike Lee | GOTO Chicago 2014 | `youtube:8ARkhF6uUuo` | Legacy YouTube `8ARkhF6uUuo` is offline. `WITC` (`WHOIS Tech Community - 100`) and live YouTube `7IQilJtLtx0` (`599.05s`) are his 2013 GOTO interview. Distinct 2014 master not found on `WITC`. |

### Written / Email Interviews (James Chesters, Not Lost Video)

Reclassified `2026-11-29` after recovering `welcome-james-chesters-to-ugtastic` (`2014-01-24`) from Wayback CDX: James Chesters (`@jameschesters`) contributed written email-based interviews to `ugtastic.com`. These have no `WITC` video masters because they were text-only articles, preserved in `just3ws.github.io/context/interviews-history/articles/`:

- `dmitri-grabov-interview`: Dmitri Grabov (Hacker News London, `2014-01-29`)
- `richard-mcallister-agile-perth`: Richard McAllister (Agile Perth, `2014-04-28`)
- `sunday-coder-club-sydney`: Dan Siepen (Sunday Coder Club, Sydney, `2014-04-28`)
- Plus `martijn-verburg-london-java`, `andrej-sidorov-nodejs-melbourne-node-js-meetup-group`, `ozberrypi` (Andrew Stone), `interview-andy-hicks-london-scala-usergroup`, and `mario-koppen-organiser-of-hadoop-munich`.

The recovered archive also contains Sean Massa's written essay `meetups-hard-work`.
All nine text records now live under `just3ws.github.io/context/interviews-history/articles/`.
The CareerOS generator indexes the eight Chesters interviews and Massa essay as publications,
including author, original URL, Wayback timestamp, and repository source path. The regenerated
CareerOS datalake reports 227 publications in the current site checkout.

### Recovered UGtastic Essays and Editorial Posts

Seventeen additional Wayback-recovered UGtastic posts were restored under
`just3ws.github.io/_posts/`; these are written archive material, not missing video assets:

- `about-why-does-ugtastic-exist`, `putting-ugtastic`, and `welcome-james-chesters-to-ugtastic`
- `many-hands-make-light-work`, `rip-dave-bost`, `meetups-easy`, and `tybci24m`
- `abandon-passive-lecture-structure-user-groups-tech-conferences`
- `defragmenting-ruby-community`, `dhh-cult-personality-problem`, and `four-women-developers-make-chicago-tech-community-awesome`
- `conference-speakers-human`, `ugtastic-mentioned-ruby5`, `put-another-brick-in-the-coderwall`, and `first-foss-story`
- `stories-early-days-tech-industry-art` and `ezra-zygmuntowicz-memorial`

These recoveries were sourced from the local Wayback corpus. They are included in the
CareerOS publication index through the existing `_posts` import path. Recovered interview
and essay text should remain classified as writing; absence of a video file is not evidence
of a lost recording for these records.

---

## 2. Transcript/Audio-Only & Visibility-Mismatch Records (Verify / Reconcile)

These records have preserved transcripts, YouTube IDs, or local masters, but are not yet cleanly reconciled as `PUBLISHED_PUBLIC`.

| Matrix Key | Guest / Subject | Current State | Platform / Local Evidence | Next Verification Action |
| --- | --- | --- | --- | --- |
| `youtube-J8iOl7g8az8` | Chet Hendrickson & Ron Jeffries | `TRANSCRIPT_OR_AUDIO_ONLY` | `youtube:J8iOl7g8az8` (`unavailable_to_authenticated_lookup`); full transcript + VTT preserved (`_data/transcripts/youtube-J8iOl7g8az8.yml`). | Compare `BUCKET/SCNA/WHOIS Tech Community - 179 - WHOIS Tech Community - 179 - Chet Hendrickson & Ron Jeffries.mp4` (`1642.51s`) against the live SCNA 2013 upload (`video_assets.yml`) and `youtube-J8iOl7g8az8.yml` to confirm if `179` is the lost `J8iOl7g8az8` master or a duplicate of the published SCNA 2013 video. |
| `goto-2014-ola-bini` | Ola Bini | `PUBLISHED_VISIBILITY_MISMATCH` | `youtube:wieHApXi9Ds` (`1034.31s`) matches `WITC` candidate (`1034.24s`). | Verify recording year (2013 vs 2014) and link `wieHApXi9Ds` cleanly in `interviews.yml` / `video_assets.yml`. |
| `ugtastic-update-1-returning-to-production-and-scna-2013-sponsorship` | Mike Hall | `PUBLISHED_VISIBILITY_MISMATCH` | Private on YouTube; `TBD/WHOIS Tech Community - 198 - WHOIS Tech Community - 198 - UGtastic Update #1.mp4` (`231.32s`). | Editorial review decision on making private YouTube upload public. |
| `ugtastic-update-2-community-stickers-and-eve-of-scna-2013` | Mike Hall | `PUBLISHED_VISIBILITY_MISMATCH` | Public `Dx6lBGWCm_w` (`142.13s`); `TBD/WHOIS Tech Community - 197 - WHOIS Tech Community - 197 - UGtastic Update #2.mp4`. | Link `Dx6lBGWCm_w` in `interviews.yml` / `video_assets.yml` (currently marked `local_master`). |

---

## 3. Unidentified Local Vault Media (Orphaned / Anonymous Paths on `WITC`)

Out of `1,008` probed files on `/Volumes/Dock_1TB/WITC`, `69/69` deleted-name WebMs and `38/39` `GOTO Unpublished` / `TBD` samples matched existing transcripts/durations. The remaining unidentified artifacts are listed below for future inspection:

| Vault Relative Path | Media Type / Duration | Audit Notes |
| --- | --- | --- |
| `TBD/Movie on 7-8-15 at 6.35 PM.mov` | `6.30s` video | Only `sample-matches.json` item with `0` transcript or duration candidates (likely a short test/intro clip). |
| `BUCKET/SCNA/Movie on 11-9-12 at 1.16 PM.mov` | Anonymous MOV (`dur=None` in probe) | Unidentified 2012 SCNA recording; requires manual `ffprobe` / playback inspection. |
| `BUCKET/SCNA/interview.mp4` | Anonymous MP4 (`dur=None` in probe) | Unidentified SCNA file; requires manual `ffprobe` / playback inspection. |
| `BUCKET/WindyCityRails/Movie on 9-6-12 at 1.05 PM.mp4` | Anonymous MP4 (`dur=None` in probe) | Unidentified 2012 WindyCityRails clip; requires manual `ffprobe` / playback inspection. |
| `consolidated/whoistechcmty/_unsorted/pending/Dropbox2/Sony Camcorder/2012-09-06/M2U00099.MPG` | Raw camcorder MPG (`dur=None`) | Dated `2012-09-06` (WindyCityRails 2012); likely raw B-roll or already-edited source. |
| `consolidated/whoistechcmty/_unsorted/pending/Dropbox2/Sony Camcorder/2012-09-06/M2U00102.MPG` | Raw camcorder MPG (`dur=None`) | Dated `2012-09-06` (WindyCityRails 2012); likely raw B-roll or already-edited source. |
| `consolidated/whoistechcmty/_unsorted/pending/Dropbox2/Sony Camcorder/2012-09-06/M2U00107.MPG` | Raw camcorder MPG (`dur=None`) | Dated `2012-09-06` (WindyCityRails 2012); likely raw B-roll or already-edited source. |

---

## 4. Matrix Alias & Non-Interview Exclusions (`46` Remaining `UNRESOLVED` Rows)

The remaining `46` `UNRESOLVED` (`state=null`) rows in `matrix.json` fall into two non-lost categories:

1. **Duplicate / Alias Slugs (`~27` rows):** Alternate Wayback URLs or unlinked conference slugs whose interviews are already `PUBLISHED_PUBLIC` (e.g., `adewale-oshinye`, `charles-oliver-nutter`, `corey-haines`, `dave-thomas`, `david-heinemeier-hansson`, `dean-wampler`, `evan-light`, `j-c-grubbs`, `james-edward-gray`, `kevin-zolkiewicz`, `sandro-mancuso`, `sean-massa`, `stephen-anderson`, `trek-glowacki`, `windycityrails-2011-bryan-liles`).
2. **WordPress Taxonomy & Essay Slugs (`~19` rows):** Category, role-tag, and blog-post URLs captured by the Wayback crawl (`archived`, `author`, `blogger`, `community-influencer`, `conference-organizer`, `podcaster`, `query`, `speaker`, `teacher`, `users-group-organizer`, `a-refreshing-group-in-chicago`, `alternative-s-in-net`, `chicago-big-shoulders-big-data`, `community-makes-code-more-interesting-at-madison-ruby`, `extra-extra-read-all-about-it-chicago-tribune-supporting-chicago-tech-community`, `getting-chippy-with-chipy`, `ideas-like-a-thunderbolt`, `midwestern-and-east-coast-ruby-community`, `net-in-the-top-left-corner-of-the-usa`, `tech-community-in-denver-boulder`, `the-digital-natives-are-restless`, `zach-and-i-first-met-at-software-craftsmanship`).
