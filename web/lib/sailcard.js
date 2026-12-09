// Sail Replays — the card, as pure functions (docs/design/sail-replays/HANDOFF.md §1–2).
// A port of reference/generators/sailcard.py + sailcard2.py. Runs in the browser and in Node:
// the build script (tools/build-sails.mjs) uses it for trimming, stats and thumbnails, the
// pages use it to draw the still and the replay skeleton. No DOM here; lib/replay.js animates.
//
// A sail ("detail" shape, what text2sail's GET /api/sails/<id> will return):
//   { id, user, boat, no, start (ISO, first fix), dur (s), tz, venue, lat0,
//     pts: [[lat, lon, kt, headingDeg, t (s from start), nm (cumulative from start)], …]  ← ends already hidden
//     topBefore (kt, max speed inside the hidden start), man: [{type, t}] | null (null = no maneuver data),
//     max: {t, kt}, stats: {dist, top, mins, tacks, gybes}, wind: {dir, lo, hi, station} | null }

export const W = 1080, H = 1080, PAD = 56;
export const ID_Y = 118;
export const TRACK_TOP = 230, TRACK_BOT = 820;
export const TRACE_TOP = 846, TRACE_BOT = 906;
export const STATS_Y = 950;
export const DUR = 14, T0 = 0.6, T1 = 11.6;
export const MAX_KT = 9;
export const HIDE_RADIUS_M = 100;

export const TXT = "-apple-system, 'SF Pro Text', Inter, system-ui, sans-serif";
export const RND = "-apple-system, 'SF Pro Rounded', ui-rounded, Inter, system-ui, sans-serif";
export const C = {
  ground: '#0B0E12', card: '#171C23', hair: '#2A2F36',
  ink: '#FFFFFF', body: '#C7CED8', sec: '#9AA4B1', dis: '#5C6B7A',
  gybe: '#EC5A2A', link: '#9BB7D4',
};
export const RAMP = ['#4FA3D8', '#3FC2A0', '#8DD44A', '#F2D13D', '#F59A2B']; // 0 → 9 kt

const RAMP_RGB = RAMP.map(h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16)));
const hex2 = v => v.toString(16).padStart(2, '0');

/** Speed ramp, RGB-linear between stops, clamped to 0…9 kt (above 9 stays amber). */
export function speedColor(kt) {
  const x = Math.max(0, Math.min(1, kt / MAX_KT)) * (RAMP.length - 1);
  const i = Math.min(RAMP.length - 2, Math.floor(x)), f = x - i;
  const a = RAMP_RGB[i], b = RAMP_RGB[i + 1];
  return '#' + a.map((v, k) => hex2(Math.round(v + (b[k] - v) * f))).join('');
}

/** Metres between two [lat, lon, …] points, equirectangular (as the generators). */
export function distM(a, b) {
  const k = 111320;
  const dy = (b[0] - a[0]) * k, dx = (b[1] - a[1]) * k * Math.cos(a[0] * Math.PI / 180);
  return Math.hypot(dx, dy);
}

/** Hide ends: [i0, i1] after dropping fixes within `radius` m of the first fix (start) and the last (finish). */
export function trimEnds(pts, radius = HIDE_RADIUS_M) {
  let i0 = 0;
  while (i0 < pts.length && distM(pts[0], pts[i0]) < radius) i0++;
  let i1 = pts.length - 1;
  while (i1 > i0 && distM(pts[pts.length - 1], pts[i1]) < radius) i1--;
  if (i0 >= pts.length) return [0, pts.length - 1]; // never left the dock: draw it all
  return [i0, i1];
}

const POINTS = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW'];
export const compass = deg => POINTS[Math.floor((((deg + 11.25) % 360) + 360) % 360 / 22.5)];

/** Project [lat, lon] into a box (equirectangular, aspect kept, centred). */
export function fit(pts, lat0, box) {
  const kx = 111320 * Math.cos(lat0 * Math.PI / 180), ky = 111320;
  const xs = pts.map(p => p[1] * kx), ys = pts.map(p => -p[0] * ky);
  const minx = Math.min(...xs), maxx = Math.max(...xs), miny = Math.min(...ys), maxy = Math.max(...ys);
  const sc = Math.min(box.w / Math.max(1, maxx - minx), box.h / Math.max(1, maxy - miny));
  const ox = box.x + (box.w - (maxx - minx) * sc) / 2, oy = box.y + (box.h - (maxy - miny) * sc) / 2;
  const r1 = v => Math.round(v * 10) / 10;
  const at = (lat, lon) => [ox + (lon * kx - minx) * sc, oy + (-lat * ky - miny) * sc];
  const inv = (x, y) => [-((y - oy) / sc + miny) / ky, ((x - ox) / sc + minx) / kx];
  return { xy: pts.map((_, i) => [r1(ox + (xs[i] - minx) * sc), r1(oy + (ys[i] - miny) * sc)]), sc, at, inv };
}

