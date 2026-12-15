#!/usr/bin/env node
// Bidirectional UI <-> 4D Panoramic View Walkthrough Video Recorder.
// Alternates real live UI screens with live 4D Panoramic Orbit flythrough slices,
// stitching them with smooth ffmpeg xfade transitions into a 1080p H.264 MP4.

import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import net from "node:net";

const args = process.argv.slice(2);
function flag(name, fallback) {
  const idx = args.indexOf(name);
  return idx !== -1 && args[idx + 1] ? args[idx + 1] : fallback;
}

const PRESET = flag("--preset", "media-pipeline");
const BASE_URL = flag("--base-url", PRESET === "phalanx-duel" ? "http://127.0.0.1:18941" : "https://media-pipeline.localhost").replace(/\/$/, "");
const OUT = path.resolve(flag("--out", `tmp/${PRESET}-ui-panoramic-walkthrough.mp4`));
const POSTER = flag("--poster", "");
const FPS = Number(flag("--fps", "30"));
const WIDTH = 1920;
const HEIGHT = 1080;
const CHROME = process.env.CHROME_BIN || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const FFMPEG = fs.existsSync("/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg")
  ? "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
  : "ffmpeg";

const STORYBOARDS = {
  ztranscribe: [
    {
      type: "ui",
      url: `${BASE_URL}/ztranscribe`,
      durationSec: 4.5,
      badge: "SUBSYSTEM UI (L3)  <->  ztranscribe.v1 (Z+)",
      title: "01 · ztranscribe: the transcription subsystem",
      sub: "Its own pipeline runs, stage state, and known terms, linked to the parent flow by trace identity"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic/orbit?mode=tron&cinema=1`,
      tStart: 15.5,
      tEnd: 20.0
    },
    {
      type: "ui",
      url: `${BASE_URL}/ztranscribe/transcriptions/source/9W3-VwL-XpA`,
      durationSec: 5.0,
      badge: "REAL RUN  ->  7 OF 7 STAGES DONE",
      title: "02 · Asset #423 transcription: raw to published",
      sub: "raw, cleaned, distilled, timeline, diarized, embedded, published (298s field video)"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic/orbit?mode=tron&cinema=1`,
      tStart: 11.5,
      tEnd: 15.5
    },
    {
      type: "ui",
      url: `${BASE_URL}/panoramic/ztranscribe`,
      durationSec: 5.0,
      badge: "BPMN SUBPROCESS  <->  4D MAP",
      title: "03 · The ztranscribe.v1 subprocess map",
      sub: "Standard BPMN 2.0 you can open in any modeler, with live gate evidence and honest NO DATA states"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic/orbit?mode=tron&cinema=1`,
      tStart: 20.0,
      tEnd: 24.0
    }
  ],
  "media-pipeline": [
    {
      type: "ui",
      url: `${BASE_URL}/`,
      durationSec: 4.5,
      badge: "UI HORIZON (L1/L2)  <->  4D SYSTEM MAP",
      title: "01 · Media Pipeline Operator Cockpit",
      sub: "Live queue state, YouTube quota telemetry, and staged assets before entering the 4D Panoramic Orbit"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic/orbit?mode=tron&cinema=1`,
      tStart: 0.0,
      tEnd: 4.5
    },
    {
      type: "ui",
      url: `${BASE_URL}/media_assets/423`,
      durationSec: 4.5,
      badge: "REAL VIDEO #423  ->  GOLDEN PATH (13 CHECKPOINTS)",
      title: "02 · Field Video (#423): Black cat on trail with prey",
      sub: "Ramblin' & Amblin' (4m 59s, youtu.be/9W3-VwL-XpA) · 320 observations across L1-L4 to Patreon & YouTube closeout"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic/orbit?mode=tron&cinema=1`,
      tStart: 5.0,
      tEnd: 10.5
    },
    {
      type: "ui",
      url: `${BASE_URL}/media_assets/577`,
      durationSec: 4.5,
      badge: "REAL VIDEO #577  ->  EDITORIAL GATE OFFRAMP",
      title: "03 · 2015 Archive (#577): GOTO Chicago Mic & Lighting Test",
      sub: "Triggered title_review_gate offramp (title_review_required), held safely for curation, then published cleanly"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic/orbit?mode=tron&cinema=1`,
      tStart: 11.5,
      tEnd: 15.5
    },
    {
      type: "ui",
      url: `${BASE_URL}/media_assets/616`,
      durationSec: 4.0,
      badge: "REAL VIDEO #616  ->  SHA-256 DUPLICATE SHIELD",
      title: "04 · Duplicate Upload (#616): Stopped in 25.3s",
      sub: "Blocked at intake.content_identity (offramp: duplicate_content) before spending GPU transcription or YouTube quota"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic/orbit?mode=tron&cinema=1`,
      tStart: 15.8,
      tEnd: 19.8
    },
    {
      type: "ui",
      url: `${BASE_URL}/_docs`,
      durationSec: 4.5,
      badge: "VERIFICATION PLANE (L4)  <->  Z3 7/7 PROVED · NIST 10/10 PASS",
      title: "05 · Living /_docs Audit Portal, Z3 Proofs & NIST Controls",
      sub: "Machine-checked SMT-LIB 2 theorems, 21 compiled SVGs, GraphQL SDL, and zero-drift rake docs:verify gates"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic/orbit?mode=tron&cinema=1`,
      tStart: 20.2,
      tEnd: 24.0
    }
  ],
  "phalanx-duel": [
    {
      type: "ui",
      url: "http://localhost:3001/?screen=lobby",
      waitMs: 1200,
      durationSec: 4.5,
      badge: "LIVE CLIENT (L1/L2)  <->  FASTIFY :3001 WEBSOCKET",
      title: "01 · Live Preact Duel Lobby & Fastify :3001 WebSocket",
      sub: "Real-time matchmaking across PvP and Bot ladders with OpenTelemetry W3C traceparent active"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic-orbit/?mode=tron&cinema=1`,
      tStart: 0.0,
      tEnd: 4.5
    },
    {
      type: "ui",
      url: "http://localhost:3001/?screen=rewatch&matchId=bd58b4e5-938f-4e59-9294-ad7a24a50571&step=8",
      waitMs: 1500,
      durationSec: 5.0,
      badge: "REAL MATCH REPLAY (STEP 8)  ->  L3 ENGINE & COMBAT CASCADE",
      title: "02 · Rewatching Real 12-Turn PvP Duel at Step 8",
      sub: "2x4 Classic battlefield reconstructed from the append-only action ledger with SHA-256 turnHash verification"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic-orbit/?mode=tron&cinema=1`,
      tStart: 5.0,
      tEnd: 11.0
    },
    {
      type: "ui",
      url: "http://localhost:3001/?screen=ladder",
      waitMs: 1100,
      durationSec: 4.5,
      badge: "GLICKO-2 & FOG OF WAR  <->  Z- / Z+ PLANES",
      title: "03 · Live Glicko-2 Ranked Ladders & Spectator Projection",
      sub: "Server-side Fog-of-War masks opponent hands while completed duels settle ratings into PostgreSQL"
    },
    {
      type: "orbit",
      url: `${BASE_URL}/panoramic-orbit/?mode=tron&cinema=1`,
      tStart: 16.0,
      tEnd: 24.0
    }
  ]
};

