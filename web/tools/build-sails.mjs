#!/usr/bin/env node
// Sail Replays — static data until text2sail's API exists (HANDOFF §3).
//
//   node web/tools/build-sails.mjs --src <dir with the source tracks>
//
// Reads web/sails/manifest.json (which sails, from which files, who sailed them) and writes,
// with the ends already hidden, exactly what GET /api/sails and GET /api/sails/<id> will return:
//   web/sails/sails.json      list rows (newest first), each with an inline thumbnail SVG
//   web/sails/<id>.json       one replay: trimmed track, maneuvers, stats, wind
// Raw tracks never leave --src; only the trimmed track is written (the hidden start and finish
// survive only as distance and top speed already covered, so the live stats can start from the first fix).
//
// Sources: a window.SAIL .js (docs/sails/data/track-*.js: 2 s fixes with speed, heading, maneuvers,
// wind observations) or one or more GPX files (Open GPX Tracker: position and time only; speed and
// heading are derived over ±3 s, maneuvers are unknown, so tack counts are estimated and marked ≈).
import { readFileSync, writeFileSync, mkdirSync, readdirSync, existsSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { distM, trimEnds, thumbSVG } from '../lib/sailcard.js';
import { listPage, sharePage } from '../lib/pages-template.js';

const HERE = dirname(fileURLToPath(import.meta.url));
const WEB = resolve(HERE, '..');
const KT = 1.94384;

export function parseGPX(xml) {
  const out = [];
  const re = /<trkpt\s+lat="([-\d.]+)"\s+lon="([-\d.]+)"[^>]*>([\s\S]*?)<\/trkpt>/g;
  let m;
  while ((m = re.exec(xml))) {
    const t = /<time>([^<]+)<\/time>/.exec(m[3]);
    if (t) out.push([+m[1], +m[2], Date.parse(t[1]) / 1000]);
  }
  return out;
}

/** Drop each file's first 10 s: the first fixes jump while the GPS settles. */
export const settle = fixes => fixes.filter(p => p[2] - fixes[0][2] >= 10);

const bearing = (a, b) => {
  const dy = b[0] - a[0], dx = (b[1] - a[1]) * Math.cos(a[0] * Math.PI / 180);
  return (Math.atan2(dx, dy) * 180 / Math.PI + 360) % 360;
};

/** Speed (kt) and course (°) at each raw fix, over the fixes within ±half seconds. */
export function derive(raw, half = 3) {
  const res = []; let a = 0, b = 0;
  for (let i = 0; i < raw.length; i++) {
    while (raw[i][2] - raw[a][2] > half) a++;
    while (b + 1 < raw.length && raw[b + 1][2] - raw[i][2] <= half) b++;
    const dt = raw[b][2] - raw[a][2];
    res.push(dt > 0 ? [distM(raw[a], raw[b]) / dt * KT, bearing(raw[a], raw[b])] : [0, i ? res[i - 1][1] : 0]);
  }
  return res;
}

/** On the water: from the first fix whose next 2 min average 2–15 kt to the last fix whose previous 2 min do. */
export function sessionWindow(raw, lo = 2, hi = 15, span = 120) {
  // Ashore: the recording ends at the first 4 s above 12 kt after the first minute (the drive home).
  const dv = derive(raw);
  for (let i = 0, run = -1; i < raw.length; i++) {
    if (dv[i][0] > 12) { if (run < 0) run = i; } else run = -1;
    if (run >= 0 && raw[i][2] - raw[run][2] >= 4 && raw[run][2] - raw[0][2] > 60) { raw = raw.slice(0, run); break; }
  }
  const avg = (i, dir) => {
    let j = i, d = 0;
    while (j + dir >= 0 && j + dir < raw.length && Math.abs(raw[j + dir][2] - raw[i][2]) <= span) { d += distM(raw[j], raw[j + dir]); j += dir; }
    const dt = Math.abs(raw[j][2] - raw[i][2]);
    return dt >= span * 0.75 ? d / dt * KT : 0;
  };
  let s = 0; while (s < raw.length && !(avg(s, 1) >= lo && avg(s, 1) <= hi)) s++;
  let e = raw.length - 1; while (e > s && !(avg(e, -1) >= lo && avg(e, -1) <= hi)) e--;
  return [raw[s][2], raw[e][2]];
}

/**
 * Rough maneuver count for tracks without maneuvers (≈ on the list). websails.py `turns` counts on
 * sample indices, which only works at the watch's 2 s; this one works in seconds so 1 s GPX gives
 * the same answer: course over the `leg` s before a fix vs the `leg` s after it differs by 60–150°,
 * both legs faster than 1.5 kt, 16 s cooldown. On the 5 Dec track (16 tacks + 1 gybe recorded) → 15.
 */
export function estimateTurns(pts, leg = 10, lo = 60, hi = 150, minKt = 1.5, cool = 16) {
  let n = 0, last = -Infinity, a = 0, b = 0;
  for (let i = 0; i < pts.length; i++) {
    while (pts[i][4] - pts[a][4] > leg) a++;
    while (b + 1 < pts.length && pts[b + 1][4] - pts[i][4] <= leg) b++;
    const ta = pts[i][4] - pts[a][4], tb = pts[b][4] - pts[i][4];
    if (ta < leg * 0.8 || tb < leg * 0.8) continue;
    if (distM(pts[a], pts[i]) / ta * KT < minKt || distM(pts[i], pts[b]) / tb * KT < minKt) continue;
    const d = Math.abs(((bearing(pts[i], pts[b]) - bearing(pts[a], pts[i]) + 540) % 360) - 180);
    if (d >= lo && d <= hi && pts[i][4] - last > cool) { n++; last = pts[i][4]; }
  }
  return n;
}

const r = (v, k) => Math.round(v * 10 ** k) / 10 ** k;

/** Full-recording sail from a window.SAIL file. pts: [lat, lon, kt, hdg, t, nm]. */
export function fromSailJS(src) {
  const S = JSON.parse(src.slice(src.indexOf('{'), src.lastIndexOf('}') + 1));
  let nm = 0;
  const pts = S.pts.map((p, i) => {
    if (i) nm += distM(S.pts[i - 1], p) / 1852;
    return [p[0], p[1], p[2], p[3], i * S.step, nm];
  });
  const ws = S.windObs?.map(w => w[2]) ?? [], wg = S.windObs?.map(w => w[3]) ?? [];
  return {
    start: S.start, dur: S.dur, pts, man: S.man.map(m => ({ type: m.type, t: m.t })), max: S.max,
    dist: S.dist, wind: S.windObs?.length ? { dir: S.wind, lo: Math.min(...ws), hi: Math.max(...wg), station: S.windStation } : null,
  };
}

/** Full-recording sail from GPX fixes, cut to the time on the water, thinned to ≥ 2 s. */
export function fromGPX(raw, win) {
  raw.sort((a, b) => a[2] - b[2]);
  const [from, to] = win ? [Date.parse(win[0]) / 1000, Date.parse(win[1]) / 1000] : sessionWindow(raw);
  raw = raw.filter(p => p[2] >= from && p[2] <= to);
  const dv = derive(raw);
  const t0 = raw[0][2];
  const pts = []; let nm = 0, last = -Infinity;
  for (let i = 0; i < raw.length; i++) {
    if (i) nm += distM(raw[i - 1], raw[i]) / 1852;
    if (raw[i][2] - last >= 2 || i === raw.length - 1) {
      pts.push([raw[i][0], raw[i][1], dv[i][0], dv[i][1], raw[i][2] - t0, nm]); last = raw[i][2];
    }
  }
  // Top speed held over three fixes (≥ 4 s): GPX speed is derived from positions, and a single
  // jumpy fix (the first fix of a recording, a multipath blip) must not become the headline number.
  const held = i => Math.min(pts[i][2], pts[Math.max(0, i - 1)][2], pts[Math.min(pts.length - 1, i + 1)][2]);
  let im = 0; pts.forEach((_, i) => { if (held(i) > held(im)) im = i; });
  return {
    start: new Date(t0 * 1000).toISOString().replace('.000', ''), dur: Math.round(raw[raw.length - 1][2] - t0), pts, man: null,
    max: { t: Math.round(pts[im][4]), kt: r(held(im), 1) }, dist: nm, wind: null,
  };
}

/** The shapes text2sail will serve: hide-ends applied here, before anything is written. */
export function publish(meta, full) {
  const all = full.pts;
  const [i0, i1] = trimEnds(all);
  const pts = all.slice(i0, i1 + 1).map(p => [r(p[0], 5), r(p[1], 5), r(p[2], 1), Math.round(p[3]) % 360, Math.round(p[4]), r(p[5], 3)]);
  const topBefore = i0 ? r(Math.max(...all.slice(0, i0).map(p => p[2])), 1) : 0;
  const lat0 = r(all.reduce((s, p) => s + p[0], 0) / all.length, 5);
  const count = type => full.man ? full.man.filter(m => m.type === type).length : null;
  const est = full.man ? null : { tacks: estimateTurns(all) };
  const detail = {
    id: meta.id, user: meta.user, boat: meta.boat, no: meta.no ?? null,
    start: full.start, dur: full.dur, tz: meta.tz, venue: meta.venue, lat0,
    stats: { dist: r(full.dist, 2), top: full.max.kt, mins: Math.round(full.dur / 60), tacks: count('tack'), gybes: count('gybe') },
    est, wind: full.wind, max: full.max, man: full.man, topBefore, pts,
    still: `/sails/${meta.id}/still.png`, video: `/sails/${meta.id}/replay.mp4`,
  };
  const row = {
    id: meta.id, user: meta.user, boat: meta.boat, no: meta.no ?? null, start: full.start, tz: meta.tz, venue: meta.venue,
    at: [r(lat0, 2), r(pts.reduce((s, p) => s + p[1], 0) / pts.length, 2)],
    stats: detail.stats, est, wind: full.wind,
    thumb: thumbSVG(pts, { size: 120, bg: '#0B0E12', lat0 }),
  };
  return { detail, row };
}

function main() {
  const args = process.argv.slice(2);
  const src = args.includes('--src') ? args[args.indexOf('--src') + 1] : null;
  const manifest = JSON.parse(readFileSync(join(WEB, 'sails/manifest.json'), 'utf8'));
  const rows = [];
  for (const meta of manifest.sails) {
    const files = meta.files.map(f => {
      if (f.startsWith('repo:')) return readFileSync(resolve(WEB, '..', f.slice(5)), 'utf8');
      // GPX files keep their tracker names; an upload may have prefixed them, so match the end
      const hit = readdirSync(src ?? '.').find(n => n === f || n.endsWith('-' + f));
      if (!hit) throw new Error(`${meta.id}: ${f} not found in --src ${src}`);
      const p = join(src ?? '.', hit);
      return readFileSync(p, 'utf8');
    });
    const full = meta.files[0].endsWith('.js') ? fromSailJS(files[0]) : fromGPX(files.flatMap(x => settle(parseGPX(x))), meta.window);
    const { detail, row } = publish(meta, full);
    mkdirSync(join(WEB, 'sails', meta.id), { recursive: true });
    const out = join(WEB, 'sails', meta.id, 'sail.json');
    // The shoreline is baked separately (tools/build-shore.mjs, needs the network): keep it.
    if (existsSync(out)) { const prev = JSON.parse(readFileSync(out, 'utf8')); if (prev.shore) detail.shore = prev.shore; }
    writeFileSync(out, JSON.stringify(detail));
    mkdirSync(join(WEB, 'r', meta.id), { recursive: true });
    writeFileSync(join(WEB, 'r', meta.id, 'index.html'), sharePage(detail));
    rows.push(row);
    const s = detail.stats;
    console.log(`${meta.id}  ${full.start}  ${meta.venue.padEnd(18)} ${s.dist.toFixed(2)} nm  top ${s.top} kt  ${s.mins} min  ` +
      `${s.tacks ?? '≈' + est(detail)} tacks  ${detail.pts.length}/${full.pts.length} fixes drawn`);
  }
  rows.sort((a, b) => Date.parse(b.start) - Date.parse(a.start));
  writeFileSync(join(WEB, 'sails/sails.json'), JSON.stringify({ sails: rows }, null, 1));
  mkdirSync(join(WEB, 'replays'), { recursive: true });
  writeFileSync(join(WEB, 'replays/index.html'), listPage(rows, Date.now()));
}
const est = d => d.est?.tacks;

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
