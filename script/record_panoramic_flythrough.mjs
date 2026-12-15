#!/usr/bin/env node
// Zero-dependency 1080p Tron Grid Flythrough recorder for /panoramic/orbit.
// Uses headless Chrome DevTools Protocol + native Node WebSocket + ffmpeg-full.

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

const URL = flag("--url", "https://media-pipeline.localhost/panoramic/orbit?mode=tron&cinema=1");
const OUT = path.resolve(flag("--out", "tmp/panoramic-tron-flythrough.mp4"));
const POSTER = flag("--poster", "");
const FPS = Number(flag("--fps", "30"));
const WIDTH = Number(flag("--width", "1920"));
const HEIGHT = Number(flag("--height", "1080"));
const CHROME = process.env.CHROME_BIN || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const FFMPEG = fs.existsSync("/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg")
  ? "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
  : "ffmpeg";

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

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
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
    } catch {
      // Chrome still starting
    }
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
    const res = await this.send("Runtime.evaluate", {
      expression,
      returnByValue: true,
      awaitPromise: true
    });
    if (res.exceptionDetails) {
      throw new Error(res.exceptionDetails.text || JSON.stringify(res.exceptionDetails));
    }
    return res.result ? res.result.value : undefined;
  }

  close() {
    try { this.ws.close(); } catch { /* noop */ }
  }
}

async function main() {
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  if (POSTER) fs.mkdirSync(path.dirname(path.resolve(POSTER)), { recursive: true });

  const port = await getFreePort();
  const profileDir = fs.mkdtempSync(path.join(os.tmpdir(), "pv3d-tron-"));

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
      "--disable-background-networking",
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
    await cdp.send("Emulation.setDeviceMetricsOverride", {
      width: WIDTH,
      height: HEIGHT,
      deviceScaleFactor: 1,
      mobile: false
    });

    process.stderr.write(`Navigating to ${URL}...\n`);
    await cdp.send("Page.navigate", { url: URL });

    const readyStart = Date.now();
    let ready = false;
    while (Date.now() - readyStart < 20000) {
      ready = await cdp.evalValue("Boolean(window.__pv3d && window.__pv3d.isReady())");
      if (ready) break;
      await sleep(200);
    }
    if (!ready) throw new Error("3D Panoramic Orbit did not report ready within 20s");

    const durationSec = (await cdp.evalValue("window.__pv3d.durationSec")) || 24;
    const totalFrames = Math.round(durationSec * FPS);
    const posterFrame = Math.round(6.5 * FPS);

    process.stderr.write(`Recording ${totalFrames} frames (${durationSec}s @ ${FPS}fps, ${WIDTH}x${HEIGHT}) -> ${OUT}\n`);

    const ff = spawn(
      FFMPEG,
      [
        "-y",
        "-loglevel", "error",
        "-f", "image2pipe",
        "-vcodec", "png",
        "-r", String(FPS),
        "-i", "-",
        "-c:v", "libx264",
        "-preset", "medium",
        "-crf", "22",
        "-pix_fmt", "yuv420p",
        "-movflags", "+faststart",
        OUT
      ],
      { stdio: ["pipe", "inherit", "inherit"] }
    );

    const ffDone = new Promise((resolve, reject) => {
      ff.on("exit", (code) => (code === 0 ? resolve() : reject(new Error(`ffmpeg exited ${code}`))));
      ff.on("error", reject);
    });

    for (let f = 0; f < totalFrames; f++) {
      const tSec = f / FPS;
      const dataUrl = await cdp.evalValue(
        `(function(){ window.__pv3d.renderAt(${tSec.toFixed(4)}); var c = document.getElementById('pv3dCanvas') || document.querySelector('canvas'); return c.toDataURL('image/png'); })()`
      );
      const b64 = dataUrl.slice("data:image/png;base64,".length);
      const buf = Buffer.from(b64, "base64");
      if (POSTER && f === posterFrame) {
        fs.writeFileSync(path.resolve(POSTER), buf);
      }
      if (!ff.stdin.write(buf)) {
        await new Promise((r) => ff.stdin.once("drain", r));
      }
      if ((f + 1) % 120 === 0 || f + 1 === totalFrames) {
        process.stderr.write(`  frame ${f + 1}/${totalFrames}\n`);
      }
    }

    ff.stdin.end();
    await ffDone;
    const sizeKb = Math.round(fs.statSync(OUT).size / 1024);
    process.stderr.write(`Done: ${OUT} (${sizeKb} KB)\n`);
  } finally {
    if (cdp) cdp.close();
    chrome.kill("SIGTERM");
    try { fs.rmSync(profileDir, { recursive: true, force: true }); } catch { /* noop */ }
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
