#!/usr/bin/env node
// Sail Replays: the web's replay model exported for the Swift parity tests (docs/capabilities/replays-swift.md §4.2).
//
//   node web/tools/export-frames.mjs           write the fixtures below
//   node web/tools/export-frames.mjs --check   exit 1 if they are out of date (web/test/export-frames.test.js does the same)
//
// Writes into apple/WindCore/Tests/WindCoreTests/Resources/:
//   sail-7Q2K-frames.json  frameAt(sail, t) at t = 0, 3.5, 7, 10.5, 14: drawn segments, boat index and position in
//                          1080 card px, live line, top marker, dots shown, counters, furniture opacity.
//   sail-7Q2K-raw.json     the untrimmed fixes build-sails.mjs built 7Q2K from (docs/sails/data/track-2026-12-05.js,
//                          already in the repo): [lat, lon, kt, heading, t s from start, nm], plus maneuvers, max, wind.
//                          The input for replays-swift 3's SailBuilder (recording path).
//   sail-7Q2K.gpx          the same fixes as GPX (position and time only), what a tracker app would export.
//   sail-7Q2K-gpx.json     what build-sails.mjs publishes from that GPX (settle, session window, derived speed,
//                          hide-ends, ≈ tacks): the expected output of SailBuilder's GPX path.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { frameAt, geometry } from '../lib/sailcard.js';
import { fromGPX, fromSailJS, parseGPX, publish, settle } from './build-sails.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '../..');
const OUT = join(ROOT, 'apple/WindCore/Tests/WindCoreTests/Resources');
export const TIMES = [0, 3.5, 7, 10.5, 14];

/** The parity frames for one sail (`sail.json` detail). */
export function frames(sail) {
  const xy = geometry(sail).xy;
  return {
    id: sail.id,
    times: TIMES.map(t => {
      const F = frameAt(sail, t);
      return {
        t, drawn: F.drawn, furniture: F.furn, live: F.live, top: F.top, dots: F.dots, values: F.stats,
        boat: F.boat ? { i: F.boat.i, x: xy[F.boat.i][0], y: xy[F.boat.i][1], heading: F.boat.heading } : null,
      };
    }),
  };
}

/** 7Q2K's raw fixes, as build-sails.mjs reads them before hide-ends. */
export function raw() {
  const full = fromSailJS(readFileSync(join(ROOT, 'docs/sails/data/track-2026-12-05.js'), 'utf8'));
  return { id: '7Q2K', source: 'docs/sails/data/track-2026-12-05.js', ...full };
}

/** The raw fixes as a GPX 1.1 track: what a tracker app exports (no speed, heading or maneuvers). */
export function gpx(r = raw()) {
  const t0 = Date.parse(r.start);
  const iso = s => new Date(t0 + s * 1000).toISOString().replace('.000', '');
  const pts = r.pts.map(p => `   <trkpt lat="${p[0]}" lon="${p[1]}"><time>${iso(p[4])}</time></trkpt>`).join('\n');
  return `<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="wind-watch export-frames" xmlns="http://www.topografix.com/GPX/1/1">\n <trk>\n  <name>${r.id}</name>\n  <trkseg>\n${pts}\n  </trkseg>\n </trk>\n</gpx>\n`;
}

/** build-sails.mjs's publish of that GPX, with 7Q2K's manifest row. */
export function gpxBuild(xml) {
  const manifest = JSON.parse(readFileSync(join(ROOT, 'web/sails/manifest.json'), 'utf8'));
  const meta = manifest.sails.find(s => s.id === '7Q2K');
  const { detail } = publish(meta, fromGPX(settle(parseGPX(xml))));
  delete detail.still; delete detail.video;
  return detail;
}

export function outputs() {
  const sail = JSON.parse(readFileSync(join(ROOT, 'web/sails/7Q2K/sail.json'), 'utf8'));
  const xml = gpx();
  return {
    'sail-7Q2K-frames.json': JSON.stringify(frames(sail), null, 1) + '\n',
    'sail-7Q2K-raw.json': JSON.stringify(raw()) + '\n',
    'sail-7Q2K.gpx': xml,
    'sail-7Q2K-gpx.json': JSON.stringify(gpxBuild(xml)) + '\n',
  };
}

function main() {
  const check = process.argv.includes('--check');
  let stale = 0;
  for (const [name, body] of Object.entries(outputs())) {
    const path = join(OUT, name);
    let cur = '';
    try { cur = readFileSync(path, 'utf8'); } catch { /* missing */ }
    if (cur === body) continue;
    if (check) { console.error(`stale: ${path}`); stale++; } else { writeFileSync(path, body); console.log(`wrote ${path}`); }
  }
  if (stale) process.exit(1);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
