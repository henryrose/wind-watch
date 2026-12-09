// node --test — Sail Replays card (docs/design/sail-replays/HANDOFF.md §1, §2, §6)
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  speedColor, trimEnds, compass, distM, cardSVG, frameAt, tiles, headerLine, windLine, clock, maneuvers,
  thumbSVG, DUR, T0, T1, W, geometry, shoreSVG, shoreBounds, SHORE_BAND,
} from '../lib/sailcard.js';
import { selectRows, movesLine, pageTitle, kmBetween, BAY } from '../lib/pages.js';
import { publish, estimateTurns, derive, sessionWindow } from '../tools/build-sails.mjs';
import { clipRing, clipLine, simplify, bakeShore } from '../tools/build-shore.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const repo = join(here, '..', '..');
const src = readFileSync(join(repo, 'docs/sails/data/track-2026-12-05.js'), 'utf8');
const SAIL = JSON.parse(src.slice(src.indexOf('{'), src.lastIndexOf('}') + 1));
const dec5 = JSON.parse(readFileSync(join(here, '..', 'sails/7Q2K/sail.json'), 'utf8'));
const { sails: rows } = JSON.parse(readFileSync(join(here, '..', 'sails/sails.json'), 'utf8'));

test('speed ramp: stops, interpolation, clamp', () => {
  assert.equal(speedColor(0), '#4fa3d8');
  assert.equal(speedColor(9), '#f59a2b');
  assert.equal(speedColor(14), '#f59a2b');      // above 9 stays amber
  assert.equal(speedColor(-1), '#4fa3d8');
  assert.equal(speedColor(4.5), '#8dd44a');     // middle stop
  assert.equal(speedColor(1.125), '#47b3bc');   // halfway between stop 0 and 1
});

test('compass: 16 points', () => {
  assert.equal(compass(110), 'ESE');
  assert.equal(compass(0), 'N');
  assert.equal(compass(359), 'N');
  assert.equal(compass(348.75), 'N');
  assert.equal(compass(348.7), 'NNW');
  assert.equal(compass(225), 'SW');
});

test('hide ends: 100 m from first and last fix; first tack on 5 Dec stays visible', () => {
  const [i0, i1] = trimEnds(SAIL.pts);
  assert.ok(distM(SAIL.pts[0], SAIL.pts[i0]) >= 100);
  assert.ok(distM(SAIL.pts[0], SAIL.pts[i0 - 1]) < 100);
  assert.ok(distM(SAIL.pts.at(-1), SAIL.pts[i1]) >= 100);
  assert.ok(distM(SAIL.pts.at(-1), SAIL.pts[i1 + 1]) < 100);
  const firstTack = SAIL.man.find(m => m.type === 'tack');
  assert.ok(Math.floor(firstTack.t / SAIL.step) > i0, 'first tack drawn');
});

test('5 Dec published: stats from the whole recording, track trimmed', () => {
  assert.deepEqual(dec5.stats, { dist: 5.04, top: 8.7, mins: 53, tacks: 16, gybes: 1 });
  assert.deepEqual(dec5.wind, { dir: 110, lo: 14, hi: 23, station: 'KWAPORTT71' });
  const [i0, i1] = trimEnds(SAIL.pts);
  assert.equal(dec5.pts.length, i1 - i0 + 1);
  assert.equal(dec5.pts[0][4], i0 * SAIL.step);
  assert.ok(dec5.pts[0][5] > 0, 'cumulative distance starts from the first fix, not the first drawn one');
});

test('published track never contains a fix within 100 m of the recording ends', () => {
  for (const id of readdirSync(join(here, '..', 'sails')).filter(n => /^[0-9A-Z]{4}$/.test(n))) {
    const s = JSON.parse(readFileSync(join(here, '..', 'sails', id, 'sail.json'), 'utf8'));
    assert.ok(s.pts.length > 100, id);
    assert.ok(s.topBefore >= 0, id);
  }
  const full = { start: '2026-01-01T00:00:00Z', dur: 100, man: null, max: { t: 0, kt: 1 }, dist: 1, wind: null,
    pts: Array.from({ length: 50 }, (_, i) => [48 + i * 0.0002, -122, 4, 0, i * 2, 0]) };
  const { detail } = publish({ id: 'TEST', user: 'u', boat: 'b', tz: 'UTC', venue: 'v' }, full);
  for (const p of detail.pts) {
    assert.ok(distM(full.pts[0], p) >= 100);
    assert.ok(distM(full.pts.at(-1), p) >= 100);
  }
});

