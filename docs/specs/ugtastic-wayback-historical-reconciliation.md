# UGtastic Wayback Machine Historical Reconciliation and Remediation Plan

**Date:** `2026-11-29`
**Local Archived Wayback Corpus:** `~/.local/share/just3ws/wayback-corpus/ugtastic/` (`44` archived HTML snapshots across 3 site eras, `0` failures, `cdx_root.json`, `cdx_all_urls.json`, `extracted_eras.json`, `reconciliation_report.json`)
**Cross-Verified Against:**

- Live `@just3ws-mike` YouTube datalake (`42` playlists, `461` owned videos, synced `2026-11-29`)
- `just3ws.github.io/_data/interviews.yml` (`185` entries) and `video_assets.yml` (`344` assets)
- `just3ws.github.io/context/interviews-history/transcripts/`

---

## 1. Local Historical Corpus and Site Evolution (Drift Over Time)

All `44` conference index pages, pagination pages, and era root snapshots have been permanently archived locally at `~/.local/share/just3ws/wayback-corpus/ugtastic/pages/` so future lookups require zero Wayback Machine traffic.

### Site Architecture Drift Across Three Eras

1. **Era 1 (2012-2013 Early Site / WordPress Transition):**
   - Root navigation listed 4 parent conferences (`/conference/chicago-web-conf/`, `/conference/goto-chicago/`, `/conference/software-craftsmanship-north-america/`, `/conference/windycityrails/`) plus standalone series pages (`/conferences/goto-chicago-2013-interviews/`, `/conferences/webvisions-chicago-2013-interviews/`, `/conferences/software-craftsmanship-north-america-2013-interviews/`).
2. **Era 2 (2014-2015 Peak Active WordPress Site):**
   - Canonical taxonomy moved to `/category/conferences/<slug>/` with paginated archives (`page/2`, `page/3`):
   - `SCNA 2011` (`11`), `SCNA 2012` (`19`), `SCNA 2013` (`10`)
   - `WindyCityRails 2012` (`15`), `ChicagoWebConf 2012` (`9`)
   - `GOTO Chicago 2013` (`11`), `WebVisions Chicago 2013` (`10`)
   - `RailsConf Chicago 2014` (`29` across 3 pages), `GOTO Chicago 2014` (`4` in July 2014 snapshot), `GOTO Chicago 2015` (`1` in Feb 2015 snapshot)
3. **Era 3 (2017-2020 Static Archive Rebuild, `2019-07`/`2019-08` snapshots):**
   - Static masonry grid at `https://www.ugtastic.com/` (`189` interview cards total) and `/conferences/<slug>` (`10` conference pages).
   - **Critical recovery artifact:** Every Era 3 card embeds its original legacy YouTube video ID in its thumbnail URL (`https://i.ytimg.com/vi/<VIDEO_ID>/mqdefault.jpg`).
   - **Notable Era 3 drift:** `WindyCityRails 2012` was mis-slugged as `windycityrails-chicago-2011` (`13` cards); `SCNA 2012` dropped from `19` to `8` cards; `GOTO Chicago 2013` dropped from `11` to `4` cards; `GOTO Chicago 2015` only captured `6` cards (whereas `@just3ws-mike` holds `23`). Conversely, `RailsConf 2014` grew to `31` cards and `GOTO Chicago 2014` grew to `22` cards.

---

## 2. Conference-by-Conference Historical Reconciliation Matrix

