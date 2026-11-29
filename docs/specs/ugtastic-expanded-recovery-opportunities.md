# UGtastic Expanded Recovery Opportunities

**Discovered:** `2026-11-29` during forensic audit of `matrix.json` (`272` rows),
`vault-media.jsonl` (`1,008` files), `sample-matches.json`, and `deleted-sample-matches.json`.

**Scope:** Recordings **not** in the current `config/ugtastic_recovery_manifest.yml`
(`27` items, Waves 1-3) that have local masters on `/Volumes/Dock_1TB/WITC`,
or are already published but whose masters were never ingested or backed up.

---

## Wave 4: GOTO Chicago 2014 Unmapped Masters (`19` videos)

**All `19` named masters exist in `BUCKET/GOTO Chicago/GOTO Chicago 2014/` on
`WITC` and all are `PUBLISHED_PUBLIC` with confirmed YouTube IDs.** They were
present on the channel before the manifest was written but their local masters
were never staged, ingested, or backed up to Google Drive via `media-pipeline`.
No re-upload is needed. These are preservation-only ingestions.

| Matrix Key | Guest | YouTube ID | Master File (WITC relative) | Duration |
| --- | --- | --- | --- | ---: |
| `adrian-cockcroft-goto-conference-2014` | Adrian Cockcroft | `gdd7Cp_ZANY` | `GOTO Chicago 2014/Interview with Adrian Cockcroft keynote speaker...` | 686s |
| `aino-vonge-corry-goto-conference-2014` | Aino Vonge Corry | `jkg0VMNnEuc` | `GOTO Chicago 2014/Interview with Aino Vonge Corry...` | 554s |
| `alex-rutkowski-and-joel-friedman-goto-conference-2014` | Alex Rutkowski & Joel Friedman | `7C9B9jO2Vrk` | `GOTO Chicago 2014/Interview with Alex Rutkowski & Joel Friedman...` | 481s |
| `camille-fournier-goto-conference-2014` | Camille Fournier | `U3PuqsQ7mUU` | `GOTO Chicago 2014/Interview with Camille Fournier on rewriting software...` | 461s |
| `cindy-sprague-goto-conference-2014` | Cindy Sprague | `eBgjbcsS4TI` | `GOTO Chicago 2014/Interview with Cindy Sprague a lead organizer...` | 689s |
| `courtney-hemphill-goto-conference-2014` | Courtney Hemphill | `soEOxJ3crRk` | `GOTO Chicago 2014/Interview with Courtney Hemphill on Mixing Lean...` | 853s |
| `emily-rosengren-goto-conference-2014` | Emily Rosengren | `aeBNVfEKqLI` | `GOTO Chicago 2014/Interview with Emily Rosengren on User-Groups...` | 402s |
| `fred-george-goto-conference-2014` | Fred George | `iNXlpw_C3Lg` | `GOTO Chicago 2014/Interview with Fred George on Programmer Anarchy...` | 847s |
| `fred-guime-goto-conference-2014` | Fred Guime | `z5TjpgZ9xno` | `GOTO Chicago 2014/Interview with Fred Guime organizer Chicago Java UG...` | 781s |
| `jez-humble-goto-conference-2014` | Jez Humble | `vbZjw_Sw73M` | `GOTO Chicago 2014/Interview with Jez Humble on DevOps culture...` | 857s |
| `john-jarosz-and-coleman-collins-goto-conference-2014` | John Jarosz & Coleman Collins | `KAEUffnMB8o` | `GOTO Chicago 2014/Interview with John Jarosz & Coleman Collins...` | 716s |
| `max-de-marzi-goto-conference-2014` | Max De Marzi | `fW76Pkj5bo0` | `GOTO Chicago 2014/Interview with Max De Marzi organizer Graph DB...` | 464s |
| `michael-t-nygard-goto-conference-2014` | Michael T. Nygard | `FwqdaF4lmzk` | `GOTO Chicago 2014/Interview with Michael T. Nygard looking back...` | 859s |
| `richard-lee-goto-conference-2014` | Richard Lee | `7EpWuB60zrg` | `GOTO Chicago 2014/Interview with Richard Lee a contributor to OpenStack...` | 363s |
| `russ-olsen-goto-conference-2014` | Russ Olsen | `wjB2Q7zn74I` | `GOTO Chicago 2014/Interview with Russ Olsen author Eloquent Ruby...` | 1208s |
| `ryan-gerry-goto-conference-2014` | Ryan Gerry | `gBQfB84aqW4` | `GOTO Chicago 2014/Interview with Ryan Gerry organizer with SCMC...` | 539s |
| `tim-bray-goto-conference-2014` | Tim Bray | `tAHBuD_tntI` | `GOTO Chicago 2014/Interview with Tim Bray co-inventor XML...` | 519s |
| `niley-barros-goto-2014` | Niley Barros | `PNpHEA9RnUo` | `GOTO Chicago 2014/Interview with Niley Barros an organizer...` | 646s |
| `trisha-gee-goto-2014` | Trisha Gee | `4j_H355P4fk` | `GOTO Chicago 2014/Interview with Trisha Gee on building a buzzword...` | 726s |

