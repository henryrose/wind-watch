// Sail Replays — the 14 s replay over a card skeleton (HANDOFF §2). Browser only.
// mount(svg, sail) fills the skeleton cardSVG(sail, {still:false}) drew and returns
// { seek(seconds), play(onEnd), stop() }. seek is pure in `a`: any order of calls gives the same
// frame, which is what the MP4 renderer (tools/render-sails.mjs) and the Swift port rely on.
import { geometry, speedColor, frameAt, maneuvers, indexAt, PAD, W, TRACE_TOP, TRACE_BOT, MAX_KT, DUR, C } from './sailcard.js';

const NS = 'http://www.w3.org/2000/svg';
const el = (n, a) => { const e = document.createElementNS(NS, n); for (const k in a) e.setAttribute(k, a[k]); return e; };

export function mount(svg, s) {
  const $ = id => svg.querySelector('#' + id);
  const P = geometry(s).xy, pts = s.pts, n = pts.length - 1;
  const tStart = pts[0][4], tEnd = pts[n][4] || 1;
  const tx = t => PAD + (t - tStart) / Math.max(1, tEnd - tStart) * (W - 2 * PAD);
  const ty = kt => TRACE_BOT - Math.max(0, Math.min(1, kt / MAX_KT)) * (TRACE_BOT - TRACE_TOP);
  const halo = $('halo'), ink = $('ink'), dots = $('dots'), tr = $('tr'), trt = $('trt');
  for (const g of [halo, ink, dots, tr, trt]) g.replaceChildren();
  const segs = [];
  for (let i = 0; i < n; i++) {
    const c = speedColor((pts[i][2] + pts[i + 1][2]) / 2);
    const h = el('line', { x1: P[i][0], y1: P[i][1], x2: P[i + 1][0], y2: P[i + 1][1], stroke: C.ground, 'stroke-width': 13, 'stroke-linecap': 'round' });
    const l = el('line', { x1: P[i][0], y1: P[i][1], x2: P[i + 1][0], y2: P[i + 1][1], stroke: c, 'stroke-width': 7, 'stroke-linecap': 'round' });
    const t = el('line', { x1: tx(pts[i][4]).toFixed(1), y1: ty(pts[i][2]).toFixed(1), x2: tx(pts[i + 1][4]).toFixed(1), y2: ty(pts[i + 1][2]).toFixed(1), stroke: c, 'stroke-width': 3, 'stroke-linecap': 'round' });
    halo.appendChild(h); ink.appendChild(l); tr.appendChild(t);
    segs.push([h, l, t]);
  }
  const dotEls = maneuvers(s).map(m => {
    const col = m.type === 'tack' ? C.ink : C.gybe;
    const d = el('circle', { cx: P[m.i][0], cy: P[m.i][1], r: 8, fill: col, stroke: C.ground, 'stroke-width': 3 });
    const k = el('line', { x1: tx(pts[m.i][4]).toFixed(1), x2: tx(pts[m.i][4]).toFixed(1), y1: TRACE_TOP - 2, y2: TRACE_TOP + 8, stroke: col, 'stroke-width': 2 });
    dots.appendChild(d); trt.appendChild(k);
    return [d, k];
  });
  const vis = (e, on) => { e.style.display = on ? '' : 'none'; };
  const boat = $('boat'), boath = $('boath'), live = $('live'), ph = $('ph'), top = $('top'), furn = $('furn'), shore = $('shore');
  let shown = n; // the skeleton's lines start visible; first seek hides what it must
  function seek(a) {
    const F = frameAt(s, a);
    const want = F.drawn;
    if (want !== shown) {
      const [lo, hi, on] = want > shown ? [shown, want, true] : [want, shown, false];
      for (let j = lo; j < hi; j++) for (const e of segs[j]) vis(e, on);
      shown = want;
    }
    dotEls.forEach(([d, k], j) => { vis(d, F.dots[j]); vis(k, F.dots[j]); });
    if (F.boat) {
      boat.setAttribute('opacity', 1);
      boat.setAttribute('transform', `translate(${P[F.boat.i][0]},${P[F.boat.i][1]})`);
      boath.setAttribute('transform', `rotate(${F.boat.heading})`);
      live.setAttribute('opacity', 1); live.textContent = F.live;
      ph.setAttribute('opacity', 1); ph.setAttribute('x1', F.traceX.toFixed(1)); ph.setAttribute('x2', F.traceX.toFixed(1));
    } else {
      boat.setAttribute('opacity', 0); live.setAttribute('opacity', 0); ph.setAttribute('opacity', 0);
    }
    for (const k of Object.keys(F.stats)) { const v = $('v-' + k); if (v) v.textContent = F.stats[k]; }
    top.setAttribute('opacity', F.top ? 1 : 0);
    furn.setAttribute('opacity', F.furn);
    shore?.setAttribute('opacity', F.furn); // the land fades in with the furniture (0–0.5 s)
    return F;
  }
  let raf = 0;
  function play(onEnd) {
    cancelAnimationFrame(raf);
    let t0 = null;
    const loop = ts => {
      if (t0 === null) t0 = ts;
      const a = (ts - t0) / 1000;
      seek(a);
      if (a < DUR) raf = requestAnimationFrame(loop); else onEnd?.();
    };
    raf = requestAnimationFrame(loop);
  }
  const stop = () => { cancelAnimationFrame(raf); seek(DUR); };
  return { seek, play, stop, im: indexAt(pts, s.max.t) };
}