| Conference | Era 2 (2014-15) | Era 3 (2019) | Historical Union | Current `@just3ws-mike` Playlist | Missing from `@just3ws-mike` |
|---|---:|---:|---:|---:|---:|
| **SCNA 2011** | 11 | 8 | 12 | **12** | **0** *(100% present)* |
| **SCNA 2012** | 19 | 8 | 19 | **21** | **0** *(100% present; `5rardEzrQOk` = Uncle Bob)* |
| **SCNA 2013** | 10 | 15 | 15 | **14** | **1** *(Gary Bernhardt Programmer Jokes: local master only)* |
| **WindyCityRails 2012** | 15 | 13 | 15 | **15** | **0** *(100% present; `M7hp_48k2OQ` Kevin Z., `xs9zpxP_Gg8` Bryan Liles)* |
| **ChicagoWebConf 2012** | 9 | 7 | 9 | **8** | **0** missing videos *(verify if Paul Baker `Etj42t6YM64` belongs here)* |
| **GOTO Chicago 2013** | 11 | 4 | 11 | **10** | **0** missing videos *(verify if Mike Stringer `u_owTuCtx5k` belongs here)* |
| **WebVisions Chicago 2013** | 10 | 7 | 11 | **5** | **6 missing** *(5 have local transcripts)* |
| **RailsConf Chicago 2014** | 29 | 31 | 31 | **16** | **14 missing** *(4 have local transcripts; 5 are repeat guests)* |
| **GOTO Chicago 2014** | 4 | 22 | 22 | **17** | **5 missing** *(2 have local transcripts; 3 are repeat guests)* |
| **GOTO Chicago 2015** | 1 | 6 | 6 | **23** | **0** *(`@just3ws-mike` is more complete than Wayback)* |
| **Non-Conference (Era 3)** | - | - | - | **39** | **2 missing** *(both have local transcripts)* |

**Legacy YouTube ID Check (1 API unit, `videos.list`):** All `27` original legacy YouTube IDs extracted from the 2019 `ugtastic.com` thumbnails returned **0 live / 27 gone or private**, confirming the original UGtastic YouTube channel uploads are offline and recovery depends on local masters, backup drives, or preserved transcripts.

---

## 3. Exact Gap Inventory (27 Missing Videos Total)

### A. RailsConf Chicago 2014 (`14` Missing Videos)

#### A1. Repeat Guests (Distinct RailsConf 2014 Interviews Missing from `@just3ws-mike`, `5`)

These guests appear in other playlists on `@just3ws-mike`, but their **RailsConf 2014** interviews are missing:

1. **Andy Maleh** | Orig YT: `QZaSffPuB58` | Local transcript: No *(channel has SCMC talk `VmtLgKntwq0`, not RailsConf 2014)*
2. **Jen Myers** | Orig YT: `Pvbx7CLV6nI` | Local transcript: No *(channel has SCNA 2012 `en6xSNFYNLE`, not RailsConf 2014)*
3. **Justin Searls** | Orig YT: `gY2NXYrVpMg` | Local transcript: No *(channel has SCNA 2012 `6JB7o8I4Uy4`, not RailsConf 2014)*
4. **Chad Fowler** | Orig YT: `eswJqoIqgn0` | Local transcript: No *(channel has GOTO 2015 `2Xyy_PwzPws`, not RailsConf 2014)*
5. **Ray Hightower** | Orig YT: `3IqsLkzFQh0` | Local transcript: No *(channel has SCNA 2011 `XZqGbf5C76E`, not RailsConf 2014)*

#### A2. Guests Completely Absent from `@just3ws-mike` (`9`)

6. **Zassmin Montes de Oca** (Women Who Code) | Orig YT: `owGoCLUttek` | Local transcript: **YES** (`interview_with_zassmin_montes_de_oca_the_exec_director_with_women_who_code_at_railsconf_2014.txt`)
7. **Nitin Dhaware & Dnyaneshwar Nerkar (Gyani)** | Orig YT: `40iicwHdsaA` | Local transcript: **YES** (`interview_with_nitin_dhaware_and_dnyaneshwar_nerkar_gyani_at_railsconf_2014.txt`)
8. **Jonathon Kresner** (AirPair) | Orig YT: `InvqC7qdrfU` | Local transcript: **YES** (`interview_with_jonathon_kresner_founder_airpair_at_railsconf_2014.txt`)
9. **Liz Abinante** (Girl Develop It Chicago) | Orig YT: `_xvnXHB5MsQ` | Local transcript: **YES** (`interview_with_liz_abinante_co-leader_girl_develop_it_chicago_at_railsconf_2014.txt`)
10. **Justin Gordon** | Orig YT: `y4SsbKTUcJE` | Local transcript: No
11. **Javier Ramirez** (*What is REST?*) | Orig YT: `ugrH5XZ9SNw` | Local transcript: No
12. **Jeremy Green** (*Authentication in SOA*) | Orig YT: `382zofMYsFA` | Local transcript: No
13. **Mike Pack** (Full Stack Meetup Denver) | Orig YT: `hPORieSGyR8` | Local transcript: No
14. **Leah Silber** | Orig YT: `kK69oJS-jRw` | Local transcript: No