> [!NOTE] Niley Barros and Trisha Gee are already in the manifest (Wave 1,
> `#556`-`#557`) and processed. The remaining `17` are unmapped preservation targets.
> No re-upload required. These are master-backup ingestions only.
> The YouTube IDs are already in `video_assets.yml`. Ingest via
> `media-pipeline` using the existing video ID in the sidecar to skip upload.

---

## Wave 5: GOTO Chicago 2015 (`~14` videos, all `PUBLISHED_PUBLIC`)

**An entire conference year with named masters on `WITC` and all already
published.** Zero entries existed in the recovery manifest. Transcripts and
`video_assets.yml` entries are already on `just3ws.github.io`. Like Wave 4,
these are preservation-only ingestions.

| Matrix Key | Guest | YouTube ID | Master / Source | Duration |
| --- | --- | --- | --- | ---: |
| `anita-sengupta-goto-conference-2015` | Anita Sengupta | `78odA3bngec` | `BUCKET/SCNA/Interview with Anita Sengupta @ GOTO Chicago 2015.mp4` | 635s |
| `dean-wampler-goto-conference-2015` | Dean Wampler | `1N7OFTtVtWY` | `BUCKET/SCNA/Interview with Dean Wampler @ GOTO Chicago 2015.mp4` | 244s |
| `gil-tene-goto-conference-2015` | Gil Tene | `Y8VYOpJ5LMo` | `BUCKET/GOTO Chicago/WHOIS Tech Community - 001 - Gil Tene.mp4` | 675s |
| `interview-with-charles-nutter-goto-chicago-2015-general` | Charles Nutter | `adNTzHLG108` | `BUCKET/SCNA/Interview with Charles Nutter @ GOTO Chicago 2015.mp4` | 337s |
| `rebecca-parsons-goto-conference-2015` | Rebecca Parsons | `DVmgMtW33xo` | `BUCKET/SCNA/Interview with Rebecca Parsons @ GOTO Chicago 2015.mp4` | 370s |
| `dave-duggal-goto-conference-2015` | Dave Duggal | `IA2_0iLZoKo` | `BUCKET/SCNA/Interview with Dave Duggal @ GOTO Chicago 2015.mp4` | 455s |
| `dave-thomas-goto-conference-2015` | Dave Thomas | `PENvwc0402I` | `Downie/GOTO Conference 2015 Interviews - 039 - Dave Thomas.mp4` | 301s |
| `trisha-gee-goto-conference-2015` | Trisha Gee | `N9e36bDgi8k` | `Downie/GOTO Conference 2015 Interviews - 032 - Trisha Gee.mp4` | 627s |
| `chad-fowler-goto-conference-2015` | Chad Fowler | `2Xyy_PwzPws` | `Downie/GOTO Conference 2015 Interviews - 041 - Chad Fowler.mp4` | 432s |
| `max-de-marzi-goto-conference-2015` | Max De Marzi | `qsbQqFumT8Q` | `Downie/GOTO Conference 2015 Interviews - 035 - Max De Marzi.mp4` | 469s |
| `alexandra-masterson-goto-conference-2015` | Alexandra Masterson | `c2_IkK46eyk` | `GOTO Chicago 2015/Alexandra Masterson 000/Interview...` | 361s |

