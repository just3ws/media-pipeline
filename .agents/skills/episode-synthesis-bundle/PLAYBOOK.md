# Episode Synthesis Bundle Runbook & Playbook

Operational procedure for turning `staged/<bundle-slug>.bundle/` into a single `16:9` master ready for `media-pipeline` publication.

## 1. Preflight: Residency & Inventory

```bash
BUNDLE_DIR="$HOME/ai/media-pipeline/just3ws-mike/ramblin-amblin/staged/<bundle-slug>.bundle"
ls -lh "$BUNDLE_DIR"
```

Verify:
- Every file listed in `bundle.yml` exists and has a stable non-zero size.
- Run `ffprobe` on `primary` and each `supplemental_videos` entry to record resolution, fps, pixel format, and audio sample rate:

```bash
ffprobe -v error -show_entries stream=codec_type,codec_name,width,height,r_frame_rate,sample_rate -show_entries format=duration -of default=noprint_wrappers=1 "$BUNDLE_DIR/<primary>.mp4"
```

## 2. Transcribe Primary & Supplemental Speech

Extract 16 kHz mono WAV and run `ztranscribe` into a scratch directory (not `pending/`) so we get exact timestamps for cue mapping and the final `.vtt`:

```bash
WORK_DIR=$(mktemp -d)
ffmpeg -y -i "$BUNDLE_DIR/<primary>.mp4" -vn -ac 1 -ar 16000 -c:a pcm_s16le "$WORK_DIR/primary.wav"
ztranscribe --from-wav "$WORK_DIR/primary.wav" --output-base "$WORK_DIR/primary"
```

Inspect `$WORK_DIR/primary.json` or `$WORK_DIR/primary.txt` to locate exact timestamps (`from_ms` / `to_ms`) for:
- `pre_show`: opening / pre-show mentions
- `wheres_mike`: moments referencing audience recordings or `"Where's Mike?"`
- `post_show`: closing / post-show mentions

## 3. Render `16:9` Master via `ffmpeg`

Standardize all visual inputs to `1920x1080` (`yuv420p`, `30fps` or primary fps) and audio to `48000 Hz` stereo AAC:

- **Landscape or portrait stills**: Use blurred `16:9` pillarbox background + sharp foreground fit so vertical phone photos or screenshots never stretch or crop:
  ```text
  scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,boxblur=20:5[bg];
  scale=1920:1080:force_original_aspect_ratio=decrease[fg];
  [bg][fg]overlay=(W-w)/2:(H-h)/2,setsar=1
  ```
- **Cutaway stills over primary speech**: Overlay the formatted still on the primary video track during `[t_start, t_end]` using `enable='between(t,START,END)'` so the primary voiceover continues uninterrupted underneath.
- **Appended supplemental video (`placement: append`)**: Normalize resolution/SAR/audio sample rate to match `primary`, then concatenate with the `concat` filter (`[v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]`).

## 4. Generate Sidecar `.yml` and `.vtt`

1. Build `<bundle-slug>.yml` with:
   - `title`: Episode title (`<= 100` chars, no `\u2014`)
   - `description`: Spoken overview + explicit link to `links.playlist_url` (e.g. `https://www.youtube.com/playlist?list=PLaoHNywA8owE`) + recorded date
   - `tags`: Relevant series and event tags
   - `recorded_at`: From `bundle.yml` / primary EXIF
2. Build `<bundle-slug>.vtt` by carrying `primary.vtt` cues (and shifting + appending any `supplemental` speech cues by `primary` duration).

## 5. Verify, Promote, and Archive

1. Verify the rendered `<bundle-slug>.mp4` with `ffprobe` (`1920x1080`, `h264`, `aac`, `48000 Hz`, expected total duration).
2. Move `<bundle-slug>.mp4`, `<bundle-slug>.yml`, and `<bundle-slug>.vtt` into `~/ai/media-pipeline/just3ws-mike/<target>/pending/`.
3. Archive the source `.bundle/` directory to `~/ai/media-pipeline/just3ws-mike/_external_archive/bundles/<bundle-slug>.bundle/`.
4. Trigger `bin/mp scan` and monitor with `bin/mp status --tsv`.
