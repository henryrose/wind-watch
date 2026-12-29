// Sail Replays pages: shared markup, pure strings (HANDOFF §3; websails.py topbar / t2s_card / list_page).
// Used by tools/build-sails.mjs to write the static pages and by replays.js to re-render the list.
// `root` is the relative path back to the site root ('../' from /replays/, '../../' from /r/<id>/),
// so the pages work at wind.watch/ and when the repo is served locally under /web/. Only 404.html uses '/'.
import { icon, day, clock, compass } from './sailcard.js';

export const APP_STORE = 'https://apps.apple.com/us/app/wind-watch-sailing/id6825620891';
export const SITE = 'https://wind.watch';
export const T2S = { sms: 'sms:+18773606751?&body=SAIL', label: 'Text SAIL to (877) 360-6751', how: 'text2sail/' }; // relative to the site root: prefix with `root`
export const BAY = [48.11, -122.77]; // Port Townsend filter centre
export const LOCAL_KM = 25;

export const esc = v => String(v ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

// --- Site chrome: one header and one footer on every page (docs/design/web-cleanup/HANDOFF.md §1) ---
// Styled by /site.css, which every page links. The hand-written pages (/, /compare.html, /privacy.html,
// /text2sail/*) carry a stamped copy between <!-- site-header --> / <!-- site-footer --> markers, written by
// tools/build-site.mjs; test/site.test.js fails when a stamped copy drifts from these functions.
export const CONTACT = 'mailto:windwatch@wilder-roses.com';

/**
 * Lockup → home · Forecast · Text to Sail · Sail Replays · "Join a sail by text →".
 * `active`: forecast | replays | t2s | null. The header action is a plain link to /text2sail/ on every device, where
 * the SMS disclosure lives (web-followup §5, S1); the app link lives in the footer.
 * The inline script also sends the analytics event for any [data-event] link, on every page (once per page).
 */
export function siteHeader(active, root) {
  const nav = (label, href, key, ev) => `<a href="${href}"${active === key ? ' aria-current="page"' : ''}${ev ? ` data-event="${ev}"` : ''}>${label}</a>`;
  return `<header class="site-header">
  <div class="sh-left"><a class="sh-lockup" href="${root || './'}" aria-label="Wind Watch home">${icon(28, 'top')}<span class="sh-wordmark">Wind<span> Watch</span></span></a>
    <nav class="sh-nav" aria-label="Wind Watch">${nav('Forecast', root || './', 'forecast')}${nav('Text to Sail', root + T2S.how, 't2s', 't2s_nav')}${nav('Sail Replays', root + 'replays/', 'replays')}</nav></div>
  <a class="sh-act" href="${root}${T2S.how}" data-event="t2s_header">Join a sail by text →</a>
  <script>${HEADER_JS}</script>
</header>`;
}

// Every page reports [data-event] clicks to GA when it is there.
const HEADER_JS = "(function(){" +
  "if(window.wwEvents)return;window.wwEvents=1;document.addEventListener('click',function(e){" +
  "var t=e.target.closest&&e.target.closest('[data-event]');" +
  "if(t&&typeof gtag==='function')try{gtag('event',t.dataset.event,{transport_type:'beacon'})}catch(_){}})" +
  "})()";

const UNIT_CTL = `<span class="unit-ctl hidden" id="unit-ctl">Temperature <span class="seg seg-unit" id="unit-seg" role="radiogroup" aria-label="Temperature unit"><button type="button" role="radio" data-v="F" aria-checked="true">°F</button><button type="button" role="radio" data-v="C" aria-checked="false" tabindex="-1">°C</button></span></span>`;

/**
 * Two lines: attribution + the app link (+ a status slot, + °F | °C on pages with a chart) / site links + credit.
 * `extra`: a page's own third line (Text to Sail: privacy, SMS terms, ©).
 */
export function siteFooter(root, { unit = false, extra = '' } = {}) {
  return `<footer class="site-footer">
  <div class="sf-row"><span class="sf-attr"><span id="attribution">Wind Watch · weather data by <a href="https://open-meteo.com/" rel="noopener">Open-Meteo.com</a></span> · <a href="${APP_STORE}" data-event="app_footer">iPhone &amp; Watch app</a><span class="sf-status" id="footer-right"></span></span>${unit ? UNIT_CTL : ''}</div>
  <div class="sf-row"><span class="sf-links"><a href="${root}replays/">Sail Replays</a> · <a href="${root}${T2S.how}" data-event="t2s_footer">Text to Sail</a> · <a href="${root}privacy.html">Privacy</a> · <a href="${CONTACT}">Contact</a></span><span class="sf-credit">Built with love by <a href="https://wilder-roses.com" rel="noopener">Wilder Roses</a></span></div>${extra ? `
  <div class="sf-row sf-extra">${extra}</div>` : ''}
</footer>`;
}

export function t2sCard(local = true, root = '') {
  return `<section class="t2s" aria-label="Text to Sail">
  <div class="t2s-title">${local ? 'Sail with the Port Townsend fleet' : 'Text to Sail'}</div>
  <div class="t2s-body">A text-message list for Port Townsend small-boat sailors. When someone's heading out, you get one short text with the time, place, wind and tide, and reply to join. Free.</div>
  <div class="t2s-actions"><a class="btn primary" href="${T2S.sms}">${T2S.label}</a><a href="${root}${T2S.how}">How it works →</a></div>
</section>`;
}

export const plural = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`;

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
  return `${esc(r.user)}${r.boat ? ` <span class="boat">${esc(r.boat)}</span>` : ''}${r.no ? ` <span class="no">· <span class="no-word">sail</span> ${esc(r.no)}</span>` : ''}`;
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

export const PAGE = 10; // rows before "Earlier replays", and per click after
export const SHORT_LIST = 3; // fewer rows than this: the list offers the fleet (follow-up 9 Dec §C8)

/**
 * Which rows a list page shows: newest first, the last 30 days, up to PAGE (then "Earlier replays"
 * pages on in PAGEs); `local` keeps venues within 25 km of the bay.
 */
export function selectRows(rows, { now = Date.now(), local = false, pages = 1 } = {}) {
  const pool = rows.filter(r => !local || kmBetween(r.at, BAY) <= LOCAL_KM)
    .sort((a, b) => Date.parse(b.start) - Date.parse(a.start));
  const recent = pool.filter(r => now - Date.parse(r.start) <= 30 * 86400e3).slice(0, PAGE);
  const older = pool.filter(r => !recent.includes(r));
  const extra = older.slice(0, (pages - 1) * PAGE);
  return { shown: [...recent, ...extra], recent: recent.length, more: older.length - extra.length };
}

export const PLAY = '<svg width="14" height="14" viewBox="0 0 14 14" aria-hidden="true"><path d="M3,2 L12,7 L3,12 Z" fill="currentColor"/></svg>';

// How it was recorded (replays-share §4.5): the watch unless the upload says `gpx` / `other`.
export const sourceWords = s => (!s.source || s.source === 'watch' ? 'recorded on Apple Watch with Wind Watch' : 'recorded with Wind Watch');

export const provenance = s => ['Sail Replay', sourceWords(s),
  s.wind?.station ? `wind from station ${esc(s.wind.station)}` : null, 'start and finish hidden'].filter(Boolean).join(' · ');

export const pageTitle = s => `${[s.user, s.boat].filter(Boolean).map(esc).join(' · ')} · ${day(s.start, s.tz, false)} — Wind Watch`;
