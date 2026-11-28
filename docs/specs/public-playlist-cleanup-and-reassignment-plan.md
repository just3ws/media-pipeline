# Public Playlist Cleanup and Conference Reassignment Plan

Generated from the `2026-11-27` sovereign YouTube datalake snapshot and cross-verified on `2026-11-28` against the canonical `just3ws.localhost` UGtastic dataset (`just3ws.github.io/_data/interviews.yml`, `video_assets.yml`, `interview_conferences.yml`, and `interview_communities.yml`, `0` API units) across all public playlists on `@just3ws-mike` (`channel_id: UCAyLLkogK2UnjpGmyCTwjiw`).

## 1. Execution Window and Quota Budget

- **Priority 1 (Night 2, `2026-11-28`, Complete)**: Published `21` enriched videos (`9,736u`, `0` errors), synced `42` playlists, and auto-created `The Sound Above: Companion Conference Talks & Keynotes` (`PLcScjeWvM7NA`).
- **Priority 2 (Night 3, `2026-11-29` after `02:00 CT`)**: Publish final `2` enriched videos (`#548` + `#512`, `~1,002u`) + `02:15 CT` datalake sync (`~25u`), leaving **`~8,900u` spare** to run **every** removal, conference/community reassignment, and hygiene update below in one clean pass (`~2,059u` total including `MP-009` `306u`).
- **Zero-Quota Option**: Any removal or playlist privacy change can also be done manually in YouTube Studio at `0` API units; `YoutubeDatalakeSyncJob` reconciles automatically at `02:15 CT`.

## 2. Remove Inappropriate, Stray, and Misfiled Videos

- [x] **2a. Stray Third-Party Shorts (`16` removals across 6 playlists)**: Removed manually in YouTube Studio (`0` API units).
- [x] **2b. Smoke Test & Private Phalanx Ghosts (`10` removals)**: Removed manually in YouTube Studio (`0` API units).
- [x] **GOTO 2014 Keynote (`PhYUvtifJXk`, Camille Fournier)**: Intentionally retained as the seed example for `The Sound Above` Interview-to-Presentation mapping matrix (see `docs/specs/sound-above-interview-presentation-mapping-plan.md`); move to `The Sound Above: Companion Conference Talks & Keynotes` (`PLcScjeWvM7NA`, `102u`).
- [ ] **2c. Misfiled SCNA 2012 Video in SCNA 2013 Playlist (`1` removal, `51u`)**: `dDtdxSmfwtE` (*Sandro Mancuso on Software Craftsmanship and Practice | SCNA 2012*) is mapped to `SCNA 2012` in `interviews.yml` and is already present in `PLgmTADxYKzzZ-omMjhzhTt50eCCuKK51C`. Remove the duplicate entry from `SCNA 2013`:

```bash
bin/mp playlists remove --from PLgmTADxYKzzapHQE_7ll59sXYzFighQCT dDtdxSmfwtE --apply
```

## 3. Add Verified Missing Conference & Community Interviews (`24` confirmed + `2` verify-first, `1,200u`–`1,300u`)

Cross-verified against `just3ws.github.io/_data/interviews.yml` and `video_assets.yml`:

```bash
# SCNA 2011 Interviews (+4: Charlie Baker #39, Ross #85, London SC #132, Sandro Mancuso & Tom Brand)
bin/mp playlists add --to PLgmTADxYKzzYx1PZlBevlg7jKyUeFpQ8W OZKOiXBuAYg K3dYOLLEXoc EM7NnAM7GDg NbeAYnAgURU --apply

# SCNA 2012 Interviews (+1: Jen Myers #92)
bin/mp playlists add --to PLgmTADxYKzzZ-omMjhzhTt50eCCuKK51C en6xSNFYNLE --apply

# SCNA 2013 Interviews (+6 confirmed in interviews.yml: Carina C Zona #80, Katrina Owen #95, Eric Kingery #86, Zachary Shaw #109, Stephen Anderson #108, Sandro Mancuso #195)
bin/mp playlists add --to PLgmTADxYKzzapHQE_7ll59sXYzFighQCT Hn0FNJfiWBs qXfDi_BjtMk mO09DY77mds LBq6ap9um4o N9XF3M7-lus -rmaKfxwgnk --apply

# GOTO 2013 Interviews (+6: Kresten Thorup #97, Mike Lee #102, Mike Miller #103, Ryan Slobojan #106, Dan North, Hadi Hariri)
bin/mp playlists add --to PLgmTADxYKzzYKdyO4oJ04tY28LITr9MLm eKMO0rwGC9Q 7IQilJtLtx0 Ew0Ar0ILNRE 4MR-416W_XE Bp2lAiqGEMk pOl23zYt_Nw --apply

# GOTO 2015 Interviews (+1: Charles Nutter #82)
bin/mp playlists add --to PLgmTADxYKzzY6zF2GFV8IREdI7CXE2zEZ adNTzHLG108 --apply

# WebVisions 2013 Interviews (+2 confirmed in interviews.yml: Carolyn Chandler #81, John Servin #94)
bin/mp playlists add --to PLgmTADxYKzzbVGRPPXB0z2rePbjLtJ_nM tByBBWHPpFU ceIyRCyiAlE --apply

# WindyCityRails 2011-2012 Interviews (+1: Jen Lindner & Milan Dobrota)
bin/mp playlists add --to PLgmTADxYKzzbtHZ0VEw7vJ7Fc_RAB4oTW KJQcItcowbs --apply

# SCMC Archive (+1: Andy Lester Part 2 #213)
bin/mp playlists add --to PLC2qBbsulKdk SFSAqqmPNFI --apply

# Developer Community, User Groups & Meetup Interviews (+2 non-conference interviews missing from PLMieFbUNB3hM: Dave Thomas, Giles Bowkett)
bin/mp playlists add --to PLMieFbUNB3hM RaCRLFLgbR4 Mn2T9LUsA1M --apply
```

