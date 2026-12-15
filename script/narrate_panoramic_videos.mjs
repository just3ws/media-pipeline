#!/usr/bin/env node
// Adds narration in Mike's own authorized voice (local mlx-audio Chatterbox Turbo conditioned on his
// reference recording) plus a subtle original ambient bed to the Panoramic View videos.
// Narration lines are timed to storyboard scene starts. Mike's voice is the presenter's perspective;
// an AI voice (macOS Zoe Premium) is only for when the AI is speaking, which these videos do not use.
// The voice is synthesized, so every page that embeds the result discloses that.

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const FFMPEG = "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg";
const FFPROBE = "/opt/homebrew/opt/ffmpeg-full/bin/ffprobe";
const REF_SRC = process.env.EPISODE_MIKE_VOICE_REF ||
  "/Users/mike/ai/media-pipeline/just3ws-mike/the-sound-above/assets/voice-corpus/h2n-calm-reflective-ref.wav";
const MODEL = "mlx-community/chatterbox-turbo-fp16";
const COPY_HELPER = "/Users/mike/github.com/just3ws/media-pipeline/bin/media_pipeline_coordinated_copy.swift";
const FADE = 0.45;

// Scene durations mirror STORYBOARDS in record_ui_panoramic_walkthrough.mjs (xfade chain).
function sceneStarts(durs) {
  const starts = [0];
  for (let i = 1; i < durs.length; i++) starts.push(starts[i - 1] + durs[i - 1] - FADE);
  return starts;
}

const SITE = "/Users/mike/github.com/just3ws/just3ws.github.io/assets/video";
const PHX = "/Users/mike/github.com/phalanxduel/site/assets/video";

const JOBS = [
  {
    file: `${SITE}/ztranscribe-ui-4d-walkthrough.mp4`,
    windows: (() => {
      const durs = [4.5, 4.5, 5.0, 4.0, 5.0, 4.0];
      const s = sceneStarts(durs);
      const lines = [
        "This is ztranscribe, the transcription subsystem, with its own pipeline runs.",
        "From the parent flow, across the trace parent bridge.",
        "The field video again. Seven stages, raw to published, all done.",
        "Heat shows where the time goes. Degraded probes stay visible.",
        "And its own map. A standard B P M N subprocess, open in any modeler.",
        "Same honesty everywhere. Hollow means no data."
      ];
      return lines.map((text, i) => ({ start: s[i] + 0.25, max: durs[i] - 0.6, text }));
    })()
  },
  {
    file: `${SITE}/media-pipeline-ui-4d-walkthrough.mp4`,
    windows: (() => {
      const durs = [4.5, 4.5, 4.5, 5.5, 4.5, 4.0, 4.0, 4.0, 4.5, 3.8];
      const s = sceneStarts(durs);
      const lines = [
        "This is the media pipeline cockpit. Five hundred fifty nine videos published.",
        "Now the same system in four D. Every node is a real checkpoint.",
        "A field video, asset four twenty three, crossing thirteen checkpoints.",
        "Its lightcycle rides the golden path through the gates, down to publication.",
        "Asset five seventy seven hit an editorial gate, and waited for a human.",
        "Here is the offramp. Held, reviewed, then released.",
        "A duplicate upload, stopped by its content identity hash.",
        "Stopped in twenty five seconds, before transcription or upload.",
        "Behind it all, Z three proofs and NIST controls, checked on every build.",
        "Panoramic View. The map, and the territory, together."
      ];
      return lines.map((text, i) => ({ start: s[i] + 0.25, max: durs[i] - 0.6, text }));
    })()
  },
  {
    file: `${SITE}/panoramic-4d-tron-flythrough.mp4`,
    windows: [
      { start: 0.3, max: 4.0, text: "Forty one live nodes. Four layers. Three planes. One system." },
      { start: 4.8, max: 6.4, text: "Cyan is the golden path. Magenta is a real run. Where they split, that is your delta." },
      { start: 11.8, max: 3.6, text: "Heat shows real latency. Crimson shows real errors." },
      { start: 15.8, max: 4.0, text: "Across the trace parent bridge, into the transcription subsystem." },
      { start: 20.3, max: 3.5, text: "Hollow rings mean no data. Missing data never hides as green." }
    ]
  },
  {
    file: `${PHX}/phalanx-4d-tron-flythrough.mp4`,
    windows: [
      { start: 0.3, max: 4.0, text: "Phalanx Duel in four D. Clients, server, engine, and ledger." },
      { start: 4.8, max: 6.4, text: "A ranked turn in cyan. The classic ace stop in magenta, proved by Z three." },
      { start: 11.8, max: 4.0, text: "Forfeits and illegal actions exit cleanly, never corrupting the ledger." },
      { start: 16.3, max: 4.0, text: "Spectators see fog of war, and every replay proves its hashes." },
      { start: 20.6, max: 3.3, text: "Pure engine. Hashed ledger. Proven." }
    ]
  },
  {
    file: `${PHX}/phalanx-ui-4d-walkthrough.mp4`,
    windows: (() => {
      const durs = [4.5, 4.5, 5.0, 6.0, 4.5, 8.0];
      const s = sceneStarts(durs);
      const lines = [
        "Here is the live game lobby, connected over WebSocket to Fastify.",
        "And here is that same stack, across four layers in four D.",
        "A real twelve turn duel, replayed at step eight from the action ledger.",
        "Every attack rides the engine cascade, with Z three proving the ace stop.",
        "Completed duels update Glicko two ladders, with spectator fog of war.",
        "Every turn hash verified on replay. A game engine you can ride, and prove."
      ];
      return lines.map((text, i) => ({ start: s[i] + 0.25, max: durs[i] - 0.6, text }));
    })()
  }
];

