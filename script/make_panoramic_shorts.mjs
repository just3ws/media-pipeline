#!/usr/bin/env node
// Cuts 1080x1920 (9:16) Shorts from the narrated Panoramic View videos:
// blurred full-bleed backdrop, the 16:9 video centered, title above, AI-voice disclosure below
// (kept inside the Shorts safe zone). Output is local only; staging for publication is a separate,
// operator-approved step.

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

const FFMPEG = "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg";
const FONT = "/System/Library/Fonts/Helvetica.ttc";
const OUT_DIR = path.resolve(process.argv[2] || "tmp/panoramic-shorts");
const SITE = "/Users/mike/github.com/just3ws/just3ws.github.io/assets/video";
const PHX = "/Users/mike/github.com/phalanxduel/site/assets/video";

const SHORTS = [
  { src: `${SITE}/panoramic-4d-tron-flythrough.mp4`, out: "panoramic-view-4d-tron-grid.mp4", title: "Riding the grid in 4D", sub: "Panoramic View on a live media pipeline" },
  { src: `${SITE}/media-pipeline-ui-4d-walkthrough.mp4`, out: "panoramic-view-ui-to-4d.mp4", title: "From UI to 4D and back", sub: "Real videos through real gates" },
  { src: `${SITE}/ztranscribe-ui-4d-walkthrough.mp4`, out: "ztranscribe-ui-to-4d.mp4", title: "ztranscribe in 4D", sub: "Seven stages across the trace bridge" },
  { src: `${PHX}/phalanx-4d-tron-flythrough.mp4`, out: "phalanx-duel-4d-orbit.mp4", title: "Phalanx Duel in 4D", sub: "Deterministic engine, proven rules" },
  { src: `${PHX}/phalanx-ui-4d-walkthrough.mp4`, out: "phalanx-duel-ui-to-4d.mp4", title: "Live duel replay to 4D", sub: "Every turn hash, mapped and proven" }
];

fs.mkdirSync(OUT_DIR, { recursive: true });

for (const s of SHORTS) {
  const out = path.join(OUT_DIR, s.out);
  const esc = (t) => t.replace(/[:\\']/g, "\\$&");
  const filter = [
    "[0:v]split=2[bgsrc][fgsrc]",
    "[bgsrc]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,gblur=sigma=30,eq=brightness=0.06:saturation=1.5:contrast=1.2[bg]",
    "[fgsrc]scale=1080:-2[fg]",
    "[bg][fg]overlay=(W-w)/2:(H-h)/2-60[base]",
    `[base]drawtext=fontfile=${FONT}:text='${esc(s.title)}':fontcolor=white:fontsize=72:x=(w-text_w)/2:y=330:shadowcolor=black@0.7:shadowx=3:shadowy=3,` +
      `drawtext=fontfile=${FONT}:text='${esc(s.sub)}':fontcolor=0x67e8f9:fontsize=40:x=(w-text_w)/2:y=430:shadowcolor=black@0.7:shadowx=2:shadowy=2,` +
      `drawtext=fontfile=${FONT}:text='Narration by Mike Hall (synthesized voice)':fontcolor=white@0.85:fontsize=30:x=(w-text_w)/2:y=1330,` +
      `drawtext=fontfile=${FONT}:text='just3ws.com/panoramic-view':fontcolor=0x67e8f9:fontsize=34:x=(w-text_w)/2:y=1385[v]`
  ].join(";");
  const r = spawnSync(FFMPEG, [
    "-y", "-loglevel", "error", "-i", s.src,
    "-filter_complex", filter,
    "-map", "[v]", "-map", "0:a",
    "-c:v", "libx264", "-preset", "medium", "-crf", "21", "-pix_fmt", "yuv420p",
    "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", out
  ], { encoding: "utf8" });
  if (r.status !== 0) { console.error(r.stderr); process.exit(1); }
  console.error(`${s.out}: ${(fs.statSync(out).size / 1024).toFixed(0)} KB`);
}
