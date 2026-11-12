// Model comparison page (compare.html): pure helpers. Three forecasts of the same
// place (HRRR, RRFS, NBM hourly) are cut to one start hour so hour index i means
// the same clock hour in every chart, then drawn on one x-scale and one knot scale.
import { HOUR_MS, MINUTE_MS, beaufortStep, fillSunDays, hourAt, yDomainMax } from './derive.js';

// Order on the page, top to bottom. `query` is the `?model=` value (HRRR is the default).
// `staleMs`: how old a pull may be before it is flagged, from each model's run cadence
// (HRRR and NBM every hour, RRFS every 6 h).
export const COMPARE_MODELS = [
  { key: 'hrrr', query: null, label: 'HRRR', detail: 'High-Resolution Rapid Refresh · 3 km · new run hourly', staleMs: 90 * MINUTE_MS },
  { key: 'rrfs', query: 'rrfs', label: 'RRFS', detail: 'Rapid Refresh Forecast System · 3 km · new run every 6 h', staleMs: 8 * HOUR_MS },
  { key: 'nbm', query: 'nbm', label: 'NBM', detail: 'National Blend of Models · 2.5 km · hourly to 36 h, then 3-hourly, interpolated', staleMs: 90 * MINUTE_MS },
];

// Chart styles for stacked charts: the main page's geometry, a day band on both
// widths (each chart must name its days), and sparser arrows and labels because
// ~3.5 days share the width the main page gives to two.
export const COMPARE_STYLES = {
  desktop: { W: 1120, H: 210, top: 40, bot: 22, arrowEvery: 3, tickEvery: 3, labelEvery: 6, font: 12, arrowSize: 10, dayBand: true },
  phone: { W: 358, H: 170, top: 34, bot: 16, arrowEvery: 6, tickEvery: 6, labelEvery: 12, font: 10, arrowSize: 8, dayBand: true },
};

// Forecasts (any may be null) → { origin, total, end, yMax, forecasts }.
// origin = the latest `start` among them (hours before it exist only in some models);
// each forecast is sliced to begin there, keeps its own horizon, drops the NBM tail,
// and gets sun days through the common end so shading spans every chart.
// A forecast with no hours left after the origin becomes null. All null → null.
export function alignForecasts(list) {
  const present = list.filter(Boolean);
  if (!present.length) return null;
  const origin = new Date(Math.max(...present.map((f) => f.start.getTime())));
  const sliced = list.map((f) => {
    if (!f) return null;
    const k = Math.round((origin.getTime() - f.start.getTime()) / HOUR_MS);
    const hours = f.hours.slice(k);
    if (!hours.length) return null;
    return { ...f, start: origin, hours, extended: null };
  });
  const kept = sliced.filter(Boolean);
  if (!kept.length) return null;
  const total = Math.max(...kept.map((f) => f.hours.length));
  const end = new Date(origin.getTime() + total * HOUR_MS);
  const forecasts = sliced.map((f) => (f ? { ...f, sun: fillSunDays(f.sun, f.location, origin, end) } : null));
  const yMax = yDomainMax(kept.flatMap((f) => f.hours));
  return { origin, total, end, yMax, forecasts };
}

// One hour across the models: { at, cells: [{ kn, gust, dirFrom, step } | null], spread }.
// spread = max − min sustained among the models that have the hour (null under two).
export function compareHour(aligned, i) {
  const cells = aligned.forecasts.map((f) => {
    const h = f && i >= 0 && i < f.hours.length ? f.hours[i] : null;
    return h ? { kn: h.kn, gust: h.gust, dirFrom: h.dirFrom, step: beaufortStep(h.kn) } : null;
  });
  const kns = cells.filter(Boolean).map((c) => c.kn);
  const spread = kns.length >= 2 ? Math.max(...kns) - Math.min(...kns) : null;
  return { i, at: hourAt(aligned.forecasts.find(Boolean), i), cells, spread };
}

// Every hour from `from` (clamped to 0) to the end of the longest model.
export function compareRows(aligned, from = 0) {
  const rows = [];
  for (let i = Math.max(0, Math.floor(from)); i < aligned.total; i++) rows.push(compareHour(aligned, i));
  return rows;
}

// Disagreement tier for a spread in knots: 'low' (< 5), 'mid' (5–9), 'high' (≥ 10).
export function spreadTier(spread) {
  if (spread == null) return null;
  if (spread >= 10) return 'high';
  if (spread >= 5) return 'mid';
  return 'low';
}

// One model's pull against its own cadence: 'fresh', or 'stale' once it is older
// than a missed run or two (the card's run line turns amber).
export function modelAge(model, forecast, now) {
  return now.getTime() - forecast.fetched.getTime() < model.staleMs ? 'fresh' : 'stale';
}
