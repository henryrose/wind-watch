// Static HTML for /replays/ and /r/<id>/ (HANDOFF §3). Written by build-sails.mjs.
// The share page is real HTML with the still as <img> and og:image, so link previews and
// no-JS visitors get the card; replay-page.js swaps the replay in behind it.
import { siteHeader, siteFooter, t2sCard, listRow, selectRows, esc, plural, PLAY, APP_STORE, SITE, provenance, pageTitle, T2S, SHORT_LIST } from '../lib/pages.js';
import { day, clock } from '../lib/sailcard.js';

const head = (title, root, extra = '') => `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="color-scheme" content="light dark">
  <script>(function(){var s=new URLSearchParams(location.search).get('scheme');if(s==='light'||s==='dark')document.documentElement.dataset.scheme=s;})();</script>
  <title>${title}</title>
  <link rel="icon" type="image/png" sizes="32x32" href="${root}icons/favicon-32.png">
  <link rel="apple-touch-icon" sizes="180x180" href="${root}icons/apple-touch-icon.png">
  <link rel="stylesheet" href="${root}replays.css">
  <link rel="stylesheet" href="${root}site.css">
${extra}</head>`;

export function listPage(rows, now) {
  const root = '../';
  const sel = selectRows(rows, { now });
  return `${head('Sail Replays — Wind Watch', root, `  <meta name="description" content="Sail Replays on Wind Watch: replays shared by their sailors.">
  <meta name="apple-itunes-app" content="app-id=6825620891, app-argument=${SITE}/replays">
`)}
<body>
<div class="wrap">
  ${siteHeader('replays', root)}
  <header class="list-head">
    <div><h1>Sail Replays</h1><div class="sub" id="sub">Replays shared by their sailors · last 30 days, newest first · ${plural(sel.shown.length, 'replay')}</div></div>
    <div class="filter"><span class="filter-cap" id="filter-cap">Venue</span><div class="seg" role="group" aria-labelledby="filter-cap" id="filter"><button type="button" data-v="all" aria-pressed="true">Everyone</button><button type="button" data-v="local" aria-pressed="false">Port Townsend</button></div></div>
  </header>
  <div class="rows" id="rows">${sel.shown.map(r => listRow(r, root)).join('\n')}</div>
  <button type="button" class="more" id="more"${sel.more ? '' : ' hidden'}>Earlier replays →</button>
  <a class="fleet-line" id="fleet" href="${root}${T2S.how}" data-event="t2s_list"${sel.shown.length < SHORT_LIST ? '' : ' hidden'}>Sail with the Port Townsend fleet →</a>
  <div class="note">Only replays their sailor chose to share appear here. Start and finish are hidden on every track. ≈ counts are estimated from the track where the recording has no maneuvers.</div>
  ${siteFooter(root)}
</div>
<script type="module" src="${root}replays.js"></script>
</body>
</html>
`;
}

export function sharePage(s) {
  const root = '../../';
  const url = `${SITE}/r/${s.id}`;
  const title = pageTitle(s);
  const desc = `${day(s.start, s.tz)} · ${clock(s.start, s.tz)} · ${s.venue} — ${s.stats.dist.toFixed(1)} nm, top ${s.stats.top.toFixed(1)} kt, ${s.stats.mins} min. A Sail Replay from Wind Watch.`;
  const og = `  <meta name="description" content="${esc(desc)}">
  <link rel="canonical" href="${url}">
  <meta property="og:type" content="video.other">
  <meta property="og:site_name" content="Wind Watch">
  <meta property="og:title" content="${title}">
  <meta property="og:description" content="${esc(desc)}">
  <meta property="og:url" content="${url}">
  <meta property="og:image" content="${SITE}/sails/${s.id}/still.png">
  <meta property="og:image:width" content="1080">
  <meta property="og:image:height" content="1080">
  <meta property="og:image:alt" content="${esc(`Sail Replay: ${s.user}, ${s.boat}, ${day(s.start, s.tz)}, ${s.venue}`)}">
  <meta property="og:video" content="${SITE}/sails/${s.id}/replay.mp4">
  <meta property="og:video:type" content="video/mp4">
  <meta property="og:video:width" content="1080">
  <meta property="og:video:height" content="1080">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="apple-itunes-app" content="app-id=6825620891, app-argument=${url}">
`;
  return `${head(title, root, og)}
<body>
<div class="wrap">
  ${siteHeader('replays', root)}
  <main class="share" id="share" data-id="${s.id}" data-root="${root}">
    <div class="stage" id="stage" role="button" tabindex="0" aria-label="Play the replay, 14 seconds">
      <img src="${root}sails/${s.id}/still.png" width="1080" height="1080" alt="${esc(`Sail Replay: ${s.user}, ${s.boat}, ${day(s.start, s.tz)}, ${s.venue}. ${s.stats.dist.toFixed(1)} nm, top speed ${s.stats.top.toFixed(1)} kt, ${s.stats.mins} min${s.stats.tacks != null ? `, ${plural(s.stats.tacks, 'tack')}, ${plural(s.stats.gybes, 'gybe')}` : ''}.`)}">
      <div class="pill" aria-hidden="true">${PLAY}</div>
    </div>
    <div class="controls">
      <div class="controls-left"><button type="button" class="btn primary" id="replay">${PLAY}Replay · 14 s</button><button type="button" class="btn" id="share-btn">Share</button></div>
      <a class="open-app" href="${APP_STORE}">Open in app →</a>
    </div>
    <div class="toast" id="toast" role="status" aria-live="polite"></div>
    <div class="meta">
      <div>${provenance(s)}</div>
      <div><a href="${root}replays/?user=${encodeURIComponent(s.user)}">More replays from ${esc(s.user)} →</a></div>
    </div>
    ${t2sCard(true, root)}
  </main>
  ${siteFooter(root)}
</div>
<script type="module" src="${root}replay-page.js"></script>
</body>
</html>
`;
}