function getFreePort() {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.listen(0, "127.0.0.1", () => {
      const { port } = srv.address();
      srv.close(() => resolve(port));
    });
    srv.on("error", reject);
  });
}

function sleep(ms) { return new Promise((r) => setTimeout(r, ms)); }

function runFfmpeg(ffArgs) {
  return new Promise((resolve, reject) => {
    const p = spawn(FFMPEG, ffArgs, { stdio: ["ignore", "inherit", "inherit"] });
    p.on("exit", (code) => (code === 0 ? resolve() : reject(new Error(`ffmpeg exited ${code}`))));
    p.on("error", reject);
  });
}

async function waitForCdpTarget(port, timeoutMs = 15000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    try {
      const res = await fetch(`http://127.0.0.1:${port}/json/list`);
      if (res.ok) {
        const list = await res.json();
        const page = list.find((t) => t.type === "page" && t.webSocketDebuggerUrl);
        if (page) return page.webSocketDebuggerUrl;
      }
    } catch { /* waiting */ }
    await sleep(150);
  }
  throw new Error(`Timed out waiting for Chrome DevTools on port ${port}`);
}

class CdpClient {
  constructor(wsUrl) {
    this.wsUrl = wsUrl;
    this.seq = 0;
    this.pending = new Map();
  }
  connect() {
    return new Promise((resolve, reject) => {
      this.ws = new WebSocket(this.wsUrl);
      this.ws.addEventListener("open", () => resolve());
      this.ws.addEventListener("error", (err) => reject(err));
      this.ws.addEventListener("message", (ev) => {
        const msg = JSON.parse(ev.data.toString());
        if (msg.id && this.pending.has(msg.id)) {
          const { resolve: res, reject: rej } = this.pending.get(msg.id);
          this.pending.delete(msg.id);
          if (msg.error) rej(new Error(msg.error.message || JSON.stringify(msg.error)));
          else res(msg.result);
        }
      });
    });
  }
  send(method, params = {}) {
    const id = ++this.seq;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }
  async evalValue(expression) {
    const res = await this.send("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true });
    if (res.exceptionDetails) throw new Error(res.exceptionDetails.text || JSON.stringify(res.exceptionDetails));
    return res.result ? res.result.value : undefined;
  }
  close() { try { this.ws.close(); } catch { /* noop */ } }
}

async function waitForDocReady(cdp, timeoutMs = 15000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const rs = await cdp.evalValue("document.readyState");
    if (rs === "complete") { await sleep(450); return; }
    await sleep(150);
  }
}

