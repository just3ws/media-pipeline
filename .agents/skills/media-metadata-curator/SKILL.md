---
name: media-metadata-curator
description: Curates and standardizes titles, descriptions, tags, social copy, and knowledge base lessons learned across video assets and targets. Enforces YouTube API character limits, angle bracket constraints, and cross-platform formatting for Mastodon and LinkedIn.
---

# Media Metadata Curator

The `media-metadata-curator` manages the editorial content and publication surfaces for media assets in the `media-pipeline` system.

## Editorial Boundaries & Constraints

1. **YouTube Titles**:
   - Strictly bounded to 100 characters max.
   - Revealing intention: format with series name, speaker/topic, and contextual tag.
   - Zero em dashes: use colons, pipes, or parentheses.

2. **YouTube Descriptions**:
   - Strictly bounded to 5,000 characters max.
   - Zero raw angle brackets (`<` or `>`): YouTube API v3 rejects descriptions containing unescaped HTML/XML brackets.
   - Structured sections:
     - Opening synopsis (1 to 2 paragraphs)
     - Key discussion timestamps/chapters
     - Historical provenance and related series links
     - Closing credits and community acknowledgments

3. **Tags**:
   - Maximum 20 tags per video asset.
   - Lowercase or Title Case, comma-separated in sidecars, array format in SQLite.

4. **Social Copy**:
   - Tailored publication summaries for Mastodon (500 chars) and LinkedIn (long-form).
   - Highlighting practical systems lessons, psychological safety, and craftsman techniques.

5. **Lessons Learned & Knowledge Base**:
   - Extract timeless engineering takeaways from speech-to-text transcripts.
   - Store in `MediaAsset#lessons_learned` for cross-referencing into personal notes and career datalake.

## Content Propagation Workflow

1. Navigate to asset detail: `https://media-pipeline.localhost/media_assets/<id>`
2. Click **Edit Metadata & Context** (`/media_assets/<id>/edit`)
3. Modify Title, Description, Tags, Privacy, Social Copy, or Lessons Learned.
4. Click **Save Changes**:
   - An immutable snapshot is saved in `media_asset_versions` to track content evolution.
5. Click **Propagate to YouTube**:
   - The updated snippet is pushed via YouTube Data API v3 (`videos.update`).

## Known transcription corrections

- In Chicago train and station context, transcribe **Ogilvie** (Ogilvie
  Transportation Center, OTC), not “Ogilvy.” Apply this correction to the
  transcript text and WebVTT captions when editing an affected recording.
- In this same context, “the L” means Chicago's elevated train system; do not
  normalize it to “elk.”
