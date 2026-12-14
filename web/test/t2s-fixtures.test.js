// node --test — fixtures/t2s/: text2sail's three public bodies (docs/capabilities/t2s-endpoints.md §4.1, slice 4).
// The server proxy tests and these web tests read the same files; web/tools/t2s-fixtures.mjs builds them from the
// static sails so the shapes can't drift.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadRows, loadDetail } from '../lib/sails-source.js';

const WEB = join(dirname(fileURLToPath(import.meta.url)), '..');
const read = p => JSON.parse(readFileSync(join(WEB, p), 'utf8'));
const NEXT = read('../fixtures/t2s/next-sail.json');
const LIST = read('../fixtures/t2s/replays-list.json');
const DETAIL = read('../fixtures/t2s/replay-7Q2K.json');
const staticRows = read('sails/sails.json').sails;
const static7 = read('sails/7Q2K/sail.json');

/** The detail as the Worker serves it: media paths rewritten onto wind.watch (server/src/t2s.ts rewriteMedia). */
const proxied = { ...DETAIL,
  still: DETAIL.still.replace('/api/v1/public/replays/', 'https://wind.watch/v1/replays/'),
  video: DETAIL.video.replace('/api/v1/public/replays/', 'https://wind.watch/v1/replays/') };

const json = (status, body) => new Response(body === undefined ? null : JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
function stub(apiAnswer) {
  return async url => {
    if (url.includes('/v1/replays/')) return json(200, proxied);
    if (url.includes('/v1/replays')) return json(200, apiAnswer);
    if (url.endsWith('sails/sails.json')) return json(200, { sails: staticRows });
    if (url.endsWith('sails/7Q2K/sail.json')) return json(200, static7);
    return json(404, { error: 'not_found' });
  };
}

test('the fixtures are what the tool writes from the static sails', () => {
  const r = spawnSync(process.execPath, [join(WEB, 'tools/t2s-fixtures.mjs'), '--check'], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stderr);
});

test('next-sail carries exactly the contract fields and no person data', () => {
  assert.deepEqual(Object.keys(NEXT).sort(), ['code', 'place', 'spotsOpen', 'tz', 'when', 'windSummary']);
  assert.ok(!Number.isNaN(Date.parse(NEXT.when)));
  assert.doesNotMatch(JSON.stringify(NEXT), /\+1\d{10}|organi[sz]er|roster|notes/i);
});

test('the list rows and the detail have the static shapes', () => {
  assert.equal(LIST.total, LIST.replays.length);
  for (const row of LIST.replays) {
    assert.deepEqual(row, staticRows.find(r => r.id === row.id)); // rows are copies of sails.json rows
  }
  // The API detail is the static one plus `source` (replays-share §4.5: the provenance word).
  assert.deepEqual(Object.keys(DETAIL).sort(), [...Object.keys(static7), 'source'].sort());
  const { source, ...rest } = DETAIL;
  assert.equal(source, 'watch');
  assert.deepEqual({ ...rest, still: static7.still, video: static7.video }, static7);
  assert.match(DETAIL.still, /^\/api\/v1\/public\/replays\/7Q2K\/still\.png\?v=\d+$/);
  assert.match(DETAIL.video, /^\/api\/v1\/public\/replays\/7Q2K\/replay\.mp4\?v=\d+$/);
});

test('the web list over the fixture: API source, every static sail once, newest first', async () => {
  const { rows, source } = await loadRows({ apiBase: '', root: '../', fetch: stub(LIST) });
  assert.equal(source, 'api');
  assert.deepEqual(rows.map(r => r.id).sort(), staticRows.map(r => r.id).sort()); // the fixture's ids are static ones
  assert.deepEqual(rows.map(r => r.start), [...rows.map(r => r.start)].sort((a, b) => Date.parse(b) - Date.parse(a)));
});

test('the web detail over the proxied fixture keeps the absolute media URLs', async () => {
  const { detail, source } = await loadDetail({ apiBase: '', root: '../../', id: '7Q2K', fetch: stub(LIST) });
  assert.equal(source, 'api');
  assert.equal(detail.still, 'https://wind.watch/v1/replays/7Q2K/still.png?v=1765000000');
  assert.equal(detail.pts.length, static7.pts.length);
});