async function renderUiScene(cdp, scene, outMp4, posterOut) {
  process.stderr.write(`  [UI] ${scene.title} -> ${scene.url}\n`);
  await cdp.send("Page.navigate", { url: scene.url });
  await waitForDocReady(cdp);
  if (scene.waitMs) await sleep(Number(scene.waitMs));

  if (scene.scrollY) {
    await cdp.evalValue(`window.scrollTo(0, ${Number(scene.scrollY)})`);
    await sleep(250);
  }

  // Inject crisp dark-glass Panoramic View HUD callout overlay onto the live page
  const badgeJson = JSON.stringify(scene.badge);
  const titleJson = JSON.stringify(scene.title);
  const subJson = JSON.stringify(scene.sub);
  await cdp.evalValue(`(function(){
    var old = document.getElementById('__pv_walkthrough_hud');
    if (old) old.remove();
    var el = document.createElement('div');
    el.id = '__pv_walkthrough_hud';
    el.style.cssText = 'position:fixed;left:24px;bottom:24px;z-index:2147483647;max-width:960px;padding:16px 22px;border-radius:14px;background:rgba(5,11,24,0.92);border:1.5px solid rgba(34,211,238,0.72);box-shadow:0 18px 48px rgba(0,0,0,0.65);font-family:-apple-system,BlinkMacSystemFont,Inter,sans-serif;color:#f8fafc;backdrop-filter:blur(12px);';
    el.innerHTML =
      '<div style="font:800 12px ui-monospace,Menlo,monospace;letter-spacing:0.08em;color:#22d3ee;margin-bottom:5px;">' + ${badgeJson} + '</div>' +
      '<div style="font:800 22px -apple-system,BlinkMacSystemFont,Inter,sans-serif;color:#f8fafc;margin-bottom:4px;">' + ${titleJson} + '</div>' +
      '<div style="font:500 14px -apple-system,BlinkMacSystemFont,Inter,sans-serif;color:#cbd5e1;line-height:1.4;">' + ${subJson} + '</div>';
    document.body.appendChild(el);
  })()`);
  await sleep(150);

  const shot = await cdp.send("Page.captureScreenshot", { format: "png" });
  const pngPath = outMp4.replace(/\.mp4$/, ".png");
  const pngBuf = Buffer.from(shot.data, "base64");
  fs.writeFileSync(pngPath, pngBuf);
  if (posterOut) fs.writeFileSync(posterOut, pngBuf);

  // Subtle slow zoom-in over durationSec so UI scenes feel alive and crisp
  const frames = Math.round(scene.durationSec * FPS);
  await runFfmpeg([
    "-y", "-loglevel", "error",
    "-loop", "1", "-i", pngPath,
    "-vf", `scale=1920:1080,zoompan=z='min(zoom+0.00025,1.035)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=${frames}:s=1920x1080:fps=${FPS}`,
    "-t", String(scene.durationSec),
    "-c:v", "libx264", "-preset", "fast", "-crf", "20", "-pix_fmt", "yuv420p",
    outMp4
  ]);
}

async function renderOrbitScene(cdp, scene, outMp4) {
  const dur = scene.tEnd - scene.tStart;
  process.stderr.write(`  [4D] ${scene.tStart}s..${scene.tEnd}s (${dur.toFixed(1)}s) -> ${scene.url}\n`);
  const curUrl = await cdp.evalValue("window.location.href");
  if (!curUrl || !curUrl.startsWith(scene.url.split("?")[0])) {
    await cdp.send("Page.navigate", { url: scene.url });
  }
  const start = Date.now();
  while (Date.now() - start < 20000) {
    const ready = await cdp.evalValue("Boolean(window.__pv3d && window.__pv3d.isReady())");
    if (ready) break;
    await sleep(200);
  }

  const totalFrames = Math.round(dur * FPS);
  const ff = spawn(
    FFMPEG,
    [
      "-y", "-loglevel", "error",
      "-f", "image2pipe", "-vcodec", "png", "-r", String(FPS), "-i", "-",
      "-c:v", "libx264", "-preset", "fast", "-crf", "20", "-pix_fmt", "yuv420p",
      outMp4
    ],
    { stdio: ["pipe", "inherit", "inherit"] }
  );
  const ffDone = new Promise((resolve, reject) => {
    ff.on("exit", (code) => (code === 0 ? resolve() : reject(new Error(`ffmpeg exited ${code}`))));
    ff.on("error", reject);
  });

  for (let f = 0; f < totalFrames; f++) {
    const t = scene.tStart + f / FPS;
    const dataUrl = await cdp.evalValue(
      `(function(){ window.__pv3d.renderAt(${t.toFixed(4)}); var c = document.getElementById('pv3dCanvas') || document.querySelector('canvas'); return c.toDataURL('image/png'); })()`
    );
    const buf = Buffer.from(dataUrl.slice("data:image/png;base64,".length), "base64");
    if (!ff.stdin.write(buf)) await new Promise((r) => ff.stdin.once("drain", r));
  }
  ff.stdin.end();
  await ffDone;
}