> [!NOTE] The raw `GOPR*.mov` footage in `BUCKET/GOTO Unpublished/` (New Folder
> With Items 2-5) are likely the GoPro source footage for many of these.
> `GOPR0273` matches `anita-sengupta` at `100 hits`, `GOPR0275` matches
> `dean-wampler` at `84 hits`, `GOPR0279` matches `dave-duggal` at `61 hits`,
> `GOPR0280` matches `charles-nutter-goto-2015` at `113 hits`. The named
> edited masters (not the raw `GOPR*.mov` files) are the correct ingest targets.

---

## Groupon Venue Community Interviews (`~13` videos, all `PUBLISHED_PUBLIC`)

Interviews recorded at Groupon offices (a recurring SCMC/UGtastic venue).
All `PUBLISHED_PUBLIC` with named masters in `BUCKET/Groupon/`. Never ingested
into `media-pipeline`.

| Matrix Key | Guest | YouTube ID | Duration |
| --- | --- | --- | ---: |
| `aaron-bedra-general` | Aaron Bedra | `nZSaZ2kETT8` | 541s |
| `ashe-dryden-general` | Ashe Dryden | `Ef2CKqC6l2I` | 1146s |
| `brian-ray-chipy-chipy` | Brian Ray (ChiPy) | `jPLEVAtM7HI` | 512s |
| `charles-oliver-nutter-general` | Charles Oliver Nutter | `Xxb2mEaRSdc` | 1325s |
| `dave-hoover-geekfest-geekfest` | Dave Hoover (Geekfest) | `MytNNjBsBBk` | 580s |
| `igor-polevoy-general` | Igor Polevoy | `0YwYKHnEWJk` | 678s |
| `interview-with-charles-nutter-goto-chicago-2015-general` | Charles Nutter (long) | `adNTzHLG108` | 1043s |
| `interview-with-michael-ficarra-general` | Michael Ficarra | `Po-tdmsc3IE` | 865s |
| `interview-with-randy-ellis-general` | Randy Ellis | `81uRpw_p0m4` | 1125s |
| `mike-busch-general` | Mike Busch | `a2V3Bc0xmrU` | 307s |
| `sam-serpoosh-general` | Sam Serpoosh | `5S5innyx13c` | 695s |
| `sean-massa-todd-larsen-general` | Sean Massa & Todd Larsen | `O3SEo9hjXwM` | 334s |
| `trek-glowacki` (WHOIS-036) | Trek Glowacki | Needs lookup | 532s |

> [!NOTE] Also in `BUCKET/Groupon/`: `WHOIS Tech Community - 035` (Sean Massa
> extended, `914s`), `WHOIS Tech Community - 036` (Trek Glowacki), `WHOIS Tech
> Community - 037` (Brian Ray full), `WHOIS Tech Community - 096` (Randy Ellis),
> `WHOIS Tech Community - 103` (Michael Ficarra), `WHOIS Tech Community - 117`
> (Charles Oliver Nutter numbered copy). Some are alternate edits of the same interview.

---

## SCNA Identity Confirmations (Local Master Exists, Publication Unverified)

These `UNRESOLVED` matrix rows have named masters on `WITC` with WHOIS serial
numbers but were not included in the manifest because cross-source transcript
identity was not formally confirmed. All have `vid: None` in the matrix (meaning
the channel lookup did not return a confirmed current upload).

