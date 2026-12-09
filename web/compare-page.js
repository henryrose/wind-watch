// Wind Watch — model comparison page (compare.html). HRRR, RRFS and NBM hourly for
// the default location, cut to one start hour and stacked on one x-scale and one knot
// scale. Hover, touch or arrow keys on any chart select that hour in all three; the
// sticky readout compares them. Data: three conditional GETs (`?model=`), each cached
// in localStorage like the main page's payload. `?fixture=1` (or an empty apiBase)
// uses fixtures/compare/; `?now=<ISO>` pins the clock; `?hover=<i>` presets a selection.
import {
  HOUR_MS,
  MINUTE_MS,
  arrowRotation,
  beaufortToken,
  chartLayout,
  compassLabel,
  formatHHMM,
  hour12At,
  localDayNumber,
  scrubLabel,
  selectionGeometry,
  shortDay,
  toForecast,
  tzAbbrev,
} from './lib/derive.js';
import { KITE, buildChart, esc, r2 } from './lib/chart-svg.js';
import { parseRecord, recordAfterCheck, serializeRecord } from './lib/cache.js';
import { COMPARE_MODELS, COMPARE_STYLES, alignForecasts, compareHour, compareRows, modelAge, spreadTier } from './lib/compare.js';

const CHECK_MS = 10 * MINUTE_MS;
const WIDE_MIN = 900;
const COMPACT_MAX = 599;
const cacheKey = (m) => `ww.compare.${m.key}.v1`;

const $ = (id) => document.getElementById(id);

function readOptions() {
  const q = new URLSearchParams(location.search);
  let now = null;
  if (q.get('now')) {
    const d = new Date(q.get('now'));
    if (!Number.isNaN(d.getTime())) now = d;
  }
  const scheme = q.get('scheme');
  if (scheme === 'dark' || scheme === 'light') document.documentElement.dataset.scheme = scheme;
  const hover = /^\d+$/.test(q.get('hover') || '') ? Number(q.get('hover')) : null;
  const fixture = q.get('fixture') === '1';
  const table = q.get('table');
  return { now, hover, fixture, table };
}

// --- Data ------------------------------------------------------------------

function apiBase() {
  return ((window.WW_CONFIG && window.WW_CONFIG.apiBase) || '').replace(/\/$/, '');
}