### B. WebVisions Chicago 2013 (`6` Missing Videos)

15. **Brad Nunnally** | Orig YT: `3Wfai42BISc` | Local transcript: **YES** (`brad_nunnally.txt`)
16. **Shay Howe & Russ Unger** | Orig YT: `HuvdPrK4Yto` | Local transcript: **YES** (`shay_howe_russ_unger.txt`)
17. **Jason Ulaszek** | Orig YT: `vryY1FaQbhM` | Local transcript: **YES** (`jason_ulaszek.txt`)
18. **Brad Smith** (Founder, WebVisions) | Orig YT: `1_k9cryvwY8` | Local transcript: **YES** (`brad_smith.txt`)
19. **Adam Connor** | Orig YT: `eyM7PAbvucY` | Local transcript: **YES** (`adam_connor.txt`, `adam_connor01.txt`)
20. **Dan Rose** | Orig YT: *(Era 2 URL only)* | Local transcript: No

### C. GOTO Chicago 2014 (`5` Missing Videos)

#### C1. Repeat Guests (Distinct GOTO 2014 Interviews Missing from `@just3ws-mike`, `3`)

21. **Ola Bini** | Orig YT: `LlKdWx2YybU` | Local transcript: No *(channel has GOTO 2013 `51nQ3OVFFCU`, not GOTO 2014)*
22. **Mike Lee** | Orig YT: `8ARkhF6uUuo` | Local transcript: No *(channel has GOTO 2013 `7IQilJtLtx0`, not GOTO 2014)*
23. **Trisha Gee** | Orig YT: `sZee7lRAUF4` | Local transcript: No *(channel has GOTO 2015 `N9e36bDgi8k`, not GOTO 2014)*

#### C2. Guests Completely Absent from `@just3ws-mike` (`2`)

24. **Niley Barros** (GOTO Chicago Organizer) | Orig YT: `iODvvIo5400` | Local transcript: **YES** (`interview_with_niley_barros_an_organizer_with_goto_chicago_2014.txt`)
25. **Leslie Borrell & Alberto Silveira** (Amplify Access) | Orig YT: `sv_T0gM8zaA` | Local transcript: **YES** (`interview_with_leslie_borrell_alberto_silveira_from_amplify_access_at_goto_chicago.txt`)

### D. Non-Conference / Community Interviews Missing from `@just3ws-mike` (`2`)

26. **Amanda Harlin & Jesse Harlin** (OKCjs / Thunder Plains / Techlahoma) | Orig YT: `OHOAs6H40mU` | Local transcript: **YES** (`interview_with_amanda_and_jesse_harlin_from_okcjs_thunder_plans_and_techlahoma.txt`)
27. **Rainey Reitman & Sina Khanifar** (Contact Congress) | Orig YT: `NJVMLO96bBo` | Local transcript: **YES** (`interview_with_rainey_reitman_sina_khanifar_about_the_contact-congress_project.txt`)

### E. Two Minor Era 2 Classification Verifications (`0` Missing Videos)

- **Paul Baker** (`Etj42t6YM64`): Appeared in Era 2 `chicago-web-conf-2012-interviews`, currently in `Developer Community`. Confirm whether it was recorded at ChicagoWebConf 2012 or a separate Webitex office visit (transcript says *"sitting here in the Webitex office"*).
- **Mike Stringer** (`u_owTuCtx5k`): Appeared in Era 2 `goto-chicago-2013-interviews`, currently in `Developer Community` (Data Science Chicago). Confirm whether it was recorded at GOTO Chicago 2013 or a standalone meetup.

---

## 4. Phased Remediation Plan