test('words: header, wind, clock in the sail time zone', () => {
  assert.equal(headerLine(dec5), 'Sat 5 Dec 2026 · 11:04 am · Port Townsend Bay');
  assert.equal(windLine(dec5.wind), 'wind ESE 14–23 kt');
  assert.equal(windLine(null), '');
  assert.equal(clock(dec5.start, dec5.tz, dec5.dur), '11:57 am');
  assert.equal(pageTitle(dec5), 'henry · ILCA 7 · Sat 5 Dec — Wind Watch');
});

test('still card: identity, five tiles, 16 tack dots + 1 gybe, wind line, no URL', () => {
  const svg = cardSVG(dec5);
  assert.match(svg, /henry<tspan[^>]*dx="18">ILCA 7<\/tspan><tspan[^>]*dx="10">· 212946<\/tspan>/);
  assert.equal((svg.match(/r="8" fill="#FFFFFF"/g) || []).length, 16);
  assert.equal((svg.match(/r="8" fill="#EC5A2A"/g) || []).length, 1);
  for (const id of ['v-dist">5.0', 'v-top">8.7', 'v-time">53', 'v-tacks">16', 'v-gybes">1']) assert.ok(svg.includes(id), id);
  assert.ok(svg.includes('wind ESE 14–23 kt'));
  assert.ok(svg.includes('0–9 kt · 11:04 → 11:57'));
  assert.ok(svg.includes('8.7<tspan'));
  assert.doesNotMatch(svg, /wind\.watch|https?:\/\/(?!www\.w3\.org)/);
});

test('identity: sail number only when set; no maneuvers → three tiles, no dots; no wind → no wind line', () => {
  const s = { ...dec5, no: null, man: null, wind: null, stats: { ...dec5.stats, tacks: null, gybes: null } };
  const svg = cardSVG(s);
  assert.doesNotMatch(svg, /· 212946/);
  assert.deepEqual(tiles(s).map(t => t[0]), ['dist', 'top', 'time']);
  assert.doesNotMatch(svg, /TACKS|GYBES|r="8" fill/);
  assert.doesNotMatch(svg, /wind [A-Z]/);
});

test('replay timing: 0.6 s in, 11 s linear, lands on the totals, holds to 14 s', () => {
  const f0 = frameAt(dec5, 0.3);
  assert.equal(f0.drawn, 0); assert.equal(f0.live, null); assert.equal(f0.stats.dist, '0.0');
  assert.ok(Math.abs(f0.furn - 0.6) < 1e-9);
  // the reference MP4 at 0.7 s: 11:06 am · 1.5 kt, 0.1 nm, 4.6 kt, 2 min, 1 tack
  const f1 = frameAt(dec5, 0.7);
  assert.equal(f1.live, '11:06 am · 1.5 kt');
  assert.deepEqual(f1.stats, { dist: '0.1', top: '4.6', time: '2', tacks: '1', gybes: '0' });
  // … at 6 s: 11:30 am · 5.6 kt, 2.6 nm, 8.7 kt, 26 min, 8 tacks
  const f6 = frameAt(dec5, 6);
  assert.equal(f6.live, '11:30 am · 5.6 kt');
  assert.deepEqual(f6.stats, { dist: '2.6', top: '8.7', time: '26', tacks: '8', gybes: '0' });
  assert.ok(f6.top);
  const end = frameAt(dec5, T1);
  assert.equal(end.playing, false); assert.equal(end.boat, null);
  assert.equal(end.drawn, dec5.pts.length - 1);
  assert.deepEqual(end.stats, { dist: '5.0', top: '8.7', time: '53', tacks: '16', gybes: '1' });
  assert.deepEqual(frameAt(dec5, DUR), end);
  assert.ok(T1 - T0 === 11);
});

test('replay: counters step on the frame the dot pops, never ahead of it', () => {
  const man = maneuvers(dec5);
  for (let a = T0; a < T1; a += 1 / 30) {
    const F = frameAt(dec5, a);
    const on = F.dots.filter(Boolean).length;
    assert.equal(Number(F.stats.tacks) + Number(F.stats.gybes), on);
  }
  assert.equal(man.length, 17);
});

test('thumbnail: speed colours, inline, small', () => {
  const t = thumbSVG(dec5.pts, { lat0: dec5.lat0 });
  assert.ok(t.startsWith('<svg width="120"'));
  assert.ok(t.length < 12000, `thumb ${t.length} bytes`);
  assert.doesNotMatch(t, /<circle/);
});

