#!/usr/bin/env node
// Sail Replays — the still PNG and the 14 s MP4 for each sail in web/sails/sails.json (HANDOFF §2).
// text2sail will do this once on upload; until then this stands in for it.
//
//   node web/tools/render-sails.mjs [id …] [--no-video]
//
// Needs Playwright's Chromium and ffmpeg. Steps the same replay the page runs (lib/replay.js seek)
// at 30 fps, 1080×1080, H.264 yuv420p, no audio. The still is the replay's last frame.
import { createServer } from 'node:http';
import { readFileSync, mkdirSync, rmSync, statSync } from 'node:fs';
import { join, resolve, extname, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';

const WEB = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const { chromium } = createRequire(import.meta.url)('playwright');
const FPS = 30;
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.png': 'image/png' };

const args = process.argv.slice(2);
const noVideo = args.includes('--no-video');
const only = args.filter(a => !a.startsWith('--'));
const { sails } = JSON.parse(readFileSync(join(WEB, 'sails/sails.json'), 'utf8'));

const PAGE = `<!doctype html><meta charset="utf-8"><style>html,body{margin:0;background:#0B0E12}</style><div id="host"></div>
<script type="module">
import { cardSVG, DUR } from '/lib/sailcard.js';
import { mount } from '/lib/replay.js';
const s = await (await fetch('/sails/' + new URLSearchParams(location.search).get('id') + '/sail.json')).json();
document.getElementById('host').innerHTML = cardSVG(s, { still: false });
const r = mount(document.getElementById('card'), s);
window.seek = a => r.seek(a); window.DUR = DUR; r.seek(DUR);
await document.fonts.ready; window.ready = true;
</script>`;

const server = createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  if (url.pathname === '/render') { res.writeHead(200, { 'content-type': 'text/html' }); return res.end(PAGE); }
  try {
    const body = readFileSync(join(WEB, decodeURIComponent(url.pathname)));
    res.writeHead(200, { 'content-type': TYPES[extname(url.pathname)] || 'application/octet-stream' }); res.end(body);
  } catch { res.writeHead(404); res.end(); }
}).listen(0);
const base = `http://localhost:${server.address().port}`;

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1080, height: 1080 }, deviceScaleFactor: 1 });
for (const { id } of sails) {
  if (only.length && !only.includes(id)) continue;
  await page.goto(`${base}/render?id=${id}`);
  await page.waitForFunction(() => window.ready);
  const card = page.locator('#card');
  const out = join(WEB, 'sails', id);
  mkdirSync(out, { recursive: true });
  await card.screenshot({ path: join(out, 'still.png') });
  if (!noVideo) {
    const tmp = join(tmpdir(), `sail-${id}-frames`);
    rmSync(tmp, { recursive: true, force: true }); mkdirSync(tmp, { recursive: true });
    const frames = Math.round(14 * FPS);
    for (let k = 0; k < frames; k++) {
      await page.evaluate(a => window.seek(a), k / FPS);
      await card.screenshot({ path: join(tmp, `f${String(k).padStart(4, '0')}.png`) });
    }
    execFileSync('ffmpeg', ['-v', 'error', '-y', '-framerate', String(FPS), '-i', join(tmp, 'f%04d.png'), '-an',
      '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', '-movflags', '+faststart', join(out, 'replay.mp4')]);
    rmSync(tmp, { recursive: true, force: true });
  }
  const kb = f => { try { return Math.round(statSync(join(out, f)).size / 1024) + ' KB'; } catch { return '-'; } };
  console.log(id, 'still', kb('still.png'), 'replay', kb('replay.mp4'));
}
await browser.close();
server.close();
