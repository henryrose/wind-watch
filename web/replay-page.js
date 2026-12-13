// /r/<id> — one Sail Replay (HANDOFF §3). Loads as the still <img>; the replay SVG is built behind
// it and swapped in when it plays. Nothing autoplays (web-cleanup HANDOFF §7): a tap on the card
// or "Replay · 14 s" runs it, and it always lands on the still. Share copies the link and, where the
// browser can, opens the share sheet with the still PNG and the MP4.
import { cardSVG, DUR } from './lib/sailcard.js';
import { mount } from './lib/replay.js';
import { SITE } from './lib/pages.js';
import { loadDetail, sailsBase } from './lib/sails-source.js';
import { isIOS } from './lib/awareness.js';

// "Open in app →" is the universal link; it means nothing off Apple devices (app-awareness §4.1, S5).
const openApp = document.querySelector('.open-app');
if (openApp && !isIOS(navigator.userAgent, navigator.maxTouchPoints)) openApp.hidden = true;

const main = document.getElementById('share');
const id = main.dataset.id, root = main.dataset.root;
// A page rendered by _worker.js from text2sail (data-src="api") reads the proxy; a static page, its own sail.json.
const dynamic = main.dataset.src === 'api';
const stillURL = dynamic ? main.dataset.still : `${root}sails/${id}/still.png`;
const videoURL = dynamic ? main.dataset.video : `${root}sails/${id}/replay.mp4`;
const stage = document.getElementById('stage');
const toast = document.getElementById('toast');
const say = t => { toast.textContent = t; clearTimeout(say.t); say.t = setTimeout(() => { toast.textContent = ''; }, 2500); };

let replay = null;
const ready = loadDetail({ apiBase: dynamic ? sailsBase(window.WW_CONFIG, location.search) : null, root, id }).then(({ detail: s }) => {
  stage.querySelector(':scope > svg')?.remove(); // the server-drawn still, when there is no PNG yet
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

document.getElementById('share-btn').addEventListener('click', async () => {
  const url = `${SITE}/r/${id}`;
  try { await navigator.clipboard.writeText(url); say(`Copied ${url.replace('https://', '')}`); } catch { say(url.replace('https://', '')); }
  if (!navigator.share) return;
  try {
    const get = async (p, type, name) => new File([await (await fetch(p)).blob()], name, { type });
    const files = await Promise.all([
      stillURL && get(stillURL, 'image/png', `sail-${id}.png`),
      videoURL && get(videoURL, 'video/mp4', `sail-${id}.mp4`),
    ].filter(Boolean));
    const data = { title: document.title, url, files };
    if (navigator.canShare?.(data)) await navigator.share(data);
    else await navigator.share({ title: document.title, url });
  } catch { /* dismissed or unsupported: the link is on the clipboard */ }
});
