# Public Playlist Cleanup and Conference Reassignment Plan

Generated from the `2026-11-27` sovereign YouTube datalake snapshot (`0` API units) across all 34 public playlists on `@just3ws-mike` (`channel_id: UCAyLLkogK2UnjpGmyCTwjiw`).

## 1. Execution Window and Quota Budget

- **Priority 1 (Night 2, `2026-11-28` after `02:00 CT`)**: Publish remaining `19` enriched videos (`9,519u`) + `02:15 CT` datalake sync (`~25u`).
- **Priority 2 (Night 3, `2026-11-29` after `02:00 CT`)**: Publish final `1–3` enriched videos (`~501–1,503u`) + `02:15 CT` datalake sync (`~25u`), leaving **`~8,400u` spare** to run **every** removal and conference reassignment below in one clean pass (`2,377u` total).
- **Zero-Quota Option**: Any removal or playlist privacy change can also be done manually in YouTube Studio at `0` API units; `YoutubeDatalakeSyncJob` reconciles automatically at `02:15 CT`.

## 2. Remove Inappropriate and Stray Videos (`27` removals, `1,377u`)

### 2a. Stray Third-Party Shorts Across 6 Playlists (`16` removals, `816u`)

```bash
# SCNA 2011 Interviews (remove 2 Poland Shorts)
bin/mp playlists remove --from PLgmTADxYKzzYx1PZlBevlg7jKyUeFpQ8W FePYFuLd5ME s4AAg-3vEFE --apply

# SCNA 2012 Interviews (remove 2 Poland Shorts)
bin/mp playlists remove --from PLgmTADxYKzzZ-omMjhzhTt50eCCuKK51C FePYFuLd5ME s4AAg-3vEFE --apply

# WindyCityRails 2011-2012 Interviews (remove 2 Poland Shorts)
bin/mp playlists remove --from PLgmTADxYKzzbtHZ0VEw7vJ7Fc_RAB4oTW FePYFuLd5ME s4AAg-3vEFE --apply

# ChicagoWebConf 2012 Interviews (remove 2 Poland Shorts)
bin/mp playlists remove --from PLgmTADxYKzzYXKUW9T5PEM-wRwRNiLa1M FePYFuLd5ME s4AAg-3vEFE --apply

# Geekfest@OMF - I as in SOLID (remove 2 Poland + 2 Hello Kitty Shorts)
bin/mp playlists remove --from PLgmTADxYKzzakdGRdU204LvTZBdFQd8ta FePYFuLd5ME s4AAg-3vEFE HJ0WjSRZV2A iZTRnjnHjHE --apply

# Geekfest@OMF - L as in SOLID (remove 2 Poland + 2 Hello Kitty Shorts)
bin/mp playlists remove --from PLgmTADxYKzzZARLSt26vjr8CiUhKATty_ FePYFuLd5ME s4AAg-3vEFE HJ0WjSRZV2A iZTRnjnHjHE --apply
```

### 2b. Non-Interview, Smoke Test, and Private Superseded Ghosts (`11` removals, `561u`)

```bash
# GOTO 2014 Interviews: remove third-party GOTO keynote (not Mike's interview)
bin/mp playlists remove --from PLgmTADxYKzzZZD8PHLGQpmk6tEdHwoUKp PhYUvtifJXk --apply

# Errata: remove private pipeline smoke-test video
bin/mp playlists remove --from PLKPAHha6I990 xY_ujGkr8tc --apply

# Phalanx Duel: remove 9 private superseded videos from public playlist
bin/mp playlists remove --from PLHenvAZhJjHo KS5A69rM3Tk YAnBdzdvQxQ aS5Q8geLxgo em4h4DQrDUw MucIU1Hq2G8 yOdep3IZDKE yg8-nTqxdd8 1-eyVc2Edwc RCFCAqMH9Sk --apply
```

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

## 4. Playlist Visibility Changes (YouTube Studio, `0` API Units)

- **`PLgmTADxYKzzalQbL8hPaboeS0scSpcTw-` (*Hardtekk - San*)**: Change from `public` to `private` (8 third-party music remix videos).
- **`PLgmTADxYKzzakdGRdU204LvTZBdFQd8ta` (*Geekfest@OMF - I*)** and **`PLgmTADxYKzzZARLSt26vjr8CiUhKATty_` (*Geekfest@OMF - L*)**: Contains only third-party SOLID study talks (`0` owned videos); change to `unlisted` or `private` after removing the 4 stray Shorts in each.
- **`PLIblaQfg874U` (*Signal & Noise*)**: Confirm `unlisted`/`private` reference watchlist status.

## 5. Post-Cleanup Verification (`~25u`)

```bash
bin/mp datalake sync
bin/mp datalake taxonomy
bin/mp datalake drift
```
