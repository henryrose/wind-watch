// /r/<id> — one Sail Replay (HANDOFF §3). Loads as the still <img>; the replay SVG is built behind
// it and swapped in when it plays. It plays once by itself the first time the card is mostly in
// view (not under prefers-reduced-motion); after that a tap or "Replay · 14 s" runs it again, and
// it always lands on the still. Share copies the link and, where the
// browser can, opens the share sheet with the still PNG and the MP4.
import { cardSVG, DUR } from './lib/sailcard.js';
import { mount } from './lib/replay.js';
import { SITE } from './lib/pages.js';

const main = document.getElementById('share');
const id = main.dataset.id, root = main.dataset.root;
const stage = document.getElementById('stage');
const toast = document.getElementById('toast');
const say = t => { toast.textContent = t; clearTimeout(say.t); say.t = setTimeout(() => { toast.textContent = ''; }, 2500); };

let replay = null;
const ready = fetch(`${root}sails/${id}/sail.json`).then(r => r.json()).then(s => {
  stage.insertAdjacentHTML('beforeend', cardSVG(s, { still: false, label: false }));
  const svg = stage.querySelector('svg#card');
  svg.removeAttribute('width'); svg.removeAttribute('height');
  replay = mount(svg, s);
  replay.seek(DUR); // the same frame as the image
  return replay;
}).catch(() => null); // no data: the image is the page

async function play() {
  const r = replay || await ready;
  if (!r) return;
  stage.classList.add('svg-on', 'playing');
  r.play(() => stage.classList.remove('playing'));
}
stage.addEventListener('click', play);
stage.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); play(); } });
document.getElementById('replay').addEventListener('click', play);

// Autoplay once, when 60% of the card is on screen, or the card fills 60% of a short window
// (at once on load if it already is).
if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  const seen = e => e.isIntersecting && (e.intersectionRatio >= 0.6 || e.intersectionRect.height >= 0.6 * (e.rootBounds?.height || innerHeight));
  const io = new IntersectionObserver(es => {
    if (es.some(seen)) { io.disconnect(); play(); }
  }, { threshold: [0, 0.2, 0.4, 0.6, 0.8, 1] });
  io.observe(stage);
}

document.getElementById('share-btn').addEventListener('click', async () => {
  const url = `${SITE}/r/${id}`;
  try { await navigator.clipboard.writeText(url); say(`Copied ${url.replace('https://', '')}`); } catch { say(url.replace('https://', '')); }
  if (!navigator.share) return;
  try {
    const get = async (p, type, name) => new File([await (await fetch(p)).blob()], name, { type });
    const files = await Promise.all([get(`${root}sails/${id}/still.png`, 'image/png', `sail-${id}.png`), get(`${root}sails/${id}/replay.mp4`, 'video/mp4', `sail-${id}.mp4`)]);
    const data = { title: document.title, url, files };
    if (navigator.canShare?.(data)) await navigator.share(data);
    else await navigator.share({ title: document.title, url });
  } catch { /* dismissed or unsupported: the link is on the clipboard */ }
});