// ---- shoreline (land behind the track) ------------------------------------------------------
// s.shore = { src, land: [[ring of [lat, lon]] …], coast: [[line of [lat, lon]] …] } | absent. Land is filled nonzero:
// neighbouring chart cells overlap, and even–odd would punch holes where they do (holes wind the other way).
// Baked once per sail by tools/build-shore.mjs from NOAA ENC (public domain), clipped to the
// band and simplified to ~2 px at card scale. Land one step up from ground, no stroke on the fill
// (ENC cells meet at seams), coastline + breakwaters as a hairline, band edges fade out.

/** Card px of the area land may be drawn in: full width, the track band plus 20 px each side. */
export const SHORE_BAND = { x: 0, y: TRACK_TOP - 20, w: W, h: TRACK_BOT - TRACK_TOP + 40 };
export const SHORE = { land: C.card, coast: '#323A45' };

/** [south, west, north, east] of what the band shows, for baking (needs geo from geometry()). */
export function shoreBounds(geo) {
  const [n, w] = geo.inv(SHORE_BAND.x, SHORE_BAND.y), [s, e] = geo.inv(SHORE_BAND.x + SHORE_BAND.w, SHORE_BAND.y + SHORE_BAND.h);
  return [s, w, n, e];
}

/** The shore layer as SVG (empty string when the sail has none). `id` keeps mask ids unique per page. */
export function shoreSVG(shore, geo, id = '') {
  if (!shore || (!shore.land?.length && !shore.coast?.length)) return '';
  const d = (ls, close) => ls.map(l => 'M' + l.map(([la, lo]) => geo.at(la, lo).map(v => Math.round(v)).join(' ')).join('L') + (close ? 'Z' : '')).join('');
  const { x, y, w, h } = SHORE_BAND, m = `shf${id}`;
  return `<defs><linearGradient id="${m}g" x1="0" y1="${y}" x2="0" y2="${y + h}" gradientUnits="userSpaceOnUse">` +
    `<stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset="0.14" stop-color="#fff"/><stop offset="0.86" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>` +
    `<mask id="${m}" maskUnits="userSpaceOnUse" x="${x}" y="${y}" width="${w}" height="${h}"><rect x="${x}" y="${y}" width="${w}" height="${h}" fill="url(#${m}g)"/></mask></defs>` +
    `<g id="shore" mask="url(#${m})">` +
    (shore.land?.length ? `<path d="${d(shore.land, true)}" fill="${SHORE.land}" fill-rule="nonzero" stroke="${SHORE.land}" stroke-width="1.5" stroke-linejoin="round"/>` : '') +
    (shore.coast?.length ? `<path d="${d(shore.coast, false)}" fill="none" stroke="${SHORE.coast}" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>` : '') +
    `</g>`;
}

/** Card geometry: the track band 230–820 with a 20 px inset. */
export function geometry(sail) {
  const box = { x: PAD + 20, y: TRACK_TOP + 20, w: W - 2 * PAD - 40, h: TRACK_BOT - TRACK_TOP - 40 };
  return fit(sail.pts, sail.lat0 ?? mean(sail.pts.map(p => p[0])), box);
}
const mean = a => a.reduce((s, v) => s + v, 0) / a.length;

/** Index of the last fix at or before `t` seconds, clamped to the drawn track. */
export function indexAt(pts, t) {
  if (t <= pts[0][4]) return 0;
  let lo = 0, hi = pts.length - 1;
  if (t >= pts[hi][4]) return hi;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (pts[m][4] <= t) lo = m; else hi = m; }
  return lo;
}

// ---- words ---------------------------------------------------------------------------------

const parts = (iso, tz, opts) => Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone: tz, ...opts })
  .formatToParts(new Date(iso)).map(p => [p.type, p.value]));

