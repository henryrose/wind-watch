// node --test — the next-sail line and the 2 h sailable nudge (docs/capabilities/text-to-sail-upcoming.md §4, slice 1).
// fixtures/next-sail-lines.json and fixtures/sailable-cases.json are shared with WindCore (slice 2), so the iPhone
// and the web say the same thing for the same input.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { formatNextSail, fetchNextSail, loadNextSail, showNextSail, spotsText, clockText } from '../lib/next-sail.js';
import { toForecast, sailableWindow } from '../lib/derive.js';

const WEB = join(dirname(fileURLToPath(import.meta.url)), '..');
const read = p => JSON.parse(readFileSync(join(WEB, p), 'utf8'));
const LINES = read('../fixtures/next-sail-lines.json').cases;
const SAILABLE = read('../fixtures/sailable-cases.json');
const NEXT = read('../fixtures/t2s/next-sail.json');

test('next-sail lines: every shared case', () => {
  assert.ok(LINES.length >= 10);
  for (const c of LINES) assert.equal(formatNextSail(c.next, new Date(c.now), c.tz), c.line, c.name);
});

test('next-sail lines cover today, tomorrow, a day name, every spots form, the 7-day cap and 204', () => {
  const lines = LINES.map(c => c.line);
  for (const re of [/^Next sail today /, /^Next sail tomorrow /, /^Next sail (Mon|Tue|Wed|Thu|Fri|Sat|Sun) /,
    / · 1 spot open$/, / · 2 spots open$/, / · open sail$/, / · full$/, /:30 pm/]) {
    assert.ok(lines.some(l => l && re.test(l)), String(re));
  }
  assert.ok(LINES.some(c => c.name.startsWith('seven days') && c.line === null));
  assert.ok(LINES.some(c => c.next === null && c.line === null));
});

test('spots and clock pieces', () => {
  assert.equal(spotsText(null), 'open sail');
  assert.equal(spotsText(undefined), 'open sail');
  assert.equal(spotsText(0), 'full');
  assert.equal(spotsText(-2), 'full');
  assert.equal(spotsText(1), '1 spot open');
  assert.equal(spotsText(4), '4 spots open');
  const LA = 'America/Los_Angeles';
  assert.equal(clockText(new Date('2026-12-10T08:00:00Z'), LA), '12 am');
  assert.equal(clockText(new Date('2026-12-10T20:00:00Z'), LA), '12 pm');
  assert.equal(clockText(new Date('2026-12-10T23:05:00Z'), LA), '3:05 pm');
});

test('a sail with no place keeps the rest of the line', () => {
  const line = formatNextSail({ ...NEXT, when: '2026-12-11T23:00:00Z', place: '  ' }, new Date('2026-12-10T18:00:00Z'), 'America/Los_Angeles');
  assert.equal(line, 'Next sail tomorrow 3 pm · 2 spots open');
  assert.equal(formatNextSail({ ...NEXT, when: 'soon' }, new Date(), 'UTC'), null);
});

// --- fetch ---------------------------------------------------------------

function memoryStorage() {
  const m = new Map();
  return { getItem: k => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: k => m.delete(k), m };
}

test('fetchNextSail: 200 stores the ETag, the next call sends it and a 304 answers from the stored body', async () => {
  const storage = memoryStorage();
  const seen = [];
  let answer = () => new Response(JSON.stringify(NEXT), { status: 200, headers: { ETag: '"abc"' } });
  const fetch = async (url, init) => { seen.push({ url, inm: init.headers['If-None-Match'] }); return answer(); };
  assert.deepEqual(await fetchNextSail({ base: 'https://w.example', fetch, storage }), NEXT);
  answer = () => new Response(null, { status: 304 });
  assert.deepEqual(await fetchNextSail({ base: 'https://w.example', fetch, storage }), NEXT);
  assert.deepEqual(seen, [{ url: 'https://w.example/v1/sails/next', inm: undefined }, { url: 'https://w.example/v1/sails/next', inm: '"abc"' }]);
});

