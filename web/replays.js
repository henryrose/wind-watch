// /replays — the Sail Replays list (HANDOFF §3). The page arrives pre-rendered (tools/build-sails.mjs);
// this re-reads sails.json for today's 30-day window and runs the Everyone | Port Townsend filter,
// ?user=<name> ("More replays from henry") and "Earlier replays" paging.
import { listRow, selectRows, plural, SHORT_LIST } from './lib/pages.js';

const root = '../';
const q = new URLSearchParams(location.search);
const now = q.get('now') ? Date.parse(q.get('now')) : Date.now();
const user = q.get('user');
const state = { local: q.get('filter') === 'local', pages: 1 };
const $ = id => document.getElementById(id);

const res = await fetch(root + 'sails/sails.json', { cache: 'no-cache' });
const all = (await res.json()).sails.filter(r => !user || r.user === user);

function render() {
  const sel = selectRows(all, { now, local: state.local, pages: state.pages });
  $('rows').innerHTML = sel.shown.length ? sel.shown.map(r => listRow(r, root)).join('\n')
    : '<div class="empty">No shared replays here in the last 30 days.</div>';
  const n = sel.shown.length;
  $('sub').textContent = `Replays shared by ${user ? user : 'their sailors'} · ` +
    `${state.pages > 1 ? 'newest first' : 'last 30 days, newest first'} · ${plural(n, 'replay')}`;
  $('more').hidden = !sel.more;
  $('fleet').hidden = n >= SHORT_LIST;
  for (const b of $('filter').querySelectorAll('button')) b.setAttribute('aria-pressed', String((b.dataset.v === 'local') === state.local));
}
$('filter').addEventListener('click', e => {
  const b = e.target.closest('button'); if (!b) return;
  state.local = b.dataset.v === 'local'; state.pages = 1; render();
});
$('more').addEventListener('click', () => { state.pages++; render(); });
render();