| Key | Guest | WITC Master | Duration | Evidence |
| --- | --- | --- | ---: | --- |
| `sandro-mancuso` | Sandro Mancuso | `BUCKET/SCNA/WHOIS Tech Community - 182 - Sandro Mancuso.mp4` | 1046s | `1` transcript, `13` candidates. Also: `Sandro Mancuso.mp4` (1052s) and `sandro_mancuso.mp4` (573s, likely excerpt). |
| `chet-hendrickson-ron-jeffries-interview` | Chet Hendrickson & Ron Jeffries | `BUCKET/SCNA/WHOIS Tech Community - 179 - Chet Hendrickson & Ron Jeffries.mp4` | 1642s | Named master. YouTube `J8iOl7g8az8` is `TRANSCRIPT_OR_AUDIO_ONLY`; this `WHOIS - 179` file is the most likely lost video master. Compare to live SCNA 2013 upload. |
| `stephen-anderson` | Stephen Anderson | `BUCKET/SCNA/WHOIS Tech Community - 191 - Stephen Anderson.mp4` | 594s | `1` transcript, `8` candidates. Also `WindyCityRails/Stephen Anderson.mp4` (`504s`) -- different event. |
| `dave-thomas` | Dave Thomas | `BUCKET/SCNA/Dave Thomas.mp4` | 1608s | `1` transcript, `11` candidates. Also `BUCKET/GOTO Chicago/GOTO Conference and Community w-Dave Thomas.mp4` (`467s`) -- two distinct recordings. |
| `evan-light` | Evan Light | `BUCKET/RailsConf 2014/Interview with Evan Light founder DCamp at RailsConf 2014.mp4` | 605s | `1` transcript, `9` candidates. Also `WindyCityRails/Evan Light.mp4` (`779s`) -- two events. |
| `james-edward-gray` | James Edward Gray | `BUCKET/jeg3/WHOIS Tech Community - 105 - James Edward Gray.mp4` | 1306s | `1` transcript, `4` candidates including Downie YouTube download at same duration (`gyL-GTJgiu4`). Already uploaded; master preservation only. |

---

## Deleted WebM Archive (Preservation Backlog, Low Priority)

`69` deleted-name WebM files in `consolidated/whoistechcmty/_unsorted/UGtastic/2018-07-30T1245/`
matched existing transcripts by audio fingerprint with high confidence (top `25` by hit count):

| Transcript Match | Hits | Duration |
| --- | ---: | ---: |
| Amy Kinney | 135 | 331s |
| Benjamin Oakes | 132 | 388s |
| Leon Gersing | 110 | 610s |
| Charley Baker | 103 | 521s |
| Aaron Kalin | 101 | 403s |
| Joel Clermont | 99 | 554s |
| Noel Rappin | 96 | 480s |
| Sean Massa & Todd Larsen | 95 | 335s |
| Bryan Liles | 94 | 356s |
| Jim Remsik | 94 | 495s |
| Sandro Mancuso & Tom Brand | 92 | 796s |
| Eric Macadie | 92 | 676s |
| Mike Busch | 91 | 308s |
| Melissa Castello | 91 | 372s |
| Culley Smith | 90 | 357s |
| Jen Lindner & Milan Dobrota | 90 | 227s |
| Kumar McMillan | 90 | 504s |
| Mike Jansen | 88 | 264s |
| Carl Erickson | 87 | 386s |
| Mike Clement | 85 | 509s |
| Adam Grandy | 84 | 477s |
| Michael Norton | 83 | 674s |
| Mark Simpson | 82 | 265s |
| David Dickinson & Ross Beehler | 80 | 327s |
| Robert Martin | 53 | 530s |

> [!NOTE] These were the WebM source files for already-published interviews.
> The videos are almost certainly already live. Priority is preservation of the
> original WebM source files, not re-upload. Full paths are in
> `~/.local/share/just3ws/ugtastic-audit/2026-11-29/deleted-sample-matches.json`.

---

## Summary

| Priority | Wave | Action | Count | Quota Cost |
| --- | --- | --- | ---: | --- |
| High | Wave 4 (GOTO 2014 unmapped) | Preservation ingest, no re-upload | `17` | `0u` per video |
| High | Wave 5 (GOTO 2015 entirely missed) | Preservation ingest, no re-upload | `~11` | `0u` per video |
| Medium | Groupon venue interviews | Preservation ingest, no re-upload | `~13` | `0u` per video |
| Medium | SCNA identity confirmations | Confirm identity + new upload | `~6` | `552u` each |
| Low | Deleted WebM archive | Source file preservation only | `69` | `0u` |

> [!IMPORTANT] Waves 4 and 5 and the Groupon set are **zero-quota** operations.
> The YouTube IDs are already in the channel and `video_assets.yml`. Ingesting
> them via `media-pipeline` only requires a sidecar with the existing `video_id`
> set so `PublishMediaAssetJob` skips the upload and only handles playlist
> membership and caption verification.
