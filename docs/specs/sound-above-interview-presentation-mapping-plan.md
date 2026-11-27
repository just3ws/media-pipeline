# The Sound Above: Interview-to-Presentation Discovery and Mapping Plan

## 1. Objective

Build a canonical mapping matrix linking Mike Hall's historical UGtastic conference interviews (`media_assets`) to the actual conference presentations and keynotes given by those speakers at the same event (for example, Interview `#34` `U3PuqsQ7mUU` with Camille Fournier at GOTO 2014 mapped to her GOTO 2014 talk `PhYUvtifJXk` *"So You Want To Rewrite That..."*).

This matrix serves **The Sound Above** oral-history rewatch series by pairing what a speaker said in conversation with what they actually presented on stage, while preserving clean ownership boundaries on `@just3ws-mike`.

## 2. Playlist and Ownership Architecture

- **Keep Interview Playlists 100% Owned**: Conference interview playlists (`GOTO 2014 Interviews`, `RailsConf 2014 Interviews`, `SCNA 2011–2013 Interviews`, etc.) contain only Mike Hall's UGtastic interviews.
- **Keep Errata (`PLKPAHha6I990`) 100% Owned**: Reserve Errata for Mike's own unscripted deep dives, corrections, and technical demos.
- **Create One Dedicated Companion Playlist (`50u` once)**: Add `The Sound Above: Companion Conference Talks & Keynotes` (`public`) via `config/youtube_planned_playlists.yml` to hold verified third-party conference presentations given by interviewees (starting with `PhYUvtifJXk`, moved out of `GOTO 2014 Interviews` into this companion playlist).
- **Split Only When Warranted (Ponytail Principle)**: Keep one unified companion playlist until a single conference accumulates enough verified talks (for example, 15+ GOTO or RailsConf talks) to justify conference-specific companion playlists.

## 3. Canonical Mapping Matrix Schema

Store verified mappings in a version-controlled YAML matrix (`config/sound_above_companion_talks.yml` in `media-pipeline` and synced to `just3ws.github.io`), keyed by `interview_asset_id`:

```yaml
mappings:
  - interview_asset_id: 34
    interview_video_id: U3PuqsQ7mUU
    speaker: Camille Fournier
    conference: GOTO Chicago
    year: 2014
    talk_title: "So You Want To Rewrite That..."
    presentation_url: https://www.youtube.com/watch?v=PhYUvtifJXk
    presentation_video_id: PhYUvtifJXk
    host_channel: GOTO Conferences
    confidence: verified
    status: in_companion_playlist
    evidence: "Directly referenced in interview and hosted on official GOTO Conferences channel."
```

Confidence values:

- `verified`: Exact speaker + conference + year confirmed on official conference channel or schedule.
- `probable`: Same speaker and topic within 1 year; needs quick human confirmation.
- `unrecorded`: Interviewee was a community organizer, attendee, or gave an unrecorded session (prevents repeated dead-end searches).

## 4. Zero-Quota Discovery Workflow (4 Progressive Passes)

Never use YouTube Data API `search.list` (`100` units/query) for discovery across 200 interviews. Run discovery offline at `0` YouTube API units and batch-verify at `1` unit per 50 talks:

### Pass 1: Local Transcript and Metadata Extraction (`0` API units)

Extract `(interview_asset_id, speaker, conference, year, talk_topic_clues)` from `media_assets.title`, `description`, and `transcript_text` (specifically scanning for `"your talk"`, `"keynote"`, `"presented"`, `"session"`).

### Pass 2: Conference-First Batch Discovery (`0` YouTube API units)

Work conference-by-conference in order of highest official recording coverage:

1. **GOTO 2014 (`17`) & GOTO 2015 (`23`)**: Official `GOTO Conferences` channel (`UCs_tLP3AiwYKwdUHpltJPuA`) hosts nearly every talk. Fetch their GOTO 2014/2015 playlist items (`1u`/50 items) or match via web search.
2. **RailsConf 2014 (`16`) & WindyCityRails 2012 (`14`)**: Confreaks (`confreaks.tv` / Confreaks YouTube / Wayback) recorded almost every session.
3. **SCNA 2011 (`11`), SCNA 2012 (`20`), SCNA 2013 (`17`)**: Cross-reference Wayback SCNA schedules, 8th Light / SCNA archives, and Vimeo; mark non-speaker organizer interviews as `unrecorded`.
4. **ChicagoWebConf 2012 (`8`), WebVisions 2013 (`6`), SCMC (`2`)**: Match against Wayback schedules and speaker channels.

### Pass 3: Batch Metadata Verification (`1` API unit per 50 talks)

Pass all discovered `presentation_video_id` values through `YoutubeClient#get_videos(batch)` (`1u` per 50 videos) to confirm availability, exact title, duration, and channel attribution in `youtube_videos`.

### Pass 4: Episode-Driven Integration

- Feed verified rows directly into `the-sound-above-producer` episode YAML dossiers and 3-Pane Broadcast Workbenches so each episode opens with both the interview and the speaker's actual stage talk.
- Add verified YouTube presentations to `The Sound Above: Companion Conference Talks & Keynotes` (`50u` each via `mp playlists add`) using spare daily quota after Priority 1 publishing.
