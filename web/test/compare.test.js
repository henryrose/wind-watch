// node --test — model comparison page (compare.html): alignment of HRRR / RRFS /
// NBM hourly payloads captured together (fixtures/compare/), the fixed-span chart
// layout, and the per-hour comparison.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import { CHART_STYLES, HOUR_MS, chartLayout, modelLabel, runLabel, toForecast } from '../lib/derive.js';
import { COMPARE_MODELS, COMPARE_STYLES, alignForecasts, compareHour, compareRows, modelAge, spreadTier } from '../lib/compare.js';

const here = dirname(fileURLToPath(import.meta.url));
const load = (key) => JSON.parse(readFileSync(join(here, `../../fixtures/compare/payload-${key}.json`), 'utf8'));
const payloads = Object.fromEntries(COMPARE_MODELS.map((m) => [m.key, load(m.key)]));
const forecasts = () => COMPARE_MODELS.map((m) => toForecast(payloads[m.key]));

test('model labels and run labels follow the payload model', () => {
  assert.equal(modelLabel('ncep_hrrr_conus'), 'HRRR');
  assert.equal(modelLabel('ncep_rrfs_conus'), 'RRFS');
  assert.equal(modelLabel('ncep_nbm_conus'), 'NBM');
  assert.equal(modelLabel(undefined), 'HRRR');
  assert.equal(runLabel(0), 'HRRR 00Z');
  assert.equal(runLabel(6 * 3600, 'ncep_rrfs_conus'), 'RRFS 06Z');
  const [h, r, n] = forecasts();
  assert.match(h.run, /^HRRR \d\dZ$/);
  assert.match(r.run, /^RRFS \d\dZ$/);
  assert.match(n.run, /^NBM \d\dZ$/);
});

test('the fixture models start together; total is the longest, yMax covers every gust', () => {
  const a = alignForecasts(forecasts());
  const lens = a.forecasts.map((f) => f.hours.length);
  assert.deepEqual(lens, [payloads.hrrr.hours, payloads.rrfs.hours, payloads.nbm.hours]);
  assert.equal(a.total, Math.max(...lens));
  assert.equal(a.origin.getTime(), payloads.hrrr.start * 1000);
  assert.equal(a.end.getTime() - a.origin.getTime(), a.total * HOUR_MS);
  const maxGust = Math.max(...a.forecasts.flatMap((f) => f.hours.map((x) => x.gust)));
  assert.ok(a.yMax >= maxGust + 3 && a.yMax % 10 === 0);
  for (const f of a.forecasts) assert.equal(f.extended, null);
  // Sun days run through the common end, so the shortest chart is shaded to the edge.
  const lastRise = Math.max(...a.forecasts[0].sun.map((d) => d.rise.getTime()));
  assert.ok(lastRise > a.end.getTime() - 24 * HOUR_MS);
});

test('an older bake is cut to the newest start; a missing or used-up model is null', () => {
  const late = { ...payloads.hrrr, start: payloads.hrrr.start + 3 * 3600 };
  const [, r, n] = forecasts();
  const a = alignForecasts([toForecast(late), r, null]);
  assert.equal(a.origin.getTime(), late.start * 1000);
  assert.equal(a.forecasts[1].hours.length, payloads.rrfs.hours - 3);
  assert.deepEqual(a.forecasts[1].hours[0], r.hours[3]);
  assert.equal(a.forecasts[2], null);
  // A model whose hours all fall before the origin drops out.
  const gone = { ...payloads.rrfs, start: payloads.hrrr.start - payloads.rrfs.hours * 3600 };
  assert.equal(alignForecasts([toForecast(payloads.hrrr), toForecast(gone), n]).forecasts[1], null);
  assert.equal(alignForecasts([null, null, null]), null);
  void n;
});

test('compareHour lines up hour i across models, with spread', () => {
  const a = alignForecasts(forecasts());
  const c = compareHour(a, 5);
  assert.equal(c.at.getTime(), a.origin.getTime() + 5 * HOUR_MS);
  c.cells.forEach((cell, k) => assert.equal(cell.kn, a.forecasts[k].hours[5].kn));
  const kns = c.cells.map((x) => x.kn);
  assert.equal(c.spread, Math.max(...kns) - Math.min(...kns));
  // Past HRRR's horizon only RRFS and NBM answer.
  const late = compareHour(a, payloads.hrrr.hours + 2);
  assert.equal(late.cells[0], null);
  assert.ok(late.cells[1] && late.cells[2]);
  // Past every model but NBM: one value, no spread.
  const tail = compareHour(a, a.total - 1);
  assert.equal(tail.cells.filter(Boolean).length, 1);
  assert.equal(tail.spread, null);
  assert.equal(compareRows(a, 2.6).length, a.total - 2);
  assert.equal(spreadTier(4), 'low');
  assert.equal(spreadTier(5), 'mid');
  assert.equal(spreadTier(10), 'high');
  assert.equal(spreadTier(null), null);
});

test('fixed-span layout: shared x-scale and knot scale; the edge sits at each model end', () => {
  const a = alignForecasts(forecasts());
  for (const style of Object.values(COMPARE_STYLES)) {
    const layouts = a.forecasts.map((f) => chartLayout(f, style, { nowIdx: 0.5, total: a.total, yMax: a.yMax }));
    for (const [k, L] of layouts.entries()) {
      assert.equal(L.total, a.total);
      assert.equal(L.yMax, a.yMax);
      assert.equal(L.slot, style.W / a.total);
      assert.equal(L.bars.length, a.forecasts[k].hours.length);
      assert.equal(L.edge.x, a.forecasts[k].hours.length * L.slot);
      // Bar i is in the same column in every chart.
      assert.equal(L.bars[3].x, layouts[0].bars[3].x);
    }
    // Ticks continue across the empty space after HRRR's edge.
    const hrrrTicks = layouts[0].ticks.map((t) => t.i);
    assert.ok(Math.max(...hrrrTicks) > payloads.hrrr.hours);
    assert.deepEqual(hrrrTicks, layouts[2].ticks.map((t) => t.i));
  }
});

test('the main page layout is unchanged without the new options', () => {
  const f = toForecast(payloads.hrrr);
  const plain = chartLayout(f, CHART_STYLES.desktop, { nowIdx: 0.5 });
  assert.equal(plain.total, f.hours.length);
  assert.equal(plain.edge.x, CHART_STYLES.desktop.W);
});

test('a pull is stale against its own model cadence', () => {
  const [h, r] = forecasts();
  const at = (f, minutes) => new Date(f.fetched.getTime() + minutes * 60_000);
  assert.equal(modelAge(COMPARE_MODELS[0], h, at(h, 60)), 'fresh');
  assert.equal(modelAge(COMPARE_MODELS[0], h, at(h, 120)), 'stale');
  assert.equal(modelAge(COMPARE_MODELS[1], r, at(r, 300)), 'fresh');
  assert.equal(modelAge(COMPARE_MODELS[1], r, at(r, 9 * 60)), 'stale');
});
