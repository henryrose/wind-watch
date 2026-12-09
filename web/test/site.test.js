// node --test — one header and one footer on every page, and the clarity cleanup
// (docs/design/web-cleanup/HANDOFF.md, acceptance list).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { sitePages } from '../tools/build-site.mjs';
import { identity, plural } from '../lib/pages.js';

const WEB = join(dirname(fileURLToPath(import.meta.url)), '..');
const read = f => readFileSync(join(WEB, f), 'utf8');
const pages = sitePages();
const footerOf = html => html.slice(html.indexOf('<footer class="site-footer">'), html.indexOf('</footer>'));
const headerOf = html => html.slice(html.indexOf('<header class="site-header">'), html.indexOf('</header>', html.indexOf('<header class="site-header">')));

test('every page carries the current chrome (run tools/build-site.mjs after changing it)', () => {
  for (const { file, want } of pages) {
    if (file === 'replays/index.html') continue; // first render depends on today's 30-day window
    assert.equal(read(file), want, `web/${file} is out of date: node web/tools/build-site.mjs`);
  }
});

test('one header and one two-line footer, one link home, no back links', () => {
  for (const { file, want } of pages) {
    assert.equal(want.split('<header class="site-header">').length, 2, file);
    assert.equal(want.split('<footer class="site-footer">').length, 2, file);
    assert.doesNotMatch(want, /← Forecast|class="brand-row"|class="topbar"/, file);
    const head = headerOf(want);
    assert.match(head, />Forecast<\/a><a [^>]*>Sail Replays<\/a><a [^>]*>Text to Sail<\/a>/, file);
    assert.match(head, /iPhone &amp; Watch app →/, file);
    const foot = footerOf(want);
    assert.doesNotMatch(foot, /HRRR|Compare models|RRFS/, file);
    assert.match(foot, /Sail Replays<\/a> · <a [^>]*>Text to Sail<\/a> · <a [^>]*>Privacy<\/a> · <a href="mailto:[^"]+">Contact<\/a>/, file);
    assert.match(foot, /Built with love by/, file);
  }
});

test('home: the app is pitched twice, compare lives in the chart row', () => {
  const html = read('index.html');
  const strip = html.slice(html.indexOf('id="app-strip"'), html.indexOf('<header class="header">'));
  const rest = html.replace(strip, '');
  assert.equal((rest.match(/apps\.apple\.com/g) || []).length, 2); // header link + card button
  assert.doesNotMatch(rest, />wind\.watch\/ios</);
  assert.match(html, /role="radio" data-v="7d"[\s\S]*?<\/div>\s*<a class="chart-compare" href="compare.html">compare with RRFS and NBM →<\/a>/);
  assert.match(html, /id="unit-ctl"/); // °F | °C only where there is a chart
  assert.doesNotMatch(read('compare.html'), /id="unit-ctl"/);
  assert.match(read('_redirects'), /^\/ios /m);
});

test('labels: sail number, venue caption, plurals', () => {
  assert.equal(identity({ user: 'henry', boat: 'ILCA 7', no: '212946' }),
    'henry<span class="boat">ILCA 7</span><span class="no">· <span class="no-word">sail</span> 212946</span>');
  assert.equal(plural(1, 'gybe'), '1 gybe');
  assert.equal(plural(2, 'tack'), '2 tacks');
  assert.match(read('replays/index.html'), /<span class="filter-cap" id="filter-cap">Venue<\/span><div class="seg" role="group" aria-labelledby="filter-cap"/);
  const share = read('r/7Q2K/index.html');
  assert.match(share, /16 tacks, 1 gybe\."/);
  assert.doesNotMatch(share, /<h[1-6][^>]*>Replay/);
});

test('replay page loads as the still: nothing autoplays', () => {
  const js = read('replay-page.js');
  assert.doesNotMatch(js, /IntersectionObserver|\bplay\(\);\s*$/m); // play() runs only from a tap or the button
  assert.match(read('r/7Q2K/index.html'), /<img src="..\/..\/sails\/7Q2K\/still.png"/);
});

test('Text to Sail: says each thing once', () => {
  const html = read('text2sail/index.html');
  assert.doesNotMatch(html, /<table|<h2>Commands/);
  assert.match(html, /<a href="terms.html#commands">All commands →<\/a>/);
  assert.match(read('text2sail/terms.html'), /<h2 id="commands">Commands<\/h2>/);
  assert.equal((html.match(/HELP for help/g) || []).length, 2); // the legal line + inside the sample thread
  assert.doesNotMatch(html, /text HELP|Discord/);
  assert.match(html, /Text <code>SAIL<\/code> to the number above \(any message works, SAIL is just easiest\)/);
  assert.match(html, /<span class="visually-hidden">You: <\/span>SAIL/);
});

test('privacy: leads with the summary; no boilerplate sections', () => {
  const html = read('privacy.html');
  assert.match(html, /Forecast requests carry no identity\./);
  assert.doesNotMatch(html, /<h2>Children|<h2>Changes|does not sell or share data with anyone/);
  for (const h of ['Forecast requests', 'Custom locations', 'Place search', 'Current Location']) assert.match(html, new RegExp(`<h3>${h}</h3>`));
});
