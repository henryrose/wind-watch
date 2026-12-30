// node --test — the Pages worker (web/_worker.js/): canonical host, dynamic /r/<id> and /replays/ from the text2sail
// proxy, static pages untouched (docs/capabilities/t2s-endpoints.md §4.3).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, mkdtempSync, existsSync, cpSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { handle, DEFAULT_SAILS_API } from '../_worker.js/routes.js';
import { workerDist, workerLibs } from '../tools/worker-dist.mjs';
import { versionJS } from '../tools/version-assets.mjs';

const WEB = join(dirname(fileURLToPath(import.meta.url)), '..');
const detail7 = JSON.parse(readFileSync(join(WEB, 'sails/7Q2K/sail.json'), 'utf8'));
const staticRows = JSON.parse(readFileSync(join(WEB, 'sails/sails.json'), 'utf8')).sails;
const dynamic = { ...detail7, id: 'T3ST', user: 'robin', boat: 'Melges 15', no: '88', start: '2026-12-11T21:10:00Z',
  still: 'https://wind.watch/v1/replays/T3ST/still.png?v=1765570000', video: null };
const apiRow = { ...staticRows[0], id: 'T3ST', user: 'robin', start: dynamic.start };

/** env.ASSETS like Pages: files from web/, and 404.html (status 404) for anything missing. */
const ASSETS = {
  calls: [],
  async fetch(req) {
    const u = new URL(req.url ?? req);
    this.calls.push(u.pathname);
    let path = u.pathname.endsWith('/') ? u.pathname + 'index.html' : u.pathname;
    if (!path.includes('.') && existsSync(join(WEB, path, 'index.html'))) return new Response(null, { status: 308, headers: { Location: u.pathname + '/' } });
    const file = join(WEB, path);
    const type = path.endsWith('.json') ? 'application/json' : 'text/html; charset=utf-8';
    if (existsSync(file)) return new Response(readFileSync(file), { headers: { 'Content-Type': type } });
    return new Response(readFileSync(join(WEB, '404.html')), { status: 404, headers: { 'Content-Type': 'text/html; charset=utf-8' } });
  },
};
function api(routes) {
  const calls = [];
  const fetch = async url => {
    calls.push(url);
    const hit = routes[new URL(url).pathname + new URL(url).search];
    if (hit === 'throw') throw new TypeError('network');
    return hit ? new Response(JSON.stringify(hit), { headers: { 'content-type': 'application/json' } }) : new Response('{"error":"not_found"}', { status: 404 });
  };
  return { fetch, calls, now: () => Date.parse('2026-12-12T20:00:00Z') };
}
const req = (path, init) => new Request(`https://wind.watch${path}`, init);
const env = { ASSETS };

test('old hosts 301 to wind.watch with path and query', async () => {
  for (const host of ['windwatch.wilder-roses.com', 'www.wind.watch']) {
    const res = await handle(new Request(`https://${host}/ios?x=1`), env, api({}));
    assert.equal(res.status, 301);
    assert.equal(res.headers.get('Location'), 'https://wind.watch/ios?x=1');
  }
});

test('a static sail is served as deployed, without asking the API', async () => {
  const deps = api({ '/v1/replays/7Q2K': dynamic });
  const res = await handle(req('/r/7Q2K/'), env, deps);
  assert.equal(await res.text(), readFileSync(join(WEB, 'r/7Q2K/index.html'), 'utf8'));
  assert.deepEqual(deps.calls, []);
});

