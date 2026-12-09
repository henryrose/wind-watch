// SVG for one chart layout (chart_reference.py::svg via derive.chartLayout).
// Shared by the main page (app.js) and the model comparison page (compare-page.js).
import { SHADE_DAY_ALPHA, SHADE_NIGHT_ALPHA, chartAriaLabel, formatHHMM } from './derive.js';

export const KITE = 'M0,-0.5 L0.38,0.5 L0,0.2 L-0.38,0.5 Z';
export const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export const r2 = (n) => Math.round(n * 100) / 100;
const r4 = (n) => Math.round(n * 10000) / 10000;

// `idPrefix` keeps gradient ids unique when a page holds several charts;
// `ariaLabel` overrides the default description.
export function buildChart(forecast, L, { nbmStale = false, idPrefix = 'ww', ariaLabel = null } = {}) {
  const tz = forecast.location.tz;
  const out = [];
  const { W, H, top, plotH, plotBottom, font } = L;
  const nbmCls = (m) => (m === 'NBM' ? ' nbm' : '');

  // Shading: one rect per scheme with a horizontal gradient from the twilight
  // stops; CSS shows the white-by-day one in dark and the black-by-night one
  // in light.
  const gradient = (id, color, alphaOf) =>
    `<linearGradient id="${id}" x1="0" y1="0" x2="1" y2="0">${L.stops
      .map((s) => `<stop offset="${r4(s.offset)}" stop-color="${color}" stop-opacity="${r4(alphaOf(s.value))}"/>`)
      .join('')}</linearGradient>`;
  out.push(`<defs>${gradient(`${idPrefix}-shade-day`, '#FFFFFF', (v) => SHADE_DAY_ALPHA * v)}${gradient(`${idPrefix}-shade-night`, '#000000', (v) => SHADE_NIGHT_ALPHA * (1 - v))}</defs>`);
  out.push(`<rect class="shade shade-day" x="0" y="${top}" width="${W}" height="${plotH}" fill="url(#${idPrefix}-shade-day)"/>`);
  out.push(`<rect class="shade shade-night" x="0" y="${top}" width="${W}" height="${plotH}" fill="url(#${idPrefix}-shade-night)"/>`);

  // NBM region tint (7 d), under everything else.
  if (L.seam) {
    const r = L.seam.region;
    out.push(`<rect class="nbm-tint nbm" x="${r2(r.x)}" y="${r.y}" width="${r2(r.w)}" height="${r2(r.h)}"/>`);
  }

  // Gridlines every 10 kn below ymax; labels right-aligned inside the plot.
  for (const g of L.grid) {
    out.push(`<line class="grid" x1="0" x2="${W}" y1="${r2(g.y)}" y2="${r2(g.y)}"/>`);
    out.push(`<text class="grid-label" x="${g.labelX}" y="${r2(g.labelY)}" text-anchor="end" font-size="${font - 1}">${g.v}</text>`);
  }

  // Sun markers on the plot's top edge: sunrise filled r 3, sunset ring r 2.25.
  for (const s of L.sun) {
    const title = `<title>${s.kind === 'rise' ? 'sunrise' : 'sunset'} ${formatHHMM(s.at, tz)}</title>`;
    out.push(s.kind === 'rise'
      ? `<circle class="sun sun-rise" cx="${r2(s.x)}" cy="${s.y}" r="3">${title}</circle>`
      : `<circle class="sun sun-set" cx="${r2(s.x)}" cy="${s.y}" r="2.25">${title}</circle>`);
  }

  // Bars (sustained), Beaufort-stepped fill; 10+ gets the inset stroke; NBM 70 %.
  for (const b of L.bars) {
    out.push(`<rect class="bar bft-${b.token}${nbmCls(b.model)}" data-i="${b.i}" x="${r2(b.x)}" y="${r2(b.y)}" width="${r2(b.w)}" height="${r2(b.h)}" rx="1.5"/>`);
    if (b.step >= 10) {
      out.push(`<rect class="bar-inset${nbmCls(b.model)}" x="${r2(b.x + 1)}" y="${r2(b.y + 1)}" width="${r2(b.w - 2)}" height="${r2(Math.max(0, b.h - 2))}" rx="1"/>`);
    }
  }

  // Hover / keyboard selection layer (filled by setSelection).
  out.push('<g class="sel"></g>');

  // Gust polyline through cap centres (solid on HRRR, dashed 4/3 at 60 % on
  // NBM, not joined across the seam), then caps (bar + 2 wide).
  const line = (pts, cls) => (pts.length ? `<polyline class="${cls}" points="${pts.map((g) => `${r2(g.x)},${r2(g.y)}`).join(' ')}"/>` : '');
  out.push(line(L.gust.filter((g) => g.model !== 'NBM'), 'gust-line'));
  out.push(line(L.gust.filter((g) => g.model === 'NBM'), 'gust-line gust-nbm nbm'));
  for (const g of L.gust) {
    out.push(`<line class="gust-cap${nbmCls(g.model)}" x1="${r2(g.x - g.capW / 2)}" x2="${r2(g.x + g.capW / 2)}" y1="${r2(g.y)}" y2="${r2(g.y)}"/>`);
  }

  // Arrows in the bottom inset, pointing TO.
  for (const a of L.arrows) {
    out.push(`<path class="arrow${nbmCls(a.model)}" d="${KITE}" transform="translate(${r2(a.x)} ${r2(a.y)}) rotate(${a.rot}) scale(${L.arrowSize})"/>`);
  }

  // Time ticks and 12-hour labels below the arrow row (48 h).
  for (const t of L.ticks) {
    out.push(`<line class="tick" x1="${r2(t.x)}" x2="${r2(t.x)}" y1="${r2(t.y1)}" y2="${r2(t.y2)}"/>`);
  }
  for (const l of L.labels) {
    out.push(`<text class="tick-label" x="${r2(l.x)}" y="${l.y}" text-anchor="middle" font-size="${font}">${l.text}</text>`);
  }

  // Days: 48 h names in the band above the plot; 7 d names centred per day on
  // the bottom axis. Dotted divider at each midnight.
  for (const d of L.days) {
    if (d.divider) out.push(`<line class="day-divider" x1="${r2(d.divider.x)}" x2="${r2(d.divider.x)}" y1="${d.divider.y1}" y2="${r2(d.divider.y2)}"/>`);
    if (d.hidden) continue;
    out.push(d.bottom
      ? `<text class="day-label day-label-bottom" x="${r2(d.labelX)}" y="${d.labelY}" text-anchor="middle" font-size="${font}">${d.name}</text>`
      : `<text class="day-label" x="${r2(d.labelX)}" y="${d.labelY}" font-size="${font}">${d.name}</text>`);
  }

  // Model seam (7 d): the HRRR-edge rule, `HRRR` left, `NBM · 3-hourly` right.
  if (L.seam) {
    const s = L.seam;
    out.push(`<line class="edge-rule" x1="${r2(s.x)}" x2="${r2(s.x)}" y1="${s.y1}" y2="${r2(s.y2)}"/>`);
    out.push(`<text class="edge-label" x="${r2(s.left.x)}" y="${s.labelY}" text-anchor="end" font-size="${font}">${s.left.text}</text>`);
    out.push(`<text class="seam-label nbm" x="${r2(s.right.x)}" y="${s.labelY}" font-size="${font}">${esc(s.right.text)}</text>`);
  }

  // Now marker (only when inside the plotted range).
  if (L.now) {
    out.push(`<line class="now-rule" x1="${r2(L.now.x)}" x2="${r2(L.now.x)}" y1="${L.now.y1}" y2="${r2(L.now.y2)}"/>`);
    out.push(`<text class="now-label" x="${r2(L.now.labelX)}" y="${L.now.labelY}" font-size="${font}">${L.now.text}</text>`);
  }

  // Edge: the chart ends where the forecast ends.
  out.push(`<line class="edge-rule" x1="${r2(L.edge.x)}" x2="${r2(L.edge.x)}" y1="${L.edge.y1}" y2="${r2(L.edge.y2)}"/>`);
  out.push(`<text class="edge-label" x="${r2(L.edge.labelX)}" y="${L.edge.labelY}" text-anchor="end" font-size="${font}">${esc(L.edge.text)}</text>`);

  // Sky band (§12b): 14 high above everything, same x-scale, 3-h cells, rain
  // ticks hanging from its bottom edge. The chart below shifts down by skyH.
  let sky = '';
  if (L.sky.length) {
    const cells = L.sky.map((c) =>
      `<rect class="sky-cell sky-${c.tone}${nbmCls(c.model)}" x="${r2(c.x)}" y="${c.y}" width="${r2(c.w)}" height="${c.h}" rx="2"/>` +
      c.ticks.map((t) => `<line class="sky-rain${nbmCls(c.model)}" x1="${r2(t.x)}" x2="${r2(t.x)}" y1="${t.y1}" y2="${t.y2}"/>`).join(''));
    sky = `<g class="sky" aria-hidden="true">${cells.join('')}</g>`;
  }
  const body = L.skyH ? `${sky}<g transform="translate(0 ${L.skyH})">${out.join('')}</g>` : out.join('');
  const cls = `chart range-${L.range}${nbmStale ? ' nbm-stale' : ''}`;
  return `<svg class="${cls}" viewBox="0 0 ${W} ${H + L.skyH}" role="img" tabindex="0" aria-label="${esc(ariaLabel ?? chartAriaLabel(forecast, L.range))}">${body}</svg>`;
}