### Phase 1: Search Physical / Cloud Master Archives for the 27 Missing Video Files (0 API Units)

- Search external drives, Google Drive archive folders, NAS/Time Machine backups, and legacy `@just3ws-archive` / Vimeo exports for the **27** missing filenames or original YouTube IDs above.
- **High-priority subset (`13` videos):** We already possess their complete transcripts in `just3ws.github.io/context/interviews-history/transcripts/`, which means the original audio/video files were previously processed locally at some point.
- Also locate the local master for **Gary Bernhardt** (`gary-bernhardt-programmer-jokes-scna-2013`) so SCNA 2013 reaches `15/15`.

### Phase 2: Stage and Publish Recovered Masters via `media-pipeline`

- Drop any recovered video masters into `~/ai/media-pipeline/just3ws-mike/the-sound-above/staged/` with canonical conference metadata (`| RailsConf 2014`, `| WebVisions 2013`, `| GOTO 2014`) and verified transcripts.
- Each published video automatically receives captions, AV grading, `UGtastic Interviews` + conference playlist assignment, and datalake tracking (estimated `552u` per video).

### Phase 3: Index Preserved Transcript-Only Interviews on `just3ws.com` (`13` Entries)

- For any of the `13` transcript-preserved interviews whose video masters cannot be recovered, publish them as **Transcript-Only Oral History Records** in `just3ws.github.io/_data/interviews.yml` and `video_assets.yml` (with their original Wayback URL + legacy YouTube ID provenance) so the historical record on `just3ws.com` is 100% complete even where video is lost.
- Also add `1N7OFTtVtWY` (Dean Wampler, GOTO 2013) and `9_4d6IBt_uI` (Adewale Oshineye, SCNA 2012) to `interviews.yml` and `video_assets.yml`, and deduplicate the 8 confirmed duplicate YouTube IDs (`PeyzIoZh6tw`, `D8KqeuEBhvc`, `wyLOeVlvHgc`, `Mn2T9LUsA1M`, `uoJUF1cxeCU`, `5umGKgZlqIw`, `-RpPLgSF0kQ`, `KZQW9oL9Gfo`).

### Phase 4: Unlist/Private Confirmed Duplicate Uploads in YouTube Studio (`0` API Units)

- In YouTube Studio, switch the `8` confirmed duplicate uploads (already removed from all public playlists on `2026-11-29`) to `unlisted` or `private` so channel search only surfaces canonical entries.

---

## 5. `/Volumes/Dock_1TB/WITC` Recovery Manifest (`26 / 28` Masters Located, `2026-11-29`)

Read-only scan of `/Volumes/Dock_1TB/WITC` (`45,187` files, `1,004` media files) located **26 of the 28** missing video masters (only **Dan Rose** from WebVisions 2013 and a distinct **Mike Lee** GOTO 2014 recording were not found):

### RailsConf 2014 (`14 / 14` Located)

1. `BUCKET/RailsConf 2014/Interview with Andy Maleh at RailsConf 2014.mp4` (`219.4 MB`)
2. `BUCKET/RailsConf 2014/Jen Myers promotes Rails Girls Summer of Code 2014 event.mp4` (`51.6 MB`)
3. `BUCKET/RailsConf 2014/Interview with Justin Searls creator of Lineman.js at RailsConf 2014.mp4` (`179.4 MB`)
4. `BUCKET/WHOIS Tech Community - 033 - Interview with Chad Fowler founder RubyConf & RailsConf.mp4` (`246.0 MB`)
5. `BUCKET/RailsConf 2014/Interview with Ray Hightower announcing RubyCaribe at RailsConf 2014.mp4` (`93.6 MB`)
6. `BUCKET/RailsConf 2014/Interview with Zassmin Montes de Oca the Exec. Director with Women Who Code at RailsConf 2014.mp4` (`66.6 MB`)
7. `BUCKET/RailsConf 2014/Interview with Nitin Dhaware and Dnyaneshwar Nerkar (Gyani) at RailsConf 2014.mp4` (`108.7 MB`)
8. `BUCKET/RailsConf 2014/Interview with Jonathon Kresner founder AirPair at RailsConf 2014.mp4` (`191.1 MB`)
9. `BUCKET/RailsConf 2014/Interview with Liz Abinante co-leader Girl Develop It Chicago at RailsConf 2014.mp4` (`79.7 MB`)
10. `BUCKET/RailsConf 2014/Interview with Justin Gordon on how his presentation evolved at RailsConf 2014.mp4` (`179.4 MB`)
11. `BUCKET/RailsConf 2014/Interview with Javier Ramirez on his presentation "What is REST?" at RailsConf 2014.mp4` (`174.8 MB`)
12. `BUCKET/RailsConf 2014/Interview with Jeremy Green on his Authentication in SOA talk at RailsConf 2014.mp4` (`111.0 MB`)
13. `BUCKET/RailsConf 2014/Interview with Mike Pack organizer w-Full Stack Denver & Denver.rb at RailsConf 2014.mp4` (`238.0 MB`)
14. `BUCKET/RailsConf 2014/Interview with Leah Silber  co-org EmberConf, GoGaRuCo, and RailsConf at RailsConf 2014.mp4` (`67.2 MB`)