test('fetchNextSail: 204, 404, 502 and network errors all mean no line; 204 forgets the stored sail', async () => {
  const storage = memoryStorage();
  storage.setItem('ww.nextSail', JSON.stringify({ etag: '"abc"', body: NEXT }));
  for (const status of [204, 404, 502]) {
    assert.equal(await fetchNextSail({ fetch: async () => new Response(null, { status }), storage }), null, String(status));
  }
  assert.equal(storage.getItem('ww.nextSail'), null);
  assert.equal(await fetchNextSail({ fetch: async () => { throw new TypeError('offline'); }, storage }), null);
  assert.equal(await fetchNextSail({ fetch: async () => new Response('not json', { status: 200 }) }), null);
});

test('loadNextSail: ?next=none is the 204 path; fixture mode reads the fixture two days before its own time', async () => {
  let calls = 0;
  const fetch = async () => { calls++; return new Response(JSON.stringify(NEXT), { status: 200 }); };
  assert.equal((await loadNextSail({ search: '?next=none', fetch })).next, null);
  assert.equal(calls, 0);
  const f = await loadNextSail({ search: '?fixture=1', fixture: true, fixtureUrl: 'x', fetch });
  assert.deepEqual(f.next, NEXT);
  assert.equal(f.now.getTime(), Date.parse(NEXT.when) - 2 * 86400e3);
  assert.match(formatNextSail(f.next, f.now, 'America/Los_Angeles'), /^Next sail Sun 2:30 pm · Boat Haven · 2 spots open$/);
  const pinned = await loadNextSail({ search: '?now=2026-12-13T08:00:00Z', fixture: true, fixtureUrl: 'x', fetch });
  assert.equal(pinned.now.toISOString(), '2026-12-13T08:00:00.000Z');
});

test('showNextSail fills the slot or hides it (no reserved height)', () => {
  const el = { textContent: 'x', hidden: false };
  showNextSail(el, null);
  assert.deepEqual(el, { textContent: '', hidden: true });
  showNextSail(el, 'Next sail today 3 pm · Boat Haven · full');
  assert.deepEqual(el, { textContent: 'Next sail today 3 pm · Boat Haven · full', hidden: false });
});

test('the home card and /text2sail/ carry the empty #next-sail slot', () => {
  const home = readFileSync(join(WEB, 'index.html'), 'utf8');
  const t2s = readFileSync(join(WEB, 'text2sail/index.html'), 'utf8');
  for (const [name, html] of [['home', home], ['text2sail', t2s]]) {
    assert.match(html, /<p id="next-sail" class="next-sail" hidden><\/p>/, name);
  }
  // Under the card title on home; above the SAIL number on /text2sail/.
  assert.ok(home.indexOf('id="next-sail"') > home.indexOf('id="t2s-title"'));
  assert.ok(home.indexOf('id="next-sail"') < home.indexOf('class="t2s-body"'));
  assert.ok(t2s.indexOf('id="next-sail"') < t2s.indexOf('class="number"'));
  assert.match(t2s, /<script type="module" src="next-sail.js"><\/script>/);
});

// --- the nudge -----------------------------------------------------------

test('sailable cases: every shared case (2 h minimum)', () => {
  const f = toForecast(read(`../fixtures/${SAILABLE.payload}`));
  assert.ok(SAILABLE.cases.length >= 5);
  for (const c of SAILABLE.cases) {
    const hours = f.hours.map((h, i) => {
      let x = c.all ? { ...h, kn: c.all.kn } : { ...h };
      const s = c.set?.[String(i)];
      return s ? { ...x, kn: s.kn, dirFrom: s.dir ?? x.dirFrom } : x;
    });
    const w = sailableWindow({ ...f, hours }, new Date(c.now));
    assert.deepEqual(w && { from: w.from, to: w.to, lo: w.lo, hi: w.hi, text: w.text }, c.expect, c.name);
  }
  assert.ok(SAILABLE.cases.some(c => c.name.startsWith('one daylight hour') && c.expect === null));
  assert.ok(SAILABLE.cases.some(c => c.name.startsWith('two daylight hours') && c.expect?.to - c.expect?.from === 1));
});
