#!/usr/bin/env node
// Sail Replays — bake the shoreline behind each card (land + coastline), once per sail.
//
//   node web/tools/build-shore.mjs [id …]      (after build-sails.mjs; hits NOAA once per sail)
//
// Source: NOAA ENC Direct (encdirect.noaa.gov), US Government work, public domain, so the drawing
// is ours to put on a shared image with no attribution on it (HANDOFF §1; OSM data would need
// "© OpenStreetMap contributors" on the image). Harbour-scale charts first, approach-scale when the
// harbour charts have nothing there. US waters only: elsewhere the card simply has no shore.
//
// For each web/sails/<id>/sail.json: the area the track band shows (sailcard.shoreBounds), land
// polygons clipped to it (neighbouring chart cells overlap, so land is filled nonzero, never even–odd), coastline and shoreline constructions (breakwaters, piers) kept where
// they touch it, all simplified to ~2 px at card scale and rounded to 5 decimals, written back as
// `shore`. build-sails.mjs keeps an existing `shore` when it rewrites a sail.
import { readFileSync, writeFileSync, readdirSync, existsSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { geometry, shoreBounds } from '../lib/sailcard.js';

const WEB = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const ENC = 'https://encdirect.noaa.gov/arcgis/rest/services/encdirect';
// [service, land area, coastline, shoreline construction] layer ids
const SCALES = [['enc_harbour', 233, 84, 85], ['enc_approach', 238, 88, 89]];
const TOL_PX = 2;

async function query(service, layer, [s, w, n, e]) {
  const q = new URLSearchParams({
    geometry: `${w},${s},${e},${n}`, geometryType: 'esriGeometryEnvelope', inSR: '4326', outSR: '4326',
    spatialRel: 'esriSpatialRelIntersects', outFields: '*', f: 'geojson',
  });
  for (let attempt = 1; ; attempt++) { // the service fails the odd query under load: retry a few times
    const res = await fetch(`${ENC}/${service}/MapServer/${layer}/query?${q}`);
    const j = res.ok ? await res.json() : { error: { message: `HTTP ${res.status}` } };
    if (!j.error) return j.features ?? [];
    if (attempt === 4) throw new Error(`${service}/${layer}: ${j.error.message}`);
    await new Promise(r => setTimeout(r, 1000 * attempt));
  }
}

/** Rings (land) and lines (coast) as [lon, lat] arrays from GeoJSON features. */
const ringsOf = fs => fs.flatMap(f => !f.geometry ? [] : f.geometry.type === 'Polygon' ? f.geometry.coordinates : f.geometry.type === 'MultiPolygon' ? f.geometry.coordinates.flat() : []);
const linesOf = fs => fs.flatMap(f => !f.geometry ? [] : f.geometry.type === 'LineString' ? [f.geometry.coordinates] : f.geometry.type === 'MultiLineString' ? f.geometry.coordinates : f.geometry.type === 'Polygon' ? f.geometry.coordinates : []);

/** Sutherland–Hodgman against an axis-aligned box, on [x, y]. */
export function clipRing(ring, [x0, y0, x1, y1]) {
  const edges = [[p => p[0] >= x0, (a, b) => cut(a, b, 0, x0)], [p => p[0] <= x1, (a, b) => cut(a, b, 0, x1)],
    [p => p[1] >= y0, (a, b) => cut(a, b, 1, y0)], [p => p[1] <= y1, (a, b) => cut(a, b, 1, y1)]];
  let out = ring;
  for (const [ins, x] of edges) {
    const inp = out; out = [];
    for (let i = 0; i < inp.length; i++) {
      const a = inp[(i + inp.length - 1) % inp.length], b = inp[i];
      if (ins(b)) { if (!ins(a)) out.push(x(a, b)); out.push(b); } else if (ins(a)) out.push(x(a, b));
    }
    if (!out.length) return [];
  }
  return out;
}
function cut(a, b, k, v) { const t = (v - a[k]) / (b[k] - a[k]); return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]; }

