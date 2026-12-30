#!/usr/bin/env node
// Site chrome (docs/design/web-cleanup/HANDOFF.md §1): one header and one footer on every page.
//
//   node web/tools/build-site.mjs           write the chrome into every page; rebuild /replays and /r/<id>
//   node web/tools/build-site.mjs --check   exit 1 if any page is out of date (test/site.test.js runs this)
//
// The hand-written pages carry the chrome between markers, so they stay plain static HTML:
//   <!-- site-header --> … <!-- /site-header -->   and   <!-- site-footer --> … <!-- /site-footer -->
// /replays and /r/<id> are rebuilt from the published data (sails/sails.json, sails/<id>/sail.json),
// with no source tracks needed; tools/build-sails.mjs writes the same pages when the data changes.
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { siteHeader, siteFooter } from '../lib/pages.js';
import { listPage, sharePage } from '../lib/pages-template.js';

const HERE = dirname(fileURLToPath(import.meta.url));
const WEB = resolve(HERE, '..');

const T2S_EXTRA = '<span>&copy; 2026 Text2Sail</span><a href="privacy.html">Privacy policy</a><a href="terms.html">SMS terms</a>';

/** Every hand-written page: which nav item is active, the path back to the site root, footer options. */
export const STATIC_PAGES = [
  { file: 'index.html', active: 'forecast', root: '', unit: true },
  { file: 'compare.html', active: 'forecast', root: '' },
  { file: 'privacy.html', active: null, root: '' },
  { file: '404.html', active: null, root: '/' }, // served at any depth, so its links are absolute
  { file: 'text2sail/index.html', active: 't2s', root: '../', extra: T2S_EXTRA },
  { file: 'text2sail/terms.html', active: 't2s', root: '../', extra: T2S_EXTRA },
  { file: 'text2sail/privacy.html', active: 't2s', root: '../', extra: T2S_EXTRA },
];

function between(html, name, body, file) {
  const open = `<!-- ${name} -->`, close = `<!-- /${name} -->`;
  const a = html.indexOf(open), b = html.indexOf(close);
  if (a < 0 || b < a) throw new Error(`${file}: missing ${open} … ${close}`);
  return html.slice(0, a + open.length) + '\n' + body + '\n' + html.slice(b);
}

export function stamp(html, p) {
  html = between(html, 'site-header', siteHeader(p.active, p.root), p.file);
  return between(html, 'site-footer', siteFooter(p.root, { unit: p.unit, extra: p.extra }), p.file);
}

/** [{file, want}] for every page the chrome is on. `now` pins the list page's first render. */
export function sitePages({ now = Date.now() } = {}) {
  const out = STATIC_PAGES.map(p => ({ file: p.file, want: stamp(readFileSync(join(WEB, p.file), 'utf8'), p) }));
  const rows = JSON.parse(readFileSync(join(WEB, 'sails/sails.json'), 'utf8')).sails;
  out.push({ file: 'replays/index.html', want: listPage(rows, now), generated: true });
  for (const id of readdirSync(join(WEB, 'sails')).filter(n => /^[0-9A-Z]{4}$/.test(n))) {
    const s = JSON.parse(readFileSync(join(WEB, 'sails', id, 'sail.json'), 'utf8'));
    out.push({ file: `r/${id}/index.html`, want: sharePage(s), generated: true });
  }
  return out;
}

function main() {
  const check = process.argv.includes('--check');
  let stale = 0;
  for (const { file, want, generated } of sitePages()) {
    const path = join(WEB, file);
    const have = readFileSync(path, 'utf8');
    // The list page's first render depends on today's 30-day window; --check compares only the chrome there.
    if (have === want || (check && generated && file.startsWith('replays/'))) continue;
    if (check) { console.error(`out of date: web/${file}`); stale++; continue; }
    writeFileSync(path, want);
    console.log(`wrote web/${file}`);
  }
  if (stale) { console.error('run: node web/tools/build-site.mjs'); process.exit(1); }
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
