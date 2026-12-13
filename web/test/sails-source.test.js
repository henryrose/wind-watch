// node --test — where Sail Replays data comes from (docs/capabilities/t2s-endpoints.md §4.3): the text2sail
// proxy first, the static files as the fallback.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadRows, loadDetail, mergeRows, sailsBase } from '../lib/sails-source.js';

const WEB = join(dirname(fileURLToPath(import.meta.url)), '..');
const staticRows = JSON.parse(readFileSync(join(WEB, 'sails/sails.json'), 'utf8')).sails;
const detail7 = JSON.parse(readFileSync(join(WEB, 'sails/7Q2K/sail.json'), 'utf8'));
const apiRow = { ...staticRows[0], id: 'T3ST', user: 'robin', start: '2026-12-11T21:10:00Z' };

const respond = (status, body) => new Response(body === undefined ? null : JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
/** A fetch whose API answer is `api` (a status, a body, or 'throw'); the static files always answer. */
function stub(api) {
  const calls = [];
  const fetch = async url => {
    calls.push(url);
    if (url.includes('/v1/')) {
      if (api === 'throw') throw new TypeError('network');
      if (typeof api === 'number') return respond(api, api === 204 ? undefined : { error: 'x' });
      return respond(200, typeof api === 'function' ? api(url) : api);
    }
    if (url.endsWith('sails/sails.json')) return respond(200, { sails: staticRows });
    const m = /sails\/([A-Z0-9]+)\/sail\.json$/.exec(url);
    if (m && m[1] === '7Q2K') return respond(200, detail7);
    return respond(404, { error: 'not_found' });
  };
  return { fetch, calls };
}

test('API with rows: API rows first, the static sails after, newest first, no duplicates', async () => {
  const dup = { ...staticRows.find(r => r.id === '7Q2K'), user: 'from-api' };
  const { fetch, calls } = stub({ replays: [apiRow, dup], total: 2 });
  const { rows, source } = await loadRows({ apiBase: '', root: '../', fetch });
  assert.equal(source, 'api');
  assert.equal(calls[0], '/v1/replays?limit=50');
  assert.equal(rows.length, staticRows.length + 1);
  assert.equal(rows[0].id, 'T3ST');
  assert.equal(rows.find(r => r.id === '7Q2K').user, 'from-api'); // the API's copy wins
  assert.deepEqual(rows.map(r => r.start), [...rows.map(r => r.start)].sort((a, b) => Date.parse(b) - Date.parse(a)));
});

for (const [name, api] of [['API empty', { replays: [], total: 0 }], ['API 500', 500], ['API 503 (proxy, no copy)', 503], ['API throws', 'throw'], ['API 204', 204]]) {
  test(`${name}: the static list`, async () => {
    const { fetch } = stub(api);
    const { rows, source } = await loadRows({ apiBase: '', root: '../', fetch });
    assert.equal(source, 'static');
    assert.deepEqual(rows, staticRows);
  });
}

test('apiBase null never asks the API', async () => {
  const { fetch, calls } = stub({ replays: [apiRow], total: 1 });
  const { source } = await loadRows({ apiBase: null, root: '../', fetch });
  assert.equal(source, 'static');
  assert.ok(calls.every(u => !u.includes('/v1/')));
});

test('detail: the API copy, else the static sail.json, else it throws', async () => {
  const api = { ...detail7, id: 'T3ST', still: null };
  let r = await loadDetail({ apiBase: 'https://wind.watch', root: '../../', id: 'T3ST', fetch: stub(api).fetch });
  assert.equal(r.source, 'api');
  assert.equal(r.detail.id, 'T3ST');
  const miss = stub(404);
  r = await loadDetail({ apiBase: '', root: '../../', id: '7Q2K', fetch: miss.fetch });
  assert.equal(r.source, 'static');
  assert.deepEqual(miss.calls, ['/v1/replays/7Q2K', '../../sails/7Q2K/sail.json']);
  await assert.rejects(loadDetail({ apiBase: null, root: '../../', id: 'NOPE', fetch: stub(404).fetch }));
});

test('sailsBase: config, ?sails=static and fixture mode', () => {
  assert.equal(sailsBase({ sailsBase: '' }, ''), '');
  assert.equal(sailsBase(undefined, ''), '');
  assert.equal(sailsBase({ sailsBase: 'https://wind.watch/' }, ''), 'https://wind.watch');
  assert.equal(sailsBase({ sailsBase: null }, ''), null);
  assert.equal(sailsBase({ sailsBase: '' }, '?sails=static'), null);
  assert.equal(sailsBase({ sailsBase: '' }, '?fixture=1'), null);
});

test('mergeRows keeps the first copy of each id', () => {
  assert.deepEqual(mergeRows([{ id: 'A', v: 1 }, { id: 'B' }], [{ id: 'A', v: 2 }, { id: 'C' }, null]).map(r => r.v ?? r.id), [1, 'B', 'C']);
});