test('a text2sail-only sail is rendered from the proxy, cached 60 s', async () => {
  const deps = api({ '/v1/replays/T3ST': dynamic });
  const res = await handle(req('/r/T3ST/'), env, deps);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('Cache-Control'), 'public, max-age=60');
  assert.equal(deps.calls[0], `${DEFAULT_SAILS_API}/v1/replays/T3ST`);
  const html = await res.text();
  assert.match(html, /<title>robin · Melges 15 · Fri 11 Dec — Wind Watch<\/title>/);
  assert.match(html, /<img src="https:\/\/wind\.watch\/v1\/replays\/T3ST\/still\.png\?v=1765570000"/);
  assert.match(html, /<meta property="og:image" content="https:\/\/wind\.watch\/v1\/replays\/T3ST\/still\.png\?v=1765570000">/);
  assert.doesNotMatch(html, /og:video/); // no MP4 yet
  assert.match(html, /data-src="api" data-still="https:\/\/wind\.watch\/v1\/replays\/T3ST\/still\.png\?v=1765570000"/);
  assert.match(html, /<link rel="canonical" href="https:\/\/wind\.watch\/r\/T3ST">/);
  // HEAD gets the headers and no body; no slash → 308 to the slash, as Pages does for static pages
  assert.equal(await (await handle(req('/r/T3ST/', { method: 'HEAD' }), env, deps)).text(), '');
  const bare = await handle(req('/r/T3ST?a=1'), env, deps);
  assert.equal(bare.status, 308);
  assert.equal(bare.headers.get('Location'), 'https://wind.watch/r/T3ST/?a=1');
});

test('before its render, the page draws the still card itself', async () => {
  const res = await handle(req('/r/T3ST/'), env, api({ '/v1/replays/T3ST': { ...dynamic, still: null } }));
  const html = await res.text();
  assert.match(html, /<div class="stage svg-on" id="stage"/);
  assert.match(html, /<svg[^>]*id="card"/);
  assert.doesNotMatch(html, /og:image"|<img src=/);
});

test('unknown and unshared ids, API failures and odd paths end as the 404 page', async () => {
  for (const deps of [api({}), api({ '/v1/replays/ZZZZ': 'throw' }), api({ '/v1/replays/ZZZZ': { id: 'OTHER', pts: [] } })]) {
    const res = await handle(req('/r/ZZZZ/'), env, deps);
    assert.equal(res.status, 404);
    assert.equal(res.headers.get('Cache-Control'), 'no-store');
    assert.equal(await res.text(), readFileSync(join(WEB, '404.html'), 'utf8'));
  }
  const deps = api({});
  assert.equal((await handle(req('/r/..%2F..%2Fetc/'), env, deps)).status, 404);
  assert.equal((await handle(req('/r/I0IO/'), env, deps)).status, 404); // I and O are not in the id alphabet
  assert.deepEqual(deps.calls, []);
  assert.equal((await handle(req('/r/T3ST/', { method: 'POST' }), env, deps)).status, 404); // straight to ASSETS (the stub has no such file)
  assert.deepEqual(deps.calls, []);
});

test('a missing sail is not static even where Pages answers with the home page (no 404.html)', async () => {
  const home = { fetch: async () => new Response('<!doctype html>', { headers: { 'Content-Type': 'text/html; charset=utf-8' } }) };
  const res = await handle(req('/r/T3ST/'), { ASSETS: home }, api({ '/v1/replays/T3ST': dynamic }));
  assert.match(await res.text(), /robin · Melges 15/);
});

test('mixed versions while a deploy spreads: 404s and another deployment\'s ?v= are never stored', async () => {
  const deps = { ...api({}), version: 'aaaa' };
  const get = async (path, d = deps, init) => { const r = await handle(req(path, init), env, d); return [r.status, r.headers.get('Cache-Control')]; };
  assert.deepEqual(await get('/lib/not-here-yet.js?v=bbbb'), [404, 'no-store']); // new HTML, old deployment, new file
  assert.deepEqual(await get('/lib/not-here-yet.js?v=aaaa'), [404, 'no-store']);
  assert.deepEqual(await get('/icons/nope.png'), [404, 'no-store']);
  assert.deepEqual(await get('/app.js?v=bbbb'), [200, 'no-store']); // new HTML, old deployment, changed file
  assert.deepEqual(await get('/app.js?v=bbbb', deps, { method: 'HEAD' }), [200, 'no-store']);
  assert.deepEqual(await get('/site.css'), [200, 'no-store']);
  assert.deepEqual(await get('/app.js?v=aaaa'), [200, null]); // its own files keep the headers Pages gave them
  assert.deepEqual(await get('/privacy.html'), [200, null]);
  assert.deepEqual(await get('/app.js?v=bbbb', { ...api({}), version: '' }), [200, null]); // unversioned source tree
});

test('rendered pages ask for this deployment\'s scripts and styles', async () => {
  const refs = html => [...html.matchAll(/(?:src|href)="(\.\.\/[^"]+\.(?:js|css)[^"]*)"/g)].map(m => m[1]);
  for (const [path, routes] of [['/r/T3ST/', { '/v1/replays/T3ST': dynamic }], ['/replays/', { '/v1/replays?limit=50': { replays: [apiRow] } }]]) {
    const out = refs(await (await handle(req(path), env, { ...api(routes), version: 'aaaa' })).text());
    assert.equal(out.length, 4, path);
    for (const url of out) assert.match(url, /\?v=aaaa$/, path);
  }
});

test('SAILS_API overrides the proxy origin', async () => {
  const deps = api({ '/v1/replays/T3ST': dynamic });
  await handle(req('/r/T3ST/'), { ASSETS, SAILS_API: 'http://localhost:8787/' }, deps);
  assert.equal(deps.calls[0], 'http://localhost:8787/v1/replays/T3ST');
});

test('/replays/ over fixtures/t2s/replays-list.json: rendered, the same sails as the static page, once each', async () => {
  // The fixture's rows are copies of static ones, so the merged list is the static set and selectRows shows the same.
  const list = JSON.parse(readFileSync(join(WEB, '../fixtures/t2s/replays-list.json'), 'utf8'));
  const res = await handle(req('/replays/'), env, api({ '/v1/replays?limit=50': list }));
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('Cache-Control'), 'public, max-age=60');
  const links = html => [...html.matchAll(/href="\.\.\/r\/([A-Z0-9]+)\/"/g)].map(m => m[1]);
  const ids = links(await res.text());
  assert.equal(new Set(ids).size, ids.length);
  assert.deepEqual(ids, links(readFileSync(join(WEB, 'replays/index.html'), 'utf8')));
});

