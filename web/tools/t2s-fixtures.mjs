#!/usr/bin/env node
// Writes fixtures/t2s/*.json: the three text2sail public reads (docs/capabilities/t2s-endpoints.md §4.1) as the
// Worker proxy and the web see them, built from the published static sails so the shapes can't drift.
//   node web/tools/t2s-fixtures.mjs           write
//   node web/tools/t2s-fixtures.mjs --check   exit 1 if a file differs (web/test/t2s-fixtures.test.js runs this)
//
// next-sail.json      GET /api/v1/public/next-sail      a sample outing (no person data, by contract)
// replays-list.json   GET /api/v1/public/replays        the two newest rows of web/sails/sails.json, total 2
// replay-7Q2K.json    GET /api/v1/public/replays/7Q2K   web/sails/7Q2K/sail.json with still/video as upstream paths
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '../..');
const OUT = join(ROOT, 'fixtures/t2s');
const read = (p) => JSON.parse(readFileSync(join(ROOT, p), 'utf8'));

// The `?v=` text2sail appends is the render time (epoch s); fixed so the fixture is stable.
export const RENDERED_AT = 1765000000;
export const mediaPath = (id, file) => `/api/v1/public/replays/${id}/${file}?v=${RENDERED_AT}`;

export function fixtures() {
  const rows = read('web/sails/sails.json').sails;
  const newest = [...rows].sort((a, b) => b.start.localeCompare(a.start)).slice(0, 2);
  const detail = read('web/sails/7Q2K/sail.json');
  return {
    'next-sail.json': {
      when: '2026-12-13T22:30:00.000Z', tz: 'America/Los_Angeles', place: 'Boat Haven', spotsOpen: 2,
      windSummary: 'Wind SW 9 g14 kt, flood til 6:40, sunset 7:02.', code: 7,
    },
    'replays-list.json': { replays: newest, total: newest.length },
    'replay-7Q2K.json': { ...detail, source: 'watch', still: mediaPath('7Q2K', 'still.png'), video: mediaPath('7Q2K', 'replay.mp4') },
  };
}

const isMain = process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1];
if (isMain) {
  const check = process.argv.includes('--check');
  let stale = 0;
  mkdirSync(OUT, { recursive: true });
  for (const [name, data] of Object.entries(fixtures())) {
    // The detail carries ~1500 track points: written compact, like web/sails/<id>/sail.json.
    const file = join(OUT, name), text = JSON.stringify(data, null, name.startsWith('replay-') ? 0 : 1) + '\n';
    let old = null;
    try { old = readFileSync(file, 'utf8'); } catch {}
    if (old === text) continue;
    if (check) { console.error(`stale: fixtures/t2s/${name}`); stale++; } else { writeFileSync(file, text); console.log(`wrote fixtures/t2s/${name}`); }
  }
  if (stale) { console.error('run: node web/tools/t2s-fixtures.mjs'); process.exit(1); }
}