async function loadFixture(m) {
  const res = await fetch(new URL(`../fixtures/compare/payload-${m.key}.json`, location.href).href, { cache: 'no-cache' });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

// One conditional GET; resolves to an outcome for recordAfterCheck, never throws.
async function checkLive(base, m, etag) {
  const headers = { 'X-WW-Client': 'web/compare-1' };
  if (etag) headers['If-None-Match'] = etag;
  const url = `${base}/v1/wind${m.query ? `?model=${m.query}` : ''}`;
  try {
    const res = await fetch(url, { cache: 'no-store', headers });
    const now = Date.now();
    if (res.status === 304) return { status: 304, now };
    if (res.status === 200) return { status: 200, etag: res.headers.get('ETag') || '', body: await res.json(), now };
    return { status: res.status, now };
  } catch (err) {
    return { status: 'error', now: Date.now(), error: err };
  }
}

function readCache(m) {
  try { return parseRecord(localStorage.getItem(cacheKey(m))); } catch { return null; }
}
function writeCache(m, record) {
  try { localStorage.setItem(cacheKey(m), serializeRecord(record)); } catch { /* storage blocked */ }
}

function forecastOf(body) {
  if (!body) return null;
  try { return toForecast(body); } catch (err) {
    console.error('Wind Watch compare: unusable payload', err);
    return null;
  }
}

// --- Glyphs ------------------------------------------------------------------

function arrowSvg(dirFrom, size) {
  return `<svg class="arrow" viewBox="-0.6 -0.6 1.2 1.2" width="${size}" height="${size}" aria-hidden="true"><path d="${KITE}" transform="rotate(${arrowRotation(dirFrom)})"/></svg>`;
}

// --- State -------------------------------------------------------------------

const view = {
  aligned: null,
  layouts: [], // per model, null when the model is missing
  now: new Date(),
  nowIdx: 0,
  sel: null, // selected hour index, or null = follow now
  touchSticky: false,
  failed: COMPARE_MODELS.map(() => false),
};

// --- Readout -------------------------------------------------------------------

function relativeHours(i) {
  const d = Math.floor(i) - Math.floor(view.nowIdx);
  if (d === 0) return 'now';
  return d > 0 ? `in ${d} h` : `${-d} h ago`;
}

function renderReadout() {
  const a = view.aligned;
  const host = $('readout');
  if (!a) {
    host.innerHTML = '';
    return;
  }
  const i = view.sel ?? Math.min(a.total - 1, Math.max(0, Math.floor(view.nowIdx)));
  const c = compareHour(a, i);
  const tz = a.forecasts.find(Boolean).location.tz;
  const tier = spreadTier(c.spread);
  const spread = c.spread == null ? '' : `<span class="cmp-spread spread-${tier}" title="largest minus smallest sustained wind">spread <b class="num">${c.spread}</b> kn</span>`;
  const cells = COMPARE_MODELS.map((m, k) => {
    const cell = c.cells[k];
    if (!cell) {
      const why = !a.forecasts[k] ? 'unavailable' : 'past its end';
      return `<div class="cmp-cell cmp-cell-empty"><span class="cmp-cell-model">${m.label}</span><span class="cmp-cell-none">${why}</span></div>`;
    }
    return `<div class="cmp-cell">
      <span class="cmp-cell-model"><span class="dot bft-${beaufortToken(cell.step)}" aria-hidden="true"></span>${m.label}</span>
      <span class="cmp-cell-kn"><span class="n num">${cell.kn}</span><span class="g num"><span class="gl">G</span>${cell.gust}</span></span>
      <span class="cmp-cell-dir">${arrowSvg(cell.dirFrom, 13)}<span>${compassLabel(cell.dirFrom)}</span></span>
    </div>`;
  }).join('');
  host.innerHTML = `
    <div class="cmp-when"><span class="cmp-when-t">${esc(scrubLabel(c.at, tz))}</span><span class="cmp-when-rel">${esc(relativeHours(i))}</span>${spread}</div>
    <div class="cmp-cells">${cells}</div>`;
  host.setAttribute('aria-label', `${scrubLabel(c.at, tz)}: ${COMPARE_MODELS.map((m, k) => (c.cells[k] ? `${m.label} ${c.cells[k].kn} gusting ${c.cells[k].gust} knots from ${compassLabel(c.cells[k].dirFrom)}` : `${m.label} no value`)).join('; ')}`);
}

// --- Selection across charts --------------------------------------------------

function setSelection(i) {
  const a = view.aligned;
  if (!a) return;
  if (i != null) i = Math.max(0, Math.min(a.total - 1, i));
  view.sel = i;
  COMPARE_MODELS.forEach((m, k) => {
    const L = view.layouts[k];
    const svg = document.querySelector(`.cmp-card[data-k="${m.key}"] svg.chart`);
    if (!L || !svg) return;
    const prev = svg.querySelector('.bar.selected');
    if (prev) prev.classList.remove('selected');
    const g = svg.querySelector('.sel');
    if (i == null) {
      svg.classList.remove('selecting');
      g.innerHTML = '';
      return;
    }
    const geo = selectionGeometry(L, i);
    // Past this model's edge: the rule alone, so the column still reads across.
    const cx = geo ? geo.cx : (i + 0.5) * L.slot;
    svg.classList.toggle('selecting', Boolean(geo));
    const bar = svg.querySelector(`.bar[data-i="${i}"]`);
    if (bar) bar.classList.add('selected');
    g.innerHTML = `<line class="sel-rule" x1="${r2(cx)}" x2="${r2(cx)}" y1="${L.top - 6}" y2="${r2(L.plotBottom + L.bot)}"/>` +
      (geo ? `<rect class="sel-outline" x="${r2(geo.outline.x)}" y="${r2(geo.outline.y)}" width="${r2(geo.outline.w)}" height="${r2(geo.outline.h)}" rx="${geo.outline.rx}"/>` : '');
  });
  renderReadout();
}

function hourFromEvent(e, svg) {
  const L = view.layouts.find(Boolean);
  if (!L) return null;
  const rect = svg.getBoundingClientRect();
  const x = (e.clientX - rect.left) * (L.W / rect.width);
  if (!(x >= 0) || x >= L.W) return null;
  return Math.floor(x / L.slot);
}

let interactionInstalled = false;
function installInteraction() {
  if (interactionInstalled) return;
  interactionInstalled = true;
  const host = $('cmp-charts');
  const svgOf = (e) => e.target.closest && e.target.closest('svg.chart');
  host.addEventListener('pointermove', (e) => {
    const svg = svgOf(e);
    if (!svg) return;
    if (e.pointerType === 'touch') view.touchSticky = true;
    const i = hourFromEvent(e, svg);
    if (i != null && i !== view.sel) setSelection(i);
  });
  host.addEventListener('pointerdown', (e) => {
    const svg = svgOf(e);
    if (!svg) return;
    view.touchSticky = e.pointerType === 'touch';
    const i = hourFromEvent(e, svg);
    if (i != null) setSelection(i);
  });
  host.addEventListener('pointerleave', (e) => {
    if (view.touchSticky && e.pointerType === 'touch') return;
    setSelection(null);
  });
  document.addEventListener('pointerdown', (e) => {
    if (view.sel != null && view.touchSticky && !host.contains(e.target) && !$('readout').contains(e.target)) {
      view.touchSticky = false;
      setSelection(null);
    }
  });
  host.addEventListener('keydown', (e) => {
    if (!svgOf(e) || !view.aligned) return;
    if (e.key === 'Escape') {
      setSelection(null);
      e.preventDefault();
      return;
    }
    if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
    e.preventDefault();
    const from = view.sel ?? Math.max(0, Math.floor(view.nowIdx));
    setSelection(view.sel == null ? from : from + (e.key === 'ArrowRight' ? 1 : -1));
  });
}

// --- Charts ------------------------------------------------------------------

function cardHead(m, f, k) {
  const tz = f ? f.location.tz : null;
  let status;
  if (!f) {
    status = `<span class="cmp-run amber">${view.failed[k] ? 'couldn’t load' : 'unavailable'}</span>`;
  } else {
    const age = modelAge(m, f, view.now);
    const asOf = `as of ${formatHHMM(f.fetched, tz)}${localDayNumber(f.fetched, tz) !== localDayNumber(view.now, tz) ? ` ${shortDay(f.fetched, tz)}` : ''}`;
    status = `<span class="cmp-run${age === 'stale' ? ' amber' : ''}">run ${esc(f.run.split(' ')[1])} · ${esc(asOf)} · ends ${esc(shortDay(f.horizon, tz))} ${esc(hour12At(f.horizon, tz))}</span>`;
  }
  return `<div class="cmp-head"><h2>${m.label}</h2>${status}</div><p class="cmp-detail">${esc(m.detail)}</p>`;
}

function renderCharts() {
  const a = view.aligned;
  const wide = window.innerWidth >= WIDE_MIN;
  const style = wide ? COMPARE_STYLES.desktop : COMPARE_STYLES.phone;
  view.layouts = COMPARE_MODELS.map((m, k) => {
    const f = a && a.forecasts[k];
    return f ? chartLayout(f, style, { nowIdx: view.nowIdx, total: a.total, yMax: a.yMax }) : null;
  });
  $('cmp-charts').innerHTML = COMPARE_MODELS.map((m, k) => {
    const f = a && a.forecasts[k];
    const L = view.layouts[k];
    const body = f
      ? `<div class="chart-wrap">${buildChart(f, L, { idPrefix: `ww-${m.key}`, ariaLabel: `${m.label} wind forecast, ${f.hours.length} hours, knots` })}</div>`
      : `<p class="cmp-missing">${m.label} isn’t available right now${a ? '' : ', and neither are the others'}. It will show here once the server has it.</p>`;
    return `<section class="card cmp-card" data-k="${m.key}" aria-label="${m.label}">${cardHead(m, f, k)}${body}</section>`;
  }).join('');
}

function buildLegend() {
  const ramp = [['calm', '0–1'], ['2', '2'], ['3', '3'], ['4', '4'], ['5', '5'], ['6', '6'], ['7', '7'], ['8', '8+']];
  return `${ramp.map(([t, l]) => `<span class="legend-item"><span class="swatch bft-${t}"></span>${l}</span>`).join('')}
    <span class="legend-item legend-gust"><svg viewBox="0 0 22 12" aria-hidden="true"><polyline points="1,10 11,4 21,7" fill="none" stroke="currentColor" stroke-opacity="0.75" stroke-width="1.5"/><line x1="7" x2="15" y1="4" y2="4" stroke="currentColor" stroke-width="1.5"/></svg>gust</span>
    <span class="legend-item">${arrowSvg(283, 12)}blowing to</span>
    <span class="legend-item">Beaufort colours · same knot scale on every chart</span>`;
}

// --- Table -------------------------------------------------------------------

let tableInstalled = false;
function installTable(opts) {
  if (tableInstalled) return;
  tableInstalled = true;
  const d = $('table-card');
  const KEY = 'ww.compareTableExpanded';
  if (opts.table != null) d.open = opts.table === '1';
  else { try { d.open = localStorage.getItem(KEY) === '1'; } catch { /* storage blocked */ } }
  d.addEventListener('toggle', () => {
    try { localStorage.setItem(KEY, d.open ? '1' : '0'); } catch { /* ignore */ }
  });
}

function buildTable(compact) {
  const a = view.aligned;
  const tz = a.forecasts.find(Boolean).location.tz;
  const nowRow = Math.floor(view.nowIdx);
  const headCells = (label) => `<th scope="col">${esc(label)}</th>${COMPARE_MODELS.map((m) => `<th scope="col" class="r">${m.label}</th>`).join('')}<th scope="col" class="r">${compact ? '±' : 'Spread'}</th>`;
  const cell = (c) => (c
    ? `<td class="r cmp-td"><span class="cmp-td-in"><b class="num">${c.kn}</b><span class="num g">G${c.gust}</span>${compact ? '' : `${arrowSvg(c.dirFrom, 12)}<span class="cmp-td-dir">${compassLabel(c.dirFrom)}</span>`}</span></td>`
    : '<td class="r cmp-td cmp-td-none">—</td>');
  const rows = [];
  let lastDay = null;
  for (const r of compareRows(a, Math.max(0, view.nowIdx))) {
    const day = localDayNumber(r.at, tz);
    if (lastDay !== null && day !== lastDay) rows.push(`<tr class="day-row">${headCells(shortDay(r.at, tz))}</tr>`);
    lastDay = day;
    const tier = spreadTier(r.spread);
    const hour = compact ? hour12At(r.at, tz) : `${shortDay(r.at, tz)} ${hour12At(r.at, tz)}`;
    rows.push(`<tr${r.i === nowRow ? ' class="now"' : ''}><td class="hour num">${esc(hour)}</td>${r.cells.map(cell).join('')}<td class="r num cmp-spread-td${tier ? ` spread-${tier}` : ''}">${r.spread ?? ''}</td></tr>`);
  }
  const first = compareRows(a, Math.max(0, view.nowIdx))[0];
  return `<table class="cmp-table${compact ? ' compact' : ''}"><caption class="visually-hidden">Sustained wind and gust by model, knots</caption><thead><tr>${headCells(compact ? shortDay(first.at, tz) : `Hour (${tzAbbrev(first.at, tz)})`)}</tr></thead><tbody>${rows.join('')}</tbody></table>`;
}

// --- Render ------------------------------------------------------------------

function render(state, opts) {
  const list = state.records.map((r) => forecastOf(r && r.body));
  view.aligned = alignForecasts(list);
  view.now = state.clock();
  view.nowIdx = view.aligned ? (view.now.getTime() - view.aligned.origin.getTime()) / HOUR_MS : 0;
  view.failed = state.records.map((r, k) => !r && state.checked[k]);
  const a = view.aligned;
  const compact = window.innerWidth <= COMPACT_MAX;

  if (a) {
    const f = a.forecasts.find(Boolean);
    $('location').textContent = `${f.location.name || 'Wind Watch'} · model comparison`;
    document.title = `Model comparison — ${f.location.name || 'Wind Watch'}`;
  }
  const keepSel = view.sel;
  renderCharts();
  $('legend').innerHTML = buildLegend();
  installInteraction();

  const table = $('table-card');
  table.classList.toggle('hidden', !a);
  if (a) {
    const n = a.total - Math.max(0, Math.floor(view.nowIdx));
    $('table-caption').textContent = `${n} hours · spread ≥ 5 kn highlighted`;
    $('table-wrap').innerHTML = buildTable(compact);
    installTable(opts);
    const tz = a.forecasts.find(Boolean).location.tz;
    $('footer-right').textContent = `times in ${tzAbbrev(a.origin, tz)}`;
  } else {
    $('footer-right').textContent = state.pending ? 'loading…' : 'No forecasts yet. Needs a connection once.';
  }

  const want = keepSel ?? opts.hover;
  if (want != null && a) setSelection(want);
  else renderReadout();
}

// --- Boot --------------------------------------------------------------------

function layoutKey() {
  return `${window.innerWidth >= WIDE_MIN ? 'wide' : 'narrow'}/${window.innerWidth <= COMPACT_MAX ? 'compact' : 'full'}`;
}

async function main() {
  const opts = readOptions();
  const base = opts.fixture ? '' : apiBase();
  const state = {
    records: COMPARE_MODELS.map(() => null),
    checked: COMPARE_MODELS.map(() => false),
    pending: true,
    clock: () => opts.now || new Date(),
  };
  const draw = () => render(state, opts);

  if (!base) {
    const bodies = await Promise.all(COMPARE_MODELS.map((m) => loadFixture(m).catch(() => null)));
    state.records = bodies.map((body) => (body ? { body } : null));
    state.checked = COMPARE_MODELS.map(() => true);
    state.pending = false;
    // Fixture clock: half an hour into the shared first hour.
    const a = alignForecasts(state.records.map((r) => forecastOf(r && r.body)));
    if (!opts.now && a) state.clock = () => new Date(a.origin.getTime() + 30 * MINUTE_MS);
    draw();
  } else {
    // First paint from cache, then one conditional GET per model in parallel.
    state.records = COMPARE_MODELS.map(readCache);
    if (state.records.some(Boolean)) draw();
    let inFlight = false;
    const check = async () => {
      if (inFlight) return;
      inFlight = true;
      const outcomes = await Promise.all(COMPARE_MODELS.map((m, k) => checkLive(base, m, state.records[k] && state.records[k].etag)));
      outcomes.forEach((o, k) => {
        const next = recordAfterCheck(state.records[k], o);
        state.checked[k] = true;
        if (next) {
          state.records[k] = next;
          writeCache(COMPARE_MODELS[k], next);
        }
      });
      state.pending = false;
      inFlight = false;
      draw();
    };
    await check();
    setInterval(() => { if (document.visibilityState === 'visible') check(); }, CHECK_MS);
    document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') check(); });
    setInterval(draw, MINUTE_MS); // now marker and ages
  }

  let last = layoutKey();
  let raf = 0;
  window.addEventListener('resize', () => {
    if (layoutKey() === last) return;
    last = layoutKey();
    cancelAnimationFrame(raf);
    raf = requestAnimationFrame(draw);
  });
}

main();