test('list: 30-day window, Port Townsend filter, ≈ on estimated counts', () => {
  const now = Date.parse('2026-12-09T12:00:00Z');
  const sel = selectRows(rows, { now });
  assert.deepEqual(sel.shown.map(r => r.id), ['7Q2K']);
  assert.equal(sel.more, rows.length - 1);
  const all = selectRows(rows, { now, pages: 2 });
  assert.equal(all.shown.length, rows.length);
  assert.ok(all.shown.every((r, i) => i === 0 || Date.parse(all.shown[i - 1].start) >= Date.parse(r.start)));
  const local = selectRows(rows, { now, pages: 2, local: true });
  assert.ok(local.shown.every(r => kmBetween(r.at, BAY) <= 25));
  assert.ok(!local.shown.some(r => r.venue === 'Shilshole Bay'));
  assert.equal(movesLine(rows.find(r => r.id === '7Q2K')), '16 tacks · 1 gybe · wind ESE 14–23 kt');
  const est = rows.find(r => r.est);
  assert.match(movesLine(est), /^\d+ tacks <span class="est"[^>]*>≈<\/span>$/);
});

test('GPX derivation: speed over ±3 s, session window, turn estimate calibrated on 5 Dec', () => {
  const fixes = Array.from({ length: 200 }, (_, i) => [48 + i * 2.5e-5 * 1, -122.7, i]); // ~2.78 m/s ≈ 5.4 kt
  const d = derive(fixes);
  assert.ok(Math.abs(d[100][0] - 5.41) < 0.05, String(d[100][0]));
  assert.ok(Math.abs(d[100][1] - 0) < 1e-6);
  const [a, b] = sessionWindow(fixes);
  assert.equal(a, 0); assert.ok(b >= 190);
  const pts = SAIL.pts.map((p, i) => [p[0], p[1], p[2], p[3], i * SAIL.step]);
  assert.ok(Math.abs(estimateTurns(pts) - 17) <= 3);
});

test('shore: drawn under the track, fades at the band edges, absent when the sail has none', () => {
  assert.ok(dec5.shore?.land.length && dec5.shore.coast.length, '7Q2K carries a baked shore');
  assert.ok(JSON.stringify(dec5.shore).length < 8000, 'shore stays small');
  const svg = cardSVG(dec5);
  const i = svg.indexOf('id="shore"');
  assert.ok(i > 0 && i < svg.indexOf('id="furn"') && i < svg.indexOf('id="halo"'), 'land sits under furniture and track');
  assert.match(svg, /<mask id="shf7Q2K"/);
  assert.match(svg, /fill="#171C23" fill-rule="nonzero"/); // chart cells overlap: even–odd would punch holes
  assert.doesNotMatch(cardSVG({ ...dec5, shore: undefined }), /id="shore"/);
  assert.equal(shoreSVG({ land: [], coast: [] }, geometry(dec5)), '');
});

test('shore: projection round-trips, bounds cover the band, bake clips and simplifies', () => {
  const geo = geometry(dec5);
  const [x, y] = geo.at(48.1066, -122.768), [la, lo] = geo.inv(x, y);
  assert.ok(Math.abs(la - 48.1066) < 1e-9 && Math.abs(lo + 122.768) < 1e-9);
  const [s, w, n, e] = shoreBounds(geo);
  assert.ok(s < n && w < e);
  for (const p of dec5.pts) assert.ok(p[0] > s && p[0] < n && p[1] > w && p[1] < e);
  assert.deepEqual(clipRing([[-10, -10], [10, -10], [10, 10], [-10, 10]], [0, 0, 5, 5]).length, 4);
  assert.deepEqual(clipRing([[20, 20], [30, 20], [30, 30]], [0, 0, 5, 5]), []);
  assert.deepEqual(clipLine([[-9, 1], [-5, 1], [1, 1], [9, 1], [20, 1]], [0, 0, 5, 5]), [[[-5, 1], [1, 1], [9, 1]]]);
  assert.equal(simplify([[0, 0], [5, 0.5], [10, 0], [5, 8], [0, 0]], 1).length, 4); // closed ring keeps its far point
  // A square of land well outside the band is dropped; one straddling the band edge is cut to it.
  const far = { geometry: { type: 'Polygon', coordinates: [[[-122.0, 47.0], [-121.9, 47.0], [-121.9, 47.1], [-122.0, 47.0]]] } };
  const big = { geometry: { type: 'Polygon', coordinates: [[[w - 1, s - 1], [e + 1, s - 1], [e + 1, n + 1], [w - 1, n + 1], [w - 1, s - 1]]] } };
  const baked = bakeShore(dec5, [far, big], []);
  assert.equal(baked.land.length, 1);
  for (const [lat, lon] of baked.land[0]) {
    const [px, py] = geo.at(lat, lon);
    assert.ok(px >= -9 && px <= W + 9 && py >= SHORE_BAND.y - 9 && py <= SHORE_BAND.y + SHORE_BAND.h + 9, `${px},${py}`);
  }
});
