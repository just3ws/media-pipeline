# Duplicate evidence and publication blockages

## Duplicate review

Use `mp duplicates --level catalog` first, then request `stored`, `filesystem`, `media`, and `hash` only while uncertainty remains. The command is read-only. It never hydrates an online-only file. Hash comparison requires two explicit IDs and a `--max-bytes` budget.

The versioned 0–100 score is an evidence rating, not a calibrated probability. Positive weights are: normalized filename +12; recorded size +18; target +2; catalog dates within 10 minutes +3; stored duration within 250 ms +12; stored recorded time within 2 seconds +10; stored format +3; encoder +2; model +2; bitrate within 1% +2; actual file size +15; filesystem modification times within 2 seconds +2; ffprobe stream layout +10; ffprobe duration +8; whitelisted ExifTool agreement +5; fresh prior ffprobe stream review +10; fresh prior whitelisted metadata review +5. Conflicting recorded/actual sizes subtract 20, duration conflicts subtract 12, timestamp conflicts subtract 10, stream-layout conflicts subtract 20, and ffprobe-duration conflicts subtract 12. The total clamps to 0–100.

Confidence bands are low (0–39), possible (40–64), strong (65–79), and high (80–100). At high confidence, more expensive media or hash reads are skipped unless hash is explicitly forced. A high same-media score does not establish byte identity; only equal SHA-256 values do. Different sizes already establish that byte identity is impossible.

## Blockage review and remediation

Run `mp blockages [--target SLUG] [--ids ID[,ID]] [--json]` for a read-only per-asset report. Each item names the reason, active guards, whether it will clear after a known event, and the likely next action. Daily reports carry the same analysis. Reports omit transcript excerpts, GPS values, and filesystem paths.

The asset detail page lists active publication guards. A missing-transcription exception is available only when it is the sole blocker. When the source has no audio stream and transcription is consequently absent, the page offers one paired, rationale-recorded exception for those two guards. That exception publishes without captions and suppresses repeat local/canonical transcription attempts. Editorial and rights review, title review, duplicate identity, cancellation, and uncertain-upload reconciliation remain separate non-bypassable gates. Overrides are recorded per asset and do not change other held assets.

Quota waits can clear after quota recovery and dispatcher activity. Editorial/title/identity holds need an operator decision. Technical failures need source or processing repair, unless an explicitly supported guard exception applies and all other gates are already clear.
