# Angine de Poitrine (2026-11-30) Playlist and Multi-Camera V3 Plan

**Status:** V3 source and alignment review required before any new concert edit
**Playlist:** [Angine de Poitrine with zouz - 2026-11-30](https://www.youtube.com/playlist?list=PLaoHNywA8owE)
**Playlist checked:** 2026-12-17; 32 items after publishing and reconciling three Shorts

**Name check:** Angine de Poitrine's [official English band page](https://anginedepoitrine.com/en/pages/a-propos) spells the stage names **Khn** and **Klek**. Khn plays guitar and Klek percussion, as also credited on the band's official releases. The original reflection transcript and first Short had ASR/editorial caption errors (“Kinn” / “Klik”). The source transcript and caption tracks are corrected; corrected Short #650 (`6_FTopu8l1E`) is public, and the typo-bearing first render #647 (`s-0XkTCeC00`) is unlisted and removed from both playlists.
**Existing companion:** #594 (`C33erPK8u-c`)

## What changed

The playlist previously held 28 recordings. The owner-uploaded pre-show bridge walk #597 (`Ko_c-cmUf_Y`) was added and verified against YouTube. The companion #594 (`C33erPK8u-c`) and short #595 (`QmGZ_1XvNlk`) remain in the playlist. On December 17, three owner-recorded Shorts were added: corrected *The Show Inside the Show* #650 (`6_FTopu8l1E`), *When Cameras Joined the Light Show* #648 (`R3AO0YVA5_c`), and *The Room Was the Show* #649 (`acoLwNXz4tU`). The erroneous first render #647 was unlisted and removed from both playlists. The bridge walk belongs because it is the creator's own recording immediately before the show and is explicitly about the November 30 outing.

The V1 alignment manifest contains invalid-looking discontinuities: several 45-second chunks from one source jump to unrelated master offsets, even where the aggregate source was marked matched. V2 drift data has empty windows and reports `0.0 ms` drift for several sources, which is not evidence of a successful review. Treat those values as unknown, not as clean alignment. The old V2 render is a reference artifact, not a release candidate.

The local archive inventory on December 17 found 27 source IDs in the prior sync manifest. Ten have archived MP4 bytes; three are marked missing from YouTube and have no local MP4 (`PKqCLkxA0XU`, `aZxorsRujJg`, and `xFf58_Ac7TQ`). Fourteen more have no local MP4 but were present in the last datalake snapshot. Recheck those 14 live before any alignment work. The exact per-source working fields are in [the V3 alignment template](angine-supercut-alignment-v3.template.yml).

## V3 source rules

1. Inventory the original recording, local archive copies, current YouTube items, owner-uploaded recordings, and newly available sources by stable video ID and SHA-256 where bytes are available.
2. Mark each source `available`, `unavailable`, `owner_recorded`, `third_party`, or `permission_confirmed`. A public YouTube URL alone does not grant reuse rights.
3. Use only owner-recorded sources or sources with explicit reuse permission in any public V3 edit. Third-party footage may be used for private alignment research only where platform terms permit; never publish it as an edit without permission.
4. Do not treat a playlist membership as permission or as proof that the source remains playable.
5. Keep the existing playlist's audience recordings as links to their original uploaders. Do not download, mirror, or re-upload them as part of a new public cut.

## V3 alignment workflow

For each currently playable candidate with authorized source use:

1. Probe video duration, frame rate, audio stream, sample rate, and A/V start offset. Record source ID, byte hash, probe timestamp, and tool versions.
2. Extract normalized 16 kHz mono audio for the candidate and the reference master. Pick at least three windows distributed across the clip, avoiding applause-only or silence-only passages.
3. Compute a best offset and normalized correlation score for each window. Record the runner-up peak and peak separation so repeated musical passages cannot masquerade as a unique match.
4. Fit offset versus clip time. Record drift in ms/min, residual error, matched-window count, and confidence. A single strong correlation is insufficient.
5. Manually review beginning, middle, and end at normal speed with audio. Reject or re-segment any source with discontinuous offsets, weak or ambiguous peaks, material drift, or an unexplained A/V offset.
6. Write `supercut_alignment_v3.yml` with one row per source and per-window evidence. Unavailable or unpermitted sources remain listed with explicit exclusion reasons.
7. Render a low-resolution private preview only after the source manifest and alignment review pass. Recheck audio continuity, frame cuts, sync at every segment boundary, credits, and black/silent frames before deciding whether a full render is worthwhile.
8. For each included recording, render a distinct waveform lane on one shared time axis. Keep identical pixels-per-second and display source labels, measured offset, and window boundaries so entrances, gaps, overlap, contrast, and alignment can be read at a glance. Do not normalize each lane independently. Let source lanes enter and leave at their actual coverage; use a restrained shared beat grid only after the tempo is measured or manually verified.
9. Keep the aligned multitrack review audio separated by source. Build the audible mix from measured offsets, then listen across every handoff and overlap for phase cancellation, crowd/PA dominance, abrupt room-tone changes, clipping, and loudness jumps. The waveform display documents evidence; it does not replace listening or alignment checks.

## Release gates

- Every included source has confirmed reuse permission or is owner-recorded.
- Every included source has at least three accepted alignment windows, stable offset, documented drift, and manual boundary review.
- No unexplained audio/video start offset or discontinuity remains.
- The visual edit does not imply a camera angle belongs to the creator when it belongs to another uploader.
- Music use, Content ID status, and platform visibility are checked before public release.
- If the evidence or rights are incomplete, keep the render private and publish the separate owner-recorded field-note episodes instead.

## Current candidate inventory

| Item | Relationship | Current state | V3 treatment |
| --- | --- | --- | --- |
| #594 `C33erPK8u-c` | Owner's field-note episode about the show | Public and already in playlist | Retain; use as factual reference, not as concert footage |
| #595 `QmGZ_1XvNlk` | Owner's short from the Salt Shed | Public and already in playlist | Retain; verify availability before any remaster |
| #597 `Ko_c-cmUf_Y` | Owner's pre-show bridge walk | Public; added to playlist on 2026-12-17 | Retain; available as a possible visual for a new field note |
| `9z3roD9s6rc` | Choose Joy with CJ full-set reference | Previously archived; current playback/rights not revalidated | Re-probe and confirm reuse permission before V3 alignment or inclusion |
| Other audience angles in `supercut_sync.yml` | Third-party recordings | Several old manifests; availability and permission unverified | Re-probe individually; exclude from public V3 without explicit permission |

## V3 completion record

Before rendering, update this file and `supercut_alignment_v3.yml` with the actual source availability, ownership/permission status, offsets, window scores, drift, and manual review results. Do not fill missing measurements with zero. A missing value means `unknown` and blocks that source from the public cut.

## Owner-recorded field-note Shorts

The published, corrected Short uses `storage/clip_montages/proposals/20261217-01-one-view-many-cameras-v2.yml` and renders to `storage/clip_montages/the-show-inside-the-show-v2/the-show-inside-the-show-v2.mp4`. It opens with a brief musical moment, then uses Mike's narration from #594 and owner-recorded stills. The visual idea follows the spoken observation: a camera embedded in another camera's recording of the show, becoming a show within the show. A mirrored stage photo nests into two smaller versions of itself; a cropped selfie repeats as phase-shifted, jittering paper-cutout heads that bounce in and out before the plain image returns. Mistakes, edge hits, and odd timing are treated as texture and kept only when they read as playful rather than broken.

The sound leads the visual cut. The current owner-recorded preview has one live waveform lane per source clip, colored side by side, with left and right channels stacked inside each lane. For V3, every verified camera gets a lane on the same clock. Let tracks appear, withdraw, overlap, and answer one another; align their peaks and mark where they do not. The audio then follows those measured entrances, with a camera's room perspective allowed to come forward and recede against the others. A rhythmic pulse in the light background is only a working animation tempo until its beat is checked against the source recording.

The artistic premise is that technique makes the experience and models the world the viewer can enter. Sound has invisible shapes; the source waveforms make those shapes visible. Let the sound govern the cuts and the music's expansion and contraction govern the light's breathing, smear, and return. Waveform lanes, frame-within-frame, pulse, cutout faces, breaths of silence, and return to an ordinary image should each do narrative work. Keep the visual invention legible as a way of seeing the room; let an oddity become a felt mistake and then return to the familiar. The deepest beat of the piece is the body moving through fear: breath in, breath out, and singing as a way to let the wind pass through. Repetition can carry the breath: let an uncertain "or, or, or" become a pulse, a held inhale, and then a sung release. Authenticity is a perspective and a fleeting alignment of body, crowd, lights, and cameras; let it appear, change, and disappear without polishing away the evidence that the moment was seen from somewhere. The Short's intertitle sequence carries Mike's phrases: reality is a preference, absurdity is a choice, weird is an idea, surreal is real.

## Next episode seed: Private Idaho and elder reality

Working idea from Mike's live notes while listening to Terence McKenna: a "private Idaho" is a personal, dreamlike place; entering someone else's can feel familiar and alien at once, while making clear that it is not yours to occupy. The next reflection can move from that threshold into a conversation with an elder reality. Treat this as Mike's metaphor, not a literal allegation or a borrowed McKenna quotation. The sound-led visual language can let one waveform approach, another answer, then both recede to silence.

The external photo clearance search found no verifiable Night 2 photographer/gallery pair; see [clearance_report.md](../../clearance_report.md) and `salt_shed_2026_11_30_sources.json`. The corrected Short, *The Show Inside the Show* (#650, `6_FTopu8l1E`), uses Mike's own show footage, lights photo, and selfie. It was published public through the authorized `Mike said so` lane. The earlier #647 render had an incorrect burned caption; it is unlisted, removed from both playlists, and its human caption track was corrected. The replacement has corrected burned captions and an updated caption track. No outside photos were used.

A second companion, *When Cameras Joined the Light Show* (#648, `R3AO0YVA5_c`), is a 45.9-second public Short built from the public owner-created #594 reflection, a five-second music-first show clip, and two of Mike's own photographs. It visualizes the spoken observation that nearby cameras joined the light show's symmetry, then returns to the plain wide photograph. A third Short, *The Room Was the Show* (#649, `acoLwNXz4tU`), layers multiplied cutouts over the lights before returning to the wide frame. Both are public in the Ramblin' and Angine playlists; official member spellings in captions are confirmed. The V3 multi-camera reconstruction remains a separate rights and alignment project; the new Shorts do not reuse third-party audience footage.

## December 17 creative iterations

Four additional owner-photo/music Shorts were produced from Mike's #594 field note and personal Salt Shed recordings. No third-party event photography or audience video was included. All four are public and in the Angine playlist:

| Asset | Title | YouTube | Treatment |
|---|---|---|---|
| #651 | The Camera I Kept Down | https://youtu.be/bomNtLa5qhg | Music-first opening, narrated presence, camera perspective, repeating selfie cutouts, ordinary wide photo return. |
| #652 | The Wind Has a Rhythm | https://youtu.be/ATEylXEyGwQ | Instrumental passage with Mike's on-screen breath/singing mantra cards. No spoken narration is intentional. |
| #653 | The Light Was Landing | https://youtu.be/cm6AmIVWGvg | UFO-like pulse, nested crowd/stage photos, live stereo waveform and ordinary light-photo ending. |
| #654 | Phase of the Light | https://youtu.be/VCc9v1LfHPU | Brightened lights image with 72-degree hue phase and 40 BPM color/exposure modulation, followed by the unaltered stage photograph. |

Render checks for #651–654 reported 1080x1920, 18.2–65.67 seconds, approximately -13.2 to -14.2 LUFS, and -1.4 dBTP or better. `ClipMontageBuilderService` now accepts per-photo kaleidoscope `brightness`, `contrast`, `saturation`, and `phase_degrees`, with bounded values and phase/exposure modulation at `pulse_bpm`; `waveform_y` controls waveform clearance from captions. Visual review caught and corrected the #653 ending to return from the selfie image to the ordinary lights photograph; #654's phase-shifted colors were reviewed across opening, middle, and close. Live performance audio is disclosed as an excerpt that may trigger Content ID or rights-holder restrictions; channel monetization is off, and no separate music license is claimed.

The two spoken-photo pieces (#651, #653) and two intentionally music/text-card pieces (#652, #654) were released through timestamped Mike-said-so reviews. For music/text-card edits, the override rationale records that low ASR transcript word count is expected and not missing audio. This playlist work does not satisfy the planned 2–3 minute landscape episode or V3 source-alignment requirements; those remain open.

## Landscape field note, December 17

Rendered `storage/episodes/angine-field-note/being-there-at-the-show-inside-the-show.mp4` (1920x1080, 144.12s) from owner-created asset #594. The cut starts with six seconds of concert sound, selects Mike's ticket/support reflection, his statement about being present without filming the set, his account of cameras joining the light-show symmetry, and the “Where's Waldo with great music” close. Three of Mike's own Salt Shed photographs appear in a right-side panel. The lights photo gets a pulse-linked pink phase, the underexposed selfie is lifted, and the show image returns to its ordinary color. Left/right audio waveforms appear together below the image area. The revised frame review confirmed the photo panel no longer covers Mike's face.

The matching corrected captions are at `storage/episodes/angine-field-note/angine-field-note.vtt`; the source was the catalog transcript rather than the sparse local VTT sidecar. The file's QC is 144.12s, stereo AAC/H.264, -14.11 LUFS, -1.36 dBTP. It was staged as asset #655 and uploaded as YouTube ID `Gn9QpvQPEWA`. The caption endpoint returned 403 `quotaExceeded` after upload; local quota guard also prevented the extra 51-unit playlist insert while preserving the 501-unit reserve. A quota-free public-page check verified YouTube ID `Gn9QpvQPEWA`, title, public availability, and 144-second duration. No manual subtitle track is currently present. Caption retry and Angine playlist membership remain pending until quota recovery. The video description states that the short live-performance excerpt may trigger Content ID or rightsholder restrictions; no separate music license is claimed.
