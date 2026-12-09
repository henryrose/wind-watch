// Sail Replays pages: shared markup, pure strings (HANDOFF §3; websails.py topbar / t2s_card / list_page).
// Used by tools/build-sails.mjs to write the static pages and by replays.js to re-render the list.
// `root` is the relative path back to the site root ('../' from /replays/, '../../' from /r/<id>/),
// so the pages work at wind.watch/ and when the repo is served locally under /web/.
import { icon, day, clock, compass } from './sailcard.js';

export const APP_STORE = 'https://apps.apple.com/us/app/wind-watch-sailing/id6825620891';
export const SITE = 'https://wind.watch';
export const T2S = { sms: 'sms:+18773606751?&body=SAIL', label: 'Text SAIL to (877) 360-6751', how: 'text2sail/' }; // relative to the site root: prefix with `root`
export const BAY = [48.11, -122.77]; // Port Townsend filter centre
export const LOCAL_KM = 25;

export const esc = v => String(v ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

export function topbar(active, root) {
  const nav = (label, href, key) => `<a href="${href}"${active === key ? ' aria-current="page"' : ''}>${label}</a>`;
  return `<div class="topbar">
  <div class="topbar-left"><a class="lockup" href="${root}" aria-label="Wind Watch forecast">${icon(28, 'top')}<span class="wordmark">Wind<span> Watch</span></span></a>
    <nav class="nav" aria-label="Wind Watch">${nav('Forecast', root, 'forecast')}${nav('Sail Replays', root + 'replays/', 'replays')}${nav('Text to Sail', root + T2S.how, 't2s')}</nav></div>
  <span class="topbar-right"><span class="strap">HRRR wind · Port Townsend Bay, WA</span><a class="app-link" href="${APP_STORE}">iPhone &amp; Watch app →</a></span>
</div>`;
}

export function t2sCard(local = true, root = '') {
  return `<section class="t2s" aria-label="Text to Sail">
  <div class="t2s-title">${local ? 'Sail with the Port Townsend fleet' : 'Text to Sail'}</div>
  <div class="t2s-body">A text-message list for Port Townsend small-boat sailors. When someone's heading out, you get one short text with the time, place, wind and tide, and reply to join. Free.</div>
  <div class="t2s-actions"><a class="btn primary" href="${T2S.sms}">${T2S.label}</a><a href="${root}${T2S.how}">How it works →</a></div>
</section>`;
}

export function footer(root) {
  return `<footer class="footer"><span>Wind Watch · weather data by <a href="https://open-meteo.com/" rel="noopener">Open-Meteo.com</a> · HRRR 3 km</span>
  <span class="footer-links"><a href="${root}compare.html">Compare models</a><a href="${root}replays/">Sail Replays</a><a href="${root}${T2S.how}">Text to Sail</a><a href="${root}privacy.html">Privacy</a></span></footer>`;
}

const plural = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`;

/** `16 tacks · 1 gybe · wind ESE 14–23 kt`; estimated counts carry ≈ and no gybes. */
export function movesLine(r) {
  const parts = [];
  if (r.stats.tacks != null) parts.push(plural(r.stats.tacks, 'tack'));
  else if (r.est) parts.push(`${plural(r.est.tacks, 'tack')} <span class="est" title="estimated from the track">≈</span>`);
  if (r.stats.gybes != null) parts.push(plural(r.stats.gybes, 'gybe'));
  if (r.wind) parts.push(`wind ${compass(r.wind.dir)} ${r.wind.lo}–${r.wind.hi} kt`);
  return parts.join(' · ');
}

export const whenLine = r => `${day(r.start, r.tz, false)} · ${clock(r.start, r.tz)} · ${esc(r.venue)}`;

export function identity(r) {
  return `${esc(r.user)}${r.boat ? `<span class="boat">${esc(r.boat)}</span>` : ''}${r.no ? `<span class="no">· ${esc(r.no)}</span>` : ''}`;
}

export function listRow(r, root) {
  const num = (lab, val, u) => `<div class="num"><span class="lab">${lab}</span><span class="val">${val}<span class="u">${u}</span></span></div>`;
  return `<a class="row" href="${root}r/${r.id}/">
  ${r.thumb}
  <div class="row-text"><div class="who">${identity(r)}</div><div class="when">${whenLine(r)}</div><div class="moves">${movesLine(r)}</div></div>
  <div class="nums">${num('DISTANCE', r.stats.dist.toFixed(1), 'nm')}${num('TOP', r.stats.top.toFixed(1), 'kt')}${num('TIME', r.stats.mins, 'min')}</div>
  <svg class="chev" width="10" height="16" viewBox="0 0 10 16" aria-hidden="true"><path d="M2,2 L8,8 L2,14" fill="none" stroke="#5C6B7A" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>
</a>`;
}

export function kmBetween(a, b) {
  const k = 111.32, dy = (b[0] - a[0]) * k, dx = (b[1] - a[1]) * k * Math.cos(a[0] * Math.PI / 180);
  return Math.hypot(dx, dy);
}

/**
 * Which rows a list page shows: newest first, the last 30 days, up to 20 (then "Earlier sails" pages
 * on in 20s); `local` keeps venues within 25 km of the bay.
 */
export function selectRows(rows, { now = Date.now(), local = false, pages = 1 } = {}) {
  const pool = rows.filter(r => !local || kmBetween(r.at, BAY) <= LOCAL_KM)
    .sort((a, b) => Date.parse(b.start) - Date.parse(a.start));
  const recent = pool.filter(r => now - Date.parse(r.start) <= 30 * 86400e3).slice(0, 20);
  const older = pool.filter(r => !recent.includes(r));
  const extra = older.slice(0, (pages - 1) * 20);
  return { shown: [...recent, ...extra], recent: recent.length, more: older.length - extra.length };
}

export const PLAY = '<svg width="14" height="14" viewBox="0 0 14 14" aria-hidden="true"><path d="M3,2 L12,7 L3,12 Z" fill="currentColor"/></svg>';

export const provenance = s => ['Sail Replay', 'recorded on Apple Watch with Wind Watch',
  s.wind?.station ? `wind from station ${esc(s.wind.station)}` : null, 'start and finish hidden'].filter(Boolean).join(' · ');

export const pageTitle = s => `${[s.user, s.boat].filter(Boolean).map(esc).join(' · ')} · ${day(s.start, s.tz, false)} — Wind Watch`;
