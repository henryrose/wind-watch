// The next sail from text2sail, as one line on the home Text to Sail card and on /text2sail/
// (docs/capabilities/text-to-sail-upcoming.md §3, §6 slice 1). The data is the Worker's nameless proxy
// `GET /v1/sails/next` (t2s-endpoints §4.1): `{ when, tz, place, spotsOpen, windSummary, code }`, or 204.
// Pure: `fetch` and storage are passed in, so node --test covers it. fixtures/next-sail-lines.json pins the
// line for both this file and WindCore's Copy.nextSailLine.

import { localDayDiff, shortDay, formatHHMM } from './derive.js';

/** Shown up to 7 days out (sign-off 6c); the endpoint itself caps at 14. */
export const MAX_DAYS = 7;

/** "3 pm", "2:30 pm", "12 pm" in `tz`. */
export function clockText(date, tz) {
  const [hh, mm] = formatHHMM(date, tz).split(':').map(Number);
  const h = hh % 12 === 0 ? 12 : hh % 12;
  return `${h}${mm ? `:${String(mm).padStart(2, '0')}` : ''} ${hh < 12 ? 'am' : 'pm'}`;
}

/** "2 spots open" · "1 spot open" · "open sail" (no limit) · "full". */
export function spotsText(spotsOpen) {
  if (spotsOpen === null || spotsOpen === undefined) return 'open sail';
  const n = Math.max(0, Math.floor(Number(spotsOpen)));
  if (!Number.isFinite(n) || n === 0) return 'full';
  return `${n} ${n === 1 ? 'spot' : 'spots'} open`;
}

/**
 * `Next sail Thu 3 pm · Point Hudson · 2 spots open`, in the viewer's zone `tz`; `today` / `tomorrow` for the
 * next two local days. null when there is no sail, it has started, or it is 7 or more local days away.
 */
export function formatNextSail(next, now, tz) {
  if (!next || typeof next.when !== 'string') return null;
  const at = new Date(next.when);
  if (Number.isNaN(at.getTime()) || at.getTime() <= now.getTime()) return null;
  const d = localDayDiff(at, now, tz);
  if (d >= MAX_DAYS) return null;
  const day = d === 0 ? 'today' : d === 1 ? 'tomorrow' : shortDay(at, tz);
  const place = typeof next.place === 'string' ? next.place.trim() : '';
  return [`Next sail ${day} ${clockText(at, tz)}`, place, spotsText(next.spotsOpen)].filter(Boolean).join(' · ');
}

const CACHE_KEY = 'ww.nextSail';

/**
 * One conditional GET of `${base}/v1/sails/next`. → the next sail or null. 204, 404, any other status and
 * network errors all mean "no line" (never an error on the page). The ETag and body live in `storage`
 * so a 304 answers from the last body.
 */
export async function fetchNextSail({ base = '', fetch = globalThis.fetch, storage = null } = {}) {
  let cached = null;
  try { cached = JSON.parse(storage?.getItem(CACHE_KEY) ?? 'null'); } catch { cached = null; }
  const headers = { 'X-WW-Client': 'web/1' };
  if (cached?.etag) headers['If-None-Match'] = cached.etag;
  let res;
  try { res = await fetch(`${base}/v1/sails/next`, { cache: 'no-store', headers }); } catch { return null; }
  if (res.status === 304) return cached?.body ?? null;
  if (res.status !== 200) {
    try { storage?.removeItem(CACHE_KEY); } catch { /* storage blocked */ }
    return null;
  }
  let body;
  try { body = await res.json(); } catch { return null; }
  try { storage?.setItem(CACHE_KEY, JSON.stringify({ etag: res.headers.get('ETag'), body })); } catch { /* storage blocked */ }
  return body;
}

/** Fill or hide the `#next-sail` slot (no reserved height when hidden). */
export function showNextSail(el, text) {
  if (!el) return;
  el.textContent = text ?? '';
  el.hidden = !text;
}

/**
 * Where the page's next sail comes from: `?next=none` forces "none" (the 204 path); fixture mode reads
 * fixtures/t2s/next-sail.json and, unless `?now=` is given, reads it two days ahead of its own `when`
 * so the line shows; otherwise the Worker at `base`.
 */
export async function loadNextSail({ search = '', base = '', fixture = false, fixtureUrl, fetch = globalThis.fetch, storage = null }) {
  const q = new URLSearchParams(search);
  if (q.get('next') === 'none') return { next: null, now: new Date() };
  const nowParam = q.get('now');
  const pinned = nowParam && !Number.isNaN(new Date(nowParam).getTime()) ? new Date(nowParam) : null;
  if (fixture) {
    try {
      const res = await fetch(fixtureUrl, { cache: 'no-cache' });
      const next = res.ok ? await res.json() : null;
      const now = pinned ?? (next ? new Date(Date.parse(next.when) - 2 * 24 * 3600e3) : new Date());
      return { next, now };
    } catch { return { next: null, now: new Date() }; }
  }
  return { next: await fetchNextSail({ base, fetch, storage }), now: pinned ?? new Date() };
}

/**
 * Browser glue for a page with a `#next-sail` slot: fixture mode when `?fixture=1` or config has no apiBase
 * (as app.js decides), else the Worker; the line is in the viewer's own zone (§3). Never throws.
 */
export async function installNextSail({ el, config = {}, search = '', fixtureUrl, storage = null, tz }) {
  try {
    const fixture = new URLSearchParams(search).get('fixture') === '1' || !config.apiBase;
    const base = (config.apiBase || '').replace(/\/$/, '');
    const { next, now } = await loadNextSail({ search, base, fixture, fixtureUrl, storage });
    showNextSail(el, formatNextSail(next, now, tz || Intl.DateTimeFormat().resolvedOptions().timeZone));
  } catch {
    showNextSail(el, null);
  }
}