/** Lines cut to the box, keeping one point beyond each crossing so the stroke reaches the edge. */
export function clipLine(line, [x0, y0, x1, y1]) {
  const ins = p => p[0] >= x0 && p[0] <= x1 && p[1] >= y0 && p[1] <= y1;
  const out = []; let cur = null;
  for (let i = 0; i < line.length; i++) {
    const near = ins(line[i]) || (i > 0 && ins(line[i - 1])) || (i + 1 < line.length && ins(line[i + 1]));
    if (near) (cur ??= []).push(line[i]); else if (cur) { out.push(cur); cur = null; }
  }
  if (cur) out.push(cur);
  return out.filter(l => l.length > 1);
}

/** Douglas–Peucker on [x, y]; closed rings are measured to the start point when the chord is zero. */
export function simplify(pts, tol) {
  if (pts.length < 3) return pts;
  const keep = new Uint8Array(pts.length); keep[0] = keep[pts.length - 1] = 1;
  const st = [[0, pts.length - 1]];
  while (st.length) {
    const [a, b] = st.pop(); let md = 0, mi = -1;
    const [x1, y1] = pts[a], [x2, y2] = pts[b], L = Math.hypot(x2 - x1, y2 - y1);
    for (let i = a + 1; i < b; i++) {
      const d = L ? Math.abs((x2 - x1) * (y1 - pts[i][1]) - (x1 - pts[i][0]) * (y2 - y1)) / L : Math.hypot(pts[i][0] - x1, pts[i][1] - y1);
      if (d > md) { md = d; mi = i; }
    }
    if (md > tol) { keep[mi] = 1; st.push([a, mi], [mi, b]); }
  }
  return pts.filter((_, i) => keep[i]);
}

/** Raw ENC features → the `shore` a sail carries, clipped and simplified in card px. */
export function bakeShore(sail, landF, coastF) {
  const geo = geometry(sail);
  const { at, inv } = geo;
  const box = [-8, 202, 1088, 848]; // SHORE_BAND plus a few px, so the fade covers the cut
  const r5 = v => Math.round(v * 1e5) / 1e5;
  const back = l => l.map(([x, y]) => inv(x, y).map(r5));
  const toPx = l => l.map(([lon, lat]) => at(lat, lon));
  const land = ringsOf(landF).map(r => simplify(clipRing(toPx(r), box), TOL_PX)).filter(r => r.length >= 3).map(back);
  const coast = linesOf(coastF).flatMap(l => clipLine(toPx(l), box)).map(l => simplify(l, TOL_PX)).filter(l => l.length > 1).map(back);
  return { src: 'NOAA ENC', land, coast };
}

async function shoreFor(sail) {
  const [s, w, n, e] = shoreBounds(geometry(sail));
  const m = 0.002; // a little beyond the band: features that start just outside still reach in
  const bb = [s - m, w - m, n + m, e + m];
  for (const [svc, landL, coastL, conL] of SCALES) {
    const land = await query(svc, landL, bb), coast = await query(svc, coastL, bb), con = await query(svc, conL, bb);
    if (land.length || coast.length) return { scale: svc, shore: bakeShore(sail, land, [...coast, ...con]) };
  }
  return { scale: null, shore: null };
}

async function main() {
  const only = process.argv.slice(2);
  const ids = readdirSync(join(WEB, 'sails')).filter(d => existsSync(join(WEB, 'sails', d, 'sail.json')) && (!only.length || only.includes(d)));
  for (const id of ids) {
    const p = join(WEB, 'sails', id, 'sail.json');
    const sail = JSON.parse(readFileSync(p, 'utf8'));
    const { scale, shore } = await shoreFor(sail);
    if (shore) sail.shore = shore; else delete sail.shore;
    writeFileSync(p, JSON.stringify(sail));
    const kb = shore ? (JSON.stringify(shore).length / 1024).toFixed(1) : '0';
    console.log(`${id}  ${sail.venue.padEnd(18)} ${scale ?? 'no chart coverage'}  ${shore?.land.length ?? 0} land rings, ${shore?.coast.length ?? 0} coast lines, ${kb} KB`);
  }
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) await main();