/** `11:04 am` */
export function clock(iso, tz, plusSec = 0) {
  const d = new Date(Date.parse(iso) + plusSec * 1000).toISOString();
  const p = parts(d, tz, { hour: 'numeric', minute: '2-digit', hour12: true });
  return `${p.hour}:${p.minute} ${p.dayPeriod.toLowerCase()}`;
}
/** `Sat 5 Dec 2026` (year: false → `Sat 5 Dec`) */
export function day(iso, tz, year = true) {
  const p = parts(iso, tz, { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric' });
  return `${p.weekday} ${p.day} ${p.month}${year ? ' ' + p.year : ''}`;
}
export const headerLine = s => `${day(s.start, s.tz)} · ${clock(s.start, s.tz)} · ${s.venue}`;
export const windLine = w => w ? `wind ${compass(w.dir)} ${w.lo}–${w.hi} kt` : '';
export const hasManeuvers = s => Array.isArray(s.man);

/** The tiles, in order. Sails without maneuver data drop tacks and gybes (HANDOFF §6). */
export function tiles(s) {
  const t = [['dist', 'DISTANCE', s.stats.dist.toFixed(1), 'nm'], ['top', 'TOP SPEED', s.stats.top.toFixed(1), 'kt'],
    ['time', 'TIME', String(s.stats.mins), 'min']];
  if (hasManeuvers(s)) t.push(['tacks', 'TACKS', String(s.stats.tacks), ''], ['gybes', 'GYBES', String(s.stats.gybes), '']);
  return t;
}

const esc = v => String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

// ---- brand ---------------------------------------------------------------------------------

/** The app icon (brand_icon.py, "Wake"), full tier at ≥ 48 px, small tier below. */
export function icon(size, idSuffix = '') {
  const full = size >= 48;
  const [cx, cy, s, sw, st] = full
    ? [115.2, 101.8, 46, 11, [[-22, 58, 80, '#4FA3D8'], [0, 58, 92, '#3FC2A0'], [22, 58, 84, '#8DD44A']]]
    : [116.8, 102.2, 50, 18, [[-16, 62, 86, '#4FA3D8'], [16, 62, 92, '#8DD44A']]];
  const lines = st.map(([x, a, b, c]) => `<line x1="${x}" x2="${x}" y1="${a}" y2="${b}" stroke="${c}" stroke-width="${sw}" stroke-linecap="round"/>`).join('');
  const id = `wk${size}${idSuffix}`;
  return `<svg width="${size}" height="${size}" viewBox="0 0 180 180" aria-hidden="true"><defs><clipPath id="${id}"><rect width="180" height="180" rx="40"/></clipPath></defs>` +
    `<g clip-path="url(#${id})"><rect width="180" height="180" fill="${C.ground}"/></g>` +
    `<g transform="translate(${cx},${cy}) rotate(103)">${lines}<path d="M0,${-s} L${+(s * 0.75).toFixed(1)},${s} L0,${+(s * 0.4).toFixed(1)} L${-(s * 0.75).toFixed(1)},${s} Z" fill="#FFFFFF"/></g></svg>`;
}

// ---- the card ------------------------------------------------------------------------------

/**
 * The card as one SVG string. `still: true` draws everything (the last frame of the replay);
 * `still: false` leaves the track, dots, trace and ticks empty for lib/replay.js and zeroes the tiles.
 * Element ids match the reference replay: live, furn, halo, ink, dots, top, boat, boath, tr, trt, ph, v-*.
 */
export function cardSVG(s, { still = true, geo = geometry(s), width = W, label = true } = {}) {
  const P = geo.xy, pts = s.pts, n = pts.length - 1;
  const tStart = pts[0][4], tEnd = pts[n][4] || 1;
  const tx = t => PAD + (t - tStart) / Math.max(1, tEnd - tStart) * (W - 2 * PAD);
  const ty = kt => TRACE_BOT - Math.max(0, Math.min(1, kt / MAX_KT)) * (TRACE_BOT - TRACE_TOP);
  const lockX = W - PAD - 44 - 14 - 182;
  const bar = 500 * geo.sc, nx = PAD + 10, ny = TRACK_BOT - 10;
  const aria = `Sail Replay: ${[s.user, s.boat].filter(Boolean).join(', ')}, ${day(s.start, s.tz)}, ${s.venue}`;
  const ident = [];
  if (s.user) ident.push(esc(s.user));
  if (s.boat) ident.push(`<tspan font-family="${TXT}" font-size="30" font-weight="600" letter-spacing="0" fill="${C.sec}"${s.user ? ' dx="18"' : ''}>${esc(s.boat)}</tspan>`);
  if (s.no && (s.user || s.boat)) ident.push(`<tspan font-family="${TXT}" font-size="30" font-weight="500" letter-spacing="0" fill="${C.dis}" dx="10">· ${esc(s.no)}</tspan>`);
  const o = [
    `<svg id="card" xmlns="http://www.w3.org/2000/svg" width="${width}" height="${width}" viewBox="0 0 ${W} ${H}" font-family="${TXT}"${label ? ` role="img" aria-label="${esc(aria)}"` : ' aria-hidden="true"'}>`,
    `<rect width="${W}" height="${H}" fill="${C.ground}"/>`,
    shoreSVG(s.shore, geo, s.id || ''),
    `<text x="${PAD}" y="${PAD + 26}" font-size="26" font-weight="600" fill="${C.sec}">${esc(headerLine(s))}</text>`,
    `<g transform="translate(${lockX},${PAD - 6})">${icon(44, s.id || '')}<text x="58" y="33" font-family="${RND}" font-size="32" font-weight="800" letter-spacing="-0.03em" fill="${C.ink}">Wind<tspan font-weight="500" fill="${C.sec}"> Watch</tspan></text></g>`,
    `<text x="${PAD - 2}" y="${ID_Y + 46}" font-family="${RND}" font-size="48" font-weight="800" letter-spacing="-0.03em" fill="${C.ink}">${ident.join('')}</text>`,
    `<text id="live" x="${W - PAD}" y="${ID_Y + 46}" text-anchor="end" font-size="30" font-weight="600" fill="${C.body}" style="font-variant-numeric: tabular-nums" opacity="0">${clock(s.start, s.tz, tStart)} · ${pts[0][2].toFixed(1)} kt</text>`,
    `<g id="furn">`,
    `<line x1="${nx}" y1="${ny}" x2="${(nx + bar).toFixed(1)}" y2="${ny}" stroke="${C.sec}" stroke-width="2"/><line x1="${nx}" y1="${ny - 6}" x2="${nx}" y2="${ny + 6}" stroke="${C.sec}" stroke-width="2"/><line x1="${(nx + bar).toFixed(1)}" y1="${ny - 6}" x2="${(nx + bar).toFixed(1)}" y2="${ny + 6}" stroke="${C.sec}" stroke-width="2"/>`,
    `<text x="${(nx + bar / 2).toFixed(1)}" y="${ny - 10}" text-anchor="middle" font-size="18" font-weight="600" fill="${C.sec}">500 m</text>`,
    `<g transform="translate(${W - PAD - 22},${TRACK_TOP + 16})"><path d="M0,-16 L8,10 L0,5 L-8,10 Z" fill="${C.sec}"/><text x="0" y="30" text-anchor="middle" font-size="16" font-weight="700" fill="${C.sec}">N</text></g>`,
  ];
  if (s.wind) {
    o.push(`<g transform="translate(${W - PAD - 22},${TRACK_TOP + 96}) rotate(${(s.wind.dir + 180) % 360})"><path d="M0,-18 L11,18 L0,10 L-11,18 Z" fill="${C.ink}"/></g>`,
      `<text x="${W - PAD - 44}" y="${TRACK_TOP + 102}" text-anchor="end" font-size="22" font-weight="600" fill="${C.body}">${windLine(s.wind)}</text>`);
  }
  o.push('</g><g id="halo">');
  if (still) for (let i = 0; i < n; i++) o.push(`<line x1="${P[i][0]}" y1="${P[i][1]}" x2="${P[i + 1][0]}" y2="${P[i + 1][1]}" stroke="${C.ground}" stroke-width="13" stroke-linecap="round"/>`);
  o.push('</g><g id="ink">');
  if (still) for (let i = 0; i < n; i++) o.push(`<line x1="${P[i][0]}" y1="${P[i][1]}" x2="${P[i + 1][0]}" y2="${P[i + 1][1]}" stroke="${speedColor((pts[i][2] + pts[i + 1][2]) / 2)}" stroke-width="7" stroke-linecap="round"/>`);
  o.push('</g><g id="dots">');
  const man = maneuvers(s);
  if (still) for (const m of man) o.push(`<circle cx="${P[m.i][0]}" cy="${P[m.i][1]}" r="8" fill="${m.type === 'tack' ? C.ink : C.gybe}" stroke="${C.ground}" stroke-width="3"/>`);
  o.push('</g>');
  const im = indexAt(pts, s.max.t), [mx, my] = P[im];
  const r1 = v => Math.round(v * 10) / 10;
  o.push(`<g id="top" opacity="${still ? 1 : 0}"><circle cx="${mx}" cy="${my}" r="9" fill="${C.ground}" stroke="${C.ink}" stroke-width="3"/><line x1="${r1(mx - 7)}" y1="${r1(my - 7)}" x2="${r1(mx - 116)}" y2="${r1(my - 86)}" stroke="${C.ink}" stroke-width="2" stroke-opacity="0.7"/><text x="${r1(mx - 120)}" y="${r1(my - 96)}" text-anchor="end" font-family="${RND}" font-size="30" font-weight="800" fill="${C.ink}">${s.max.kt.toFixed(1)}<tspan font-family="${TXT}" font-size="20" font-weight="600" fill="${C.sec}"> kt top</tspan></text></g>`);
  o.push(`<g id="boat" opacity="0"><circle r="11" fill="${C.ink}" stroke="${C.ground}" stroke-width="3"/><path id="boath" d="M0,-20 L5,-9 L-5,-9 Z" fill="${C.ink}"/></g>`);
  o.push(`<g id="trace"><line x1="${PAD}" y1="${TRACE_BOT}" x2="${W - PAD}" y2="${TRACE_BOT}" stroke="${C.hair}" stroke-width="1.5"/>` +
    `<text x="${PAD}" y="${TRACE_TOP - 6}" font-size="16" font-weight="700" letter-spacing="0.08em" fill="${C.sec}">SPEED</text>` +
    `<text x="${W - PAD}" y="${TRACE_TOP - 6}" text-anchor="end" font-size="16" font-weight="600" fill="${C.dis}">0–9 kt · ${clock(s.start, s.tz).split(' ')[0]} → ${clock(s.start, s.tz, s.dur).split(' ')[0]}</text><g id="tr">`);
  if (still) for (let i = 0; i < n; i++) o.push(`<line x1="${tx(pts[i][4]).toFixed(1)}" y1="${ty(pts[i][2]).toFixed(1)}" x2="${tx(pts[i + 1][4]).toFixed(1)}" y2="${ty(pts[i + 1][2]).toFixed(1)}" stroke="${speedColor((pts[i][2] + pts[i + 1][2]) / 2)}" stroke-width="3" stroke-linecap="round"/>`);
  o.push('</g><g id="trt">');
  if (still) for (const m of man) o.push(`<line x1="${tx(pts[m.i][4]).toFixed(1)}" x2="${tx(pts[m.i][4]).toFixed(1)}" y1="${TRACE_TOP - 2}" y2="${TRACE_TOP + 8}" stroke="${m.type === 'tack' ? C.ink : C.gybe}" stroke-width="2"/>`);
  o.push(`</g><line id="ph" y1="${TRACE_TOP}" y2="${TRACE_BOT}" stroke="${C.ink}" stroke-width="2" opacity="0"/></g>`);
  const cw = (W - 2 * PAD) / 5; // five-tile grid; sails without maneuvers keep the first three slots
  o.push(`<g id="stats" style="font-variant-numeric: tabular-nums"><line x1="${PAD}" y1="${STATS_Y - 22}" x2="${W - PAD}" y2="${STATS_Y - 22}" stroke="${C.hair}" stroke-width="1.5"/>`);
  tiles(s).forEach(([sid, lab, val, unit], k) => {
    const x = Math.round(PAD + k * cw);
    const v = still ? val : (sid === 'dist' || sid === 'top' ? '0.0' : '0');
    o.push(`<text x="${x}" y="${STATS_Y + 18}" font-size="18" font-weight="700" letter-spacing="0.08em" fill="${C.sec}">${lab}</text><text x="${x}" y="${STATS_Y + 72}" font-family="${RND}" font-size="52" font-weight="800" letter-spacing="-0.02em" fill="${C.ink}"><tspan id="v-${sid}">${v}</tspan>${unit ? `<tspan font-family="${TXT}" font-size="22" font-weight="600" fill="${C.sec}" dx="6">${unit}</tspan>` : ''}</text>`);
  });
  o.push('</g></svg>');
  return o.join('\n');
}

/** Tacks and gybes with the drawn index each one pops at (clamped into the drawn track). */
export function maneuvers(s) {
  if (!hasManeuvers(s)) return [];
  return s.man.filter(m => m.type === 'tack' || m.type === 'gybe').map(m => ({ ...m, i: indexAt(s.pts, m.t) }));
}

/**
 * What the replay shows at `a` seconds (0…DUR) — a pure frame model, so the web (lib/replay.js),
 * the frame renderer and the Swift port agree. `idx` = fixes drawn so far (segments 0…idx-1).
 */
export function frameAt(s, a) {
  a = Math.max(0, Math.min(DUR, a));
  const pts = s.pts, n = pts.length - 1;
  const f = Math.max(0, Math.min(1, (a - T0) / (T1 - T0)));
  const tStart = pts[0][4], tEnd = pts[n][4];
  const idx = f >= 1 ? n : indexAt(pts, tStart + f * (tEnd - tStart));
  const man = maneuvers(s);
  let tacks = 0, gybes = 0;
  for (const m of man) if (m.i <= idx) { if (m.type === 'tack') tacks++; else gybes++; }
  let top = s.topBefore || 0;
  for (let i = 0; i <= idx; i++) top = Math.max(top, pts[i][2]);
  const playing = f > 0 && f < 1;
  const cur = pts[idx];
  const stats = f >= 1
    ? { dist: s.stats.dist.toFixed(1), top: s.stats.top.toFixed(1), time: String(s.stats.mins), tacks: String(s.stats.tacks), gybes: String(s.stats.gybes) }
    : f <= 0 ? { dist: '0.0', top: '0.0', time: '0', tacks: '0', gybes: '0' }
      : { dist: cur[5].toFixed(1), top: top.toFixed(1), time: String(Math.round(cur[4] / 60)), tacks: String(tacks), gybes: String(gybes) };
  return {
    f, idx, playing, drawn: f <= 0 ? 0 : idx, // segments visible
    furn: Math.min(1, a / 0.5),
    live: playing ? `${clock(s.start, s.tz, cur[4])} · ${cur[2].toFixed(1)} kt` : null,
    boat: playing ? { i: idx, heading: cur[3] } : null,
    traceX: PAD + (cur[4] - tStart) / Math.max(1, tEnd - tStart) * (W - 2 * PAD),
    top: idx >= indexAt(pts, s.max.t) && f > 0,
    dots: man.map(m => m.i <= idx && f > 0),
    stats,
  };
}

// ---- thumbnails (HANDOFF §3) ---------------------------------------------------------------

/** Speed-coloured track, ends already hidden, ≤ 400 segments, 12 % padding, inline SVG. */
export function thumbSVG(pts, { size = 120, stroke = 2.5, bg = C.card, radius = 10, lat0 } = {}) {
  const pad = size * 0.12, a = size - 2 * pad;
  const { xy } = fit(pts, lat0 ?? mean(pts.map(p => p[0])), { x: pad, y: pad, w: a, h: a });
  const st = Math.max(1, Math.floor((pts.length - 1) / 400));
  const idx = []; for (let i = 0; i < pts.length - 1; i += st) idx.push(i); idx.push(pts.length - 1);
  // One path per colour (speed in 0.5 kt steps), segments as M/L pairs joined into runs: ~3 KB inline.
  const paths = new Map();
  let prevQ = -1, prevEnd = -1;
  for (let k = 0; k < idx.length - 1; k++) {
    const p = idx[k], q = idx[k + 1];
    const kt = Math.min(MAX_KT, Math.round((pts[p][2] + pts[q][2]) / 2 * 2) / 2);
    const c = speedColor(kt);
    const run = prevQ === kt && prevEnd === p;
    paths.set(c, (paths.get(c) || '') + (run ? '' : `M${xy[p][0]} ${xy[p][1]}`) + `L${xy[q][0]} ${xy[q][1]}`);
    prevQ = kt; prevEnd = q;
  }
  const o = [`<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" aria-hidden="true" style="display:block"><rect width="${size}" height="${size}" rx="${radius}" fill="${bg}"/><g fill="none" stroke-width="${stroke}" stroke-linecap="round" stroke-linejoin="round">`];
  for (const [c, d] of paths) o.push(`<path stroke="${c}" d="${d}"/>`);
  o.push('</g>');
  return o.join('') + '</svg>';
}
