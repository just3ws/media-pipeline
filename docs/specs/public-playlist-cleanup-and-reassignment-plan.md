# Public Playlist Cleanup and Conference Reassignment Plan

Generated from the `2026-11-27` sovereign YouTube datalake snapshot (`0` API units) across all 34 public playlists on `@just3ws-mike` (`channel_id: UCAyLLkogK2UnjpGmyCTwjiw`).

## 1. Execution Window and Quota Budget

- **Priority 1 (Night 2, `2026-11-28` after `02:00 CT`)**: Publish remaining `19` enriched videos (`9,519u`) + `02:15 CT` datalake sync (`~25u`).
- **Priority 2 (Night 3, `2026-11-29` after `02:00 CT`)**: Publish final `1–3` enriched videos (`~501–1,503u`) + `02:15 CT` datalake sync (`~25u`), leaving **`~8,400u` spare** to run **every** removal and conference reassignment below in one clean pass (`2,377u` total).
- **Zero-Quota Option**: Any removal or playlist privacy change can also be done manually in YouTube Studio at `0` API units; `YoutubeDatalakeSyncJob` reconciles automatically at `02:15 CT`.

## 2. Remove Inappropriate and Stray Videos (Manual Studio Cleanup Complete)

- [x] **2a. Stray Third-Party Shorts (`16` removals across 6 playlists)**: Removed manually in YouTube Studio (`0` API units).
- [x] **2b. Smoke Test & Private Phalanx Ghosts (`10` removals)**: Removed manually in YouTube Studio (`0` API units).
- [x] **GOTO 2014 Keynote (`PhYUvtifJXk`, Camille Fournier)**: Intentionally retained as the seed example for `The Sound Above` Interview-to-Presentation mapping matrix (see `docs/specs/sound-above-interview-presentation-mapping-plan.md`); move to `The Sound Above: Companion Conference Talks & Keynotes` once created (`102u`).

## 3. Add Verified Missing Conference Interviews (`20` additions, `1,000u`)

Every placement below is verified by canonical title or opening spoken transcript (`0` guesses):

```bash
# SCNA 2011 Interviews (+3: Charlie Baker #39, Ross #85, London SC #132)
bin/mp playlists add --to PLgmTADxYKzzYx1PZlBevlg7jKyUeFpQ8W OZKOiXBuAYg K3dYOLLEXoc EM7NnAM7GDg --apply

# SCNA 2012 Interviews (+1: Jen Myers #92)
bin/mp playlists add --to PLgmTADxYKzzZ-omMjhzhTt50eCCuKK51C en6xSNFYNLE --apply

# SCNA 2013 Interviews (+7: Carina C Zona #80, Katrina Owen #95, Eric Kingery #86, Zachary Shaw #109, Stephen Anderson #108, Sandro Mancuso #195, Amitai Schlair #232)
bin/mp playlists add --to PLgmTADxYKzzapHQE_7ll59sXYzFighQCT Hn0FNJfiWBs qXfDi_BjtMk mO09DY77mds LBq6ap9um4o N9XF3M7-lus -rmaKfxwgnk PeyzIoZh6tw --apply

# GOTO 2013 Interviews (+4: Kresten Thorup #97, Mike Lee #102, Mike Miller #103, Ryan Slobojan #106)
bin/mp playlists add --to PLgmTADxYKzzYKdyO4oJ04tY28LITr9MLm eKMO0rwGC9Q 7IQilJtLtx0 Ew0Ar0ILNRE 4MR-416W_XE --apply

# GOTO 2015 Interviews (+1: Charles Nutter #82)
bin/mp playlists add --to PLgmTADxYKzzY6zF2GFV8IREdI7CXE2zEZ adNTzHLG108 --apply

# WebVisions 2013 Interviews (+3: Bill Scott #228, Carolyn Chandler #81, John Servin #94)
bin/mp playlists add --to PLgmTADxYKzzbVGRPPXB0z2rePbjLtJ_nM D8KqeuEBhvc tByBBWHPpFU ceIyRCyiAlE --apply

# SCMC Archive (+1: Andy Lester Part 2 #213)
bin/mp playlists add --to PLC2qBbsulKdk SFSAqqmPNFI --apply
```

## 4. Playlist Visibility Changes (YouTube Studio, `0` API Units, Complete)

- [x] **`PLgmTADxYKzzalQbL8hPaboeS0scSpcTw-` (*Hardtekk - San*)**: Marked `unlisted` (son's playlist).
- [x] **`PLgmTADxYKzzakdGRdU204LvTZBdFQd8ta` (*Geekfest@OMF - I*)** and **`PLgmTADxYKzzZARLSt26vjr8CiUhKATty_` (*Geekfest@OMF - L*)**: Marked `unlisted` (Geekfest@OMF era study collections; 4 stray Shorts each still queued for removal in Section 2a).
- [x] **`PLIblaQfg874U` (*Signal & Noise*)**: Marked `unlisted`.
- [x] **`PLFpt9rOHXf-c` (*TEST*)**: Deleted in YouTube Studio.

## 5. Post-Cleanup Verification (`~25u`)

```bash
bin/mp datalake sync
bin/mp datalake taxonomy
bin/mp datalake drift
```