### 3a. Verify-Before-Adding Edge Cases (`video_assets.yml` Only, Not in `interviews.yml`)

Confirm whether these two uploads are distinct Part 2 interviews or duplicate uploads before running `--apply` (`100u`):

- **`PeyzIoZh6tw` (Amitai Schlair, Asset `#232`)**: `interviews.yml` maps Amitai Schlair at SCNA 2013 to `hIrKB0Imf0I` (already in `PLgmTADxYKzzapHQE_7ll59sXYzFighQCT`). If distinct, add to SCNA 2013.
- **`D8KqeuEBhvc` (Bill Scott, Asset `#228`)**: `interviews.yml` maps Bill Scott at WebVisions 2013 to `jH67SQDdOyQ` (already in `PLgmTADxYKzzbVGRPPXB0z2rePbjLtJ_nM`). If distinct, add to WebVisions 2013.
- **`9_4d6IBt_uI` (*Interview with Adewale Oshineye*, live in SCNA 2012)**: Present on YouTube in `PLgmTADxYKzzZ-omMjhzhTt50eCCuKK51C`, but unlinked in `interviews.yml` and `video_assets.yml`.

## 4. Title & Description Normalization Guardrails (`just3ws.localhost` Audit)

Across `332` matched YouTube videos (`video_assets.yml` vs. live YouTube datalake):

- **Titles (`170` exact / `162` differ)**: `107` are casing-only drift (YouTube has lowercase/title-case bugs like `At Goto Chicago 2014`, `functional programming`, `And`) and `55` are substantive topic differences where several live YouTube titles are more specific than `video_assets.yml` (e.g., `kL3Y48kJCrM`, `GGhUZTBA6L4`, `kQCtwwiHv3M`, `OZKOiXBuAYg`).
- **Conference suffixes (`25` missing)**: `25` interviews mapped to a conference in `interviews.yml` still end with `| UGtastic Archive` instead of their canonical conference suffix (`| SCNA 2011`, `| GOTO 2013`, `| SCNA 2013`, `| WebVisions 2013`, `| WindyCityRails 2012`, `| ChicagoWebConf 2012`).
- **Descriptions (`302` match lead / `30` differ)**: `30` live YouTube descriptions lack or diverge from the canonical `just3ws` description lead.
- **Normalization rule**: Never blindly overwrite the `55` substantive YouTube titles from `video_assets.yml`. Preserve the richer speaker-specific topic, apply `just3ws` Title Case normalization, and enforce the `interviews.yml` conference suffix on the `25` conference-mapped `| UGtastic Archive` videos.

## 5. Playlist Visibility Changes (YouTube Studio, `0` API Units, Complete)

- [x] **`PLgmTADxYKzzalQbL8hPaboeS0scSpcTw-` (*Hardtekk - San*)**: Marked `unlisted` (son's playlist).
- [x] **`PLgmTADxYKzzakdGRdU204LvTZBdFQd8ta` (*Geekfest@OMF - I*)** and **`PLgmTADxYKzzZARLSt26vjr8CiUhKATty_` (*Geekfest@OMF - L*)**: Marked `unlisted` (Geekfest@OMF era study collections).
- [x] **`PLIblaQfg874U` (*Signal & Noise*)**: Marked `unlisted`.
- [x] **`PLFpt9rOHXf-c` (*TEST*)**: Deleted in YouTube Studio.

## 6. Post-Cleanup Verification (`~25u`)

```bash
bin/mp datalake sync
bin/mp datalake taxonomy
bin/mp datalake drift
```