test('/replays/: static while the API is empty; API rows then the static ones when it has any', async () => {
  const empty = await handle(req('/replays/'), env, api({ '/v1/replays?limit=50': { replays: [], total: 0 } }));
  assert.equal(await empty.text(), readFileSync(join(WEB, 'replays/index.html'), 'utf8'));
  const down = await handle(req('/replays/'), env, api({ '/v1/replays?limit=50': 'throw' }));
  assert.equal(await down.text(), readFileSync(join(WEB, 'replays/index.html'), 'utf8'));
  const res = await handle(req('/replays/'), env, api({ '/v1/replays?limit=50': { replays: [apiRow], total: 1 } }));
  assert.equal(res.headers.get('Cache-Control'), 'public, max-age=60');
  const ids = [...(await res.text()).matchAll(/href="\.\.\/r\/([A-Z0-9]+)\/"/g)].map(m => m[1]);
  assert.equal(ids[0], 'T3ST');
  assert.ok(ids.includes('7Q2K'));
  assert.equal(new Set(ids).size, ids.length);
});

test('worker-dist makes _worker.js/ self-contained for wrangler (no ../lib, no ?v=)', async () => {
  assert.deepEqual(workerLibs(), ['asset-version.js', 'pages-template.js', 'pages.js', 'sailcard.js', 'sails-source.js']);
  const dist = mkdtempSync(join(tmpdir(), 'ww-dist-'));
  cpSync(join(WEB, '_worker.js'), join(dist, '_worker.js'), { recursive: true });
  workerDist(dist);
  const routes = readFileSync(join(dist, '_worker.js/routes.js'), 'utf8');
  assert.doesNotMatch(routes, /\.\.\/lib\//);
  assert.match(routes, /from '\.\/lib\/pages-template\.js'/);
  for (const f of workerLibs()) assert.doesNotMatch(readFileSync(join(dist, '_worker.js/lib', f), 'utf8'), /\.js\?v=/);
  // The copied worker runs on its own: import it from the temp dir and render a dynamic page.
  const mod = await import(pathToFileURL(join(dist, '_worker.js/routes.js')).href);
  const res = await mod.handle(req('/r/T3ST/'), env, api({ '/v1/replays/T3ST': dynamic }));
  assert.match(await res.text(), /robin · Melges 15/);
  // version-assets would have broken the bundle: it must leave _worker.js/ alone.
  assert.match(readFileSync(join(WEB, 'tools/version-assets.mjs'), 'utf8'), /'_worker\.js'\]\)/);
  assert.notEqual(versionJS(routes, 'abc'), routes); // (what it would have done)
});