async function main() {
  const scenes = STORYBOARDS[PRESET];
  if (!scenes) throw new Error(`Unknown preset "${PRESET}". Valid: ${Object.keys(STORYBOARDS).join(", ")}`);

  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  if (POSTER) fs.mkdirSync(path.dirname(path.resolve(POSTER)), { recursive: true });

  const workDir = fs.mkdtempSync(path.join(os.tmpdir(), `pv-walkthrough-${PRESET}-`));
  const profileDir = fs.mkdtempSync(path.join(os.tmpdir(), "pv-chrome-"));
  const port = await getFreePort();

  const chrome = spawn(
    CHROME,
    [
      "--headless=new",
      `--remote-debugging-port=${port}`,
      `--window-size=${WIDTH},${HEIGHT}`,
      "--force-device-scale-factor=1",
      "--ignore-certificate-errors",
      "--no-first-run",
      "--no-default-browser-check",
      `--user-data-dir=${profileDir}`,
      "about:blank"
    ],
    { stdio: ["ignore", "ignore", "pipe"] }
  );

  let cdp;
  try {
    const wsUrl = await waitForCdpTarget(port);
    cdp = new CdpClient(wsUrl);
    await cdp.connect();
    await cdp.send("Page.enable");
    await cdp.send("Emulation.setDeviceMetricsOverride", { width: WIDTH, height: HEIGHT, deviceScaleFactor: 1, mobile: false });

    const clipPaths = [];
    const clipDurs = [];
    for (let i = 0; i < scenes.length; i++) {
      const sc = scenes[i];
      const clipOut = path.join(workDir, `scene_${String(i).padStart(2, "0")}.mp4`);
      // Capture poster on scene 2 (e.g. real match replay / real asset) if present, else scene 0
      const wantPoster = POSTER && (scenes.length >= 3 ? i === 2 : i === 0);
      if (sc.type === "ui") {
        await renderUiScene(cdp, sc, clipOut, wantPoster ? path.resolve(POSTER) : "");
        clipDurs.push(sc.durationSec);
      } else {
        await renderOrbitScene(cdp, sc, clipOut);
        clipDurs.push(sc.tEnd - sc.tStart);
      }
      clipPaths.push(clipOut);
    }

    // Stitch with 0.45s smooth xfade transitions
    const fade = 0.45;
    const inputs = clipPaths.flatMap((p) => ["-i", p]);
    const filters = [];
    let offset = clipDurs[0] - fade;
    let prev = "[0:v]";
    for (let i = 1; i < clipPaths.length; i++) {
      const outLabel = i === clipPaths.length - 1 ? "[vout]" : `[v${i}]`;
      filters.push(`${prev}[${i}:v]xfade=transition=fade:duration=${fade}:offset=${offset.toFixed(3)}${outLabel}`);
      prev = outLabel;
      offset += clipDurs[i] - fade;
    }

    process.stderr.write(`Stitching ${clipPaths.length} scenes with xfade -> ${OUT}\n`);
    await runFfmpeg([
      "-y", "-loglevel", "error",
      ...inputs,
      "-filter_complex", filters.join(";"),
      "-map", "[vout]",
      "-c:v", "libx264", "-preset", "medium", "-crf", "22", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
      OUT
    ]);

    const sizeKb = Math.round(fs.statSync(OUT).size / 1024);
    process.stderr.write(`Done: ${OUT} (${sizeKb} KB)\n`);
  } finally {
    if (cdp) cdp.close();
    chrome.kill("SIGTERM");
    try { fs.rmSync(profileDir, { recursive: true, force: true }); } catch { /* noop */ }
    try { fs.rmSync(workDir, { recursive: true, force: true }); } catch { /* noop */ }
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