function run(cmd, args) {
  const r = spawnSync(cmd, args, { encoding: "utf8" });
  if (r.status !== 0) throw new Error(`${cmd} failed: ${r.stderr || r.stdout}`);
  return r.stdout.trim();
}

function duration(file) {
  return Number(run(FFPROBE, ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", file]));
}

function stageRef(work) {
  const ref = path.join(work, "mike-ref.wav");
  const size = fs.statSync(REF_SRC).size;
  run("/usr/bin/swift", [COPY_HELPER, REF_SRC, ref, String(size)]);
  if (fs.statSync(ref).size !== size) throw new Error("reference staging size mismatch");
  return ref;
}

function narrate(job, work, silent) {
  const ref = stageRef(work);
  const videoDur = duration(silent);
  const inputs = [];
  const filters = [];
  const labels = [];

  job.windows.forEach((w, i) => {
    const raw = path.join(work, `line_${i}_000.wav`);
    const wav = path.join(work, `line_${i}.wav`);
    run("uvx", ["--from", "mlx-audio", "mlx_audio.tts.generate", "--model", MODEL, "--ref_audio", ref,
      "--text", w.text, "--output_path", work, "--file_prefix", `line_${i}`]);
    const trim = "silenceremove=start_periods=1:start_threshold=-45dB,areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse";
    run(FFMPEG, ["-y", "-loglevel", "error", "-i", raw, "-af", trim, "-ar", "48000", "-ac", "1", wav]);
    const d = duration(wav);
    let tempo = 1.0;
    if (d > w.max) tempo = d / w.max;
    if (tempo > 1.35) throw new Error(`Line too long for window (${d.toFixed(2)}s > ${w.max.toFixed(2)}s): "${w.text}"`);
    process.stderr.write(`  line ${i}: ${d.toFixed(2)}s in ${w.max.toFixed(2)}s window (tempo ${tempo.toFixed(2)})\n`);
    inputs.push("-i", wav);
    const delayMs = Math.round(w.start * 1000);
    filters.push(`[${i + 1}:a]atempo=${tempo.toFixed(3)},adelay=${delayMs}|${delayMs}[n${i}]`);
    labels.push(`[n${i}]`);
  });

  const nIdx = job.windows.length;
  // Original ambient bed: layered low sines with slow tremolo, faded in and out.
  const bed =
    `aevalsrc='0.5*sin(2*PI*55*t)+0.35*sin(2*PI*82.41*t)+0.25*sin(2*PI*110*t)+0.15*sin(2*PI*164.81*t)':s=48000:d=${videoDur.toFixed(3)},` +
    `lowpass=f=700,tremolo=f=0.12:d=0.5,volume=0.07,afade=t=in:d=1.5,afade=t=out:st=${(videoDur - 2).toFixed(2)}:d=2,aformat=channel_layouts=mono[bed]`;
  filters.push(bed);
  filters.push(`${labels.join("")}amix=inputs=${nIdx}:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11,aformat=channel_layouts=mono[voice]`);
  filters.push(`[voice][bed]amix=inputs=2:normalize=0:duration=longest,atrim=0:${videoDur.toFixed(3)},aformat=channel_layouts=stereo[aout]`);

  const out = path.join(work, "narrated.mp4");
  run(FFMPEG, [
    "-y", "-loglevel", "error",
    "-i", silent, ...inputs,
    "-filter_complex", filters.join(";"),
    "-map", "0:v", "-map", "[aout]",
    "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart",
    out
  ]);
  return out;
}

const ONLY = process.env.NARRATE_ONLY;
for (const job of JOBS) {
  if (ONLY && !job.file.includes(ONLY)) continue;
  process.stderr.write(`Narrating ${job.file}\n`);
  const work = fs.mkdtempSync(path.join(os.tmpdir(), "pv-narrate-"));
  try {
    // Always start from the picture only, so re-running replaces earlier narration.
    const silent = path.join(work, "silent.mp4");
    run(FFMPEG, ["-y", "-loglevel", "error", "-i", job.file, "-an", "-c:v", "copy", silent]);
    const out = narrate(job, work, silent);
    fs.copyFileSync(out, job.file);
    process.stderr.write(`  done -> ${(fs.statSync(job.file).size / 1024).toFixed(0)} KB\n`);
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
}