### WebVisions Chicago 2013 (`5 / 6` Located)

15. `BUCKET/WebVision/WHOIS Tech Community - 172 - WHOIS Tech Community - 172 - Brad Nunnally.mp4` (`110.5 MB`)
16. `BUCKET/WebVision/WHOIS Tech Community - 173 - WHOIS Tech Community - 173 - Brad Smith.mp4` (`120.4 MB`)
17. `BUCKET/WebVision/WHOIS Tech Community - 174 - WHOIS Tech Community - 174 - Shay Howe & Russ Unger.mp4` (`173.0 MB`)
18. `BUCKET/WebVision/WHOIS Tech Community - 175 - WHOIS Tech Community - 175 - Adam Connor.mp4` (`70.0 MB`)
19. `BUCKET/WebVision/WHOIS Tech Community - 177 - WHOIS Tech Community - 177 - Jason Ulaszek.mp4` (`122.8 MB`)

- *Not found:* **Dan Rose**

### GOTO Chicago 2014 (`4 / 5` Located)

20. `BUCKET/GOTO Chicago/New Folder With Items 2/Interview with Ola Bini creator of Ioke and JRuby contributor.mp4` (`199.9 MB`)
21. `BUCKET/GOTO Chicago/GOTO Chicago 2014/Interview with Trisha Gee on building a buzzword-compliant web app at GOTO Chicago 2014.mp4` (`122.3 MB`)
22. `BUCKET/GOTO Chicago/GOTO Chicago 2014/Interview with Niley Barros an organizer with GOTO Chicago 2014.mp4` (`127.8 MB`)
23. `BUCKET/GOTO Chicago/WHOIS Tech Community - 032 - Interview with Leslie Borrell & Alberto Silveira from Amplify Access at GOTO Chicago.mp4` (`159.0 MB`)

- *Verify:* **Mike Lee** (only GOTO 2013 `WHOIS Tech Community - 100` found; may have been cross-listed on the 2019 GOTO 2014 page).

### Non-Conference Community (`2 / 2` Located)

24. `BUCKET/harlin/Interview with Amanda and Jesse Harlin from OKC.js, Thunder Plans, and Techlahoma.mp4` (`172.4 MB`)
25. `BUCKET/WHOIS Tech Community - 038 - Interview with Rainey Reitman & Sina Khanifar about the Contact-Congress project.mp4` (`328.6 MB`)

### SCNA 2013 (`1 / 1` Located)

26. `BUCKET/SCNA/SCNA 2013/WHOIS Tech Community - 196 - WHOIS Tech Community - 196 - #scna 2013 - programmer jokes while waiting for Gary Bernhardt who's.mp4` (`6.2 MB`)

**Publishing Quota Estimate:** The 26 videos total an estimated `14,352u` at `552u` each, including both playlist memberships. The manifest groups them into waves of 7 (`3,864u`), 17 (`9,384u`), and 2 (`1,104u`).
