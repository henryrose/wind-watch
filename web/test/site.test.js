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
    assert.match(head, />Forecast<\/a><a [^>]*>Text to Sail<\/a><a [^>]*>Sail Replays<\/a><\/nav>/, file); // follow-up §C3
    assert.match(head, /<a class="sh-act" href="[^"]*text2sail\/" data-event="t2s_header">Join a sail by text →<\/a>/, file);
    assert.doesNotMatch(head, /sms:|pointer: coarse/, file); // the header never prefills a text (web-followup S1)
    assert.doesNotMatch(head, /apps\.apple\.com/, file);
    const foot = footerOf(want);
    assert.doesNotMatch(foot, /HRRR|Compare models|RRFS/, file);
    assert.match(foot, /Sail Replays<\/a> · <a [^>]*>Text to Sail<\/a> · <a [^>]*>Privacy<\/a> · <a href="mailto:[^"]+">Contact<\/a>/, file);
    assert.match(foot, /<\/span> · <a href="https:\/\/apps\.apple\.com[^"]+" data-event="app_footer">iPhone &amp; Watch app<\/a>/, file);
    assert.match(foot, /Built with love by/, file);
  }
});

test('home: Text to Sail first, the app twice, no strip markup, compare in the chart row', () => {
  const html = read('index.html');
  assert.doesNotMatch(html, /id="app-strip"|Also on iPhone/); // app.js builds it on iOS non-Safari only
  assert.equal((html.match(/apps\.apple\.com/g) || []).length, 2); // app card button + footer link
  assert.doesNotMatch(html, />wind\.watch\/ios</);
  const t2s = html.indexOf('class="t2s-card"'), app = html.indexOf('class="app-card"'), table = html.indexOf('id="table-card"');
  assert.ok(table < t2s && t2s < app, 'table, then Text to Sail, then the app card');
  assert.match(html, /<div class="t2s-title" id="t2s-title">Going sailing this week\?<\/div>/);
  assert.match(html, /data-event="t2s_card">Text SAIL to \(877\) 360-6751<\/a>/);
  assert.match(html, /data-event="t2s_card_more">How it works →<\/a>/);
  // The card's sms: button carries the SMS disclosure (web-followup S1); off phones app.js points it at /text2sail/
  assert.match(html, /id="t2s-btn" href="sms:\+18773606751\?&amp;body=SAIL"/);
  assert.match(html, /<p class="t2s-fine">Msg &amp; data rates may apply\. Reply STOP to unsubscribe, HELP for help\. <a href="text2sail\/terms\.html">Terms<\/a> · <a href="text2sail\/privacy\.html">Privacy<\/a><\/p>/);
  const js = read('app.js');
  assert.match(js, /if \(!isPhoneUA\(navigator\.userAgent\)\) \$\('t2s-btn'\)\.href = 'text2sail\/';/);
  assert.match(js, /— the 12-hour strip as a complication\./);
  assert.match(js, /data-event="app_strip">Get it<\/a>/);
  assert.match(html, /data-event="app_card">/);
  // App card: icon · one sentence · QR · button, no complication drawing (web-followup §8)
  assert.match(html, /<strong>Wind Watch for iPhone and Apple Watch\.<\/strong>/);
  assert.match(html, /class="qr" width="96" height="96"/);
  assert.match(html, /<span class="store-long">Get it on the App Store<\/span><span class="store-short">Get it<\/span>/);
  assert.doesNotMatch(html, /comp-host|<figcaption|cap-wide|cap-narrow|app-icon-48/);
  assert.doesNotMatch(read('styles.css'), /comp-mini|comp-host|\.cm-|cap-narrow|app-card-tag/);
  assert.match(read('styles.css'), /@media \(min-width: 900px\) \{\s*\.app-card \{ flex-wrap: nowrap/);
  for (const f of ['app.js', 'lib/awareness.js']) assert.doesNotMatch(read(f), /compMini|next12|renderComp/, f);
  assert.match(html, /<p class="nudge hidden" id="nudge"><\/p>/);
  assert.match(read('compare.html'), /<section class="card cmp-about" id="reading">/);
  assert.match(html, /role="radio" data-v="7d"[\s\S]*?<\/div>\s*<a class="chart-compare" href="compare.html">compare with RRFS and NBM →<\/a>/);
  assert.match(html, /id="unit-ctl"/); // °F | °C only where there is a chart
  assert.doesNotMatch(read('compare.html'), /id="unit-ctl"/);
  assert.match(read('_redirects'), /^\/ios /m);
});

test('labels: sail number, venue caption, plurals', () => {
  assert.equal(identity({ user: 'henry', boat: 'ILCA 7', no: '212946' }),
    'henry <span class="boat">ILCA 7</span> <span class="no">· <span class="no-word">sail</span> 212946</span>');
  assert.equal(plural(1, 'gybe'), '1 gybe');
  assert.equal(plural(2, 'tack'), '2 tacks');
  assert.match(read('replays/index.html'), /<span class="filter-cap" id="filter-cap">Venue<\/span><div class="seg" role="group" aria-labelledby="filter-cap"/);
  const share = read('r/7Q2K/index.html');
  assert.match(share, /16 tacks, 1 gybe\."/);
  assert.doesNotMatch(share, /<h[1-6][^>]*>Replay/);
  // The pill's word is drawn by CSS: the page text above the buttons has no stray "Replay" (follow-up §A2)
  assert.match(share, /<div class="pill" aria-hidden="true"><svg[^>]*>.*?<\/svg><\/div>/);
  assert.match(read('replays.css'), /\.pill::after \{ content: "Replay"; \}/);
  // A short list offers the fleet (§C8)
  assert.match(read('replays/index.html'), /<a class="fleet-line" id="fleet" href="..\/text2sail\/" data-event="t2s_list">Sail with the Port Townsend fleet →<\/a>/);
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
  const visible = html.replace(/aria-label="[^"]*"/g, '');
  assert.equal((visible.match(/HELP for help/g) || []).length, 2); // the legal line + inside the sample thread
  assert.doesNotMatch(html, /text HELP|Discord/);
  assert.doesNotMatch(html, /gmail/i); // contact is the site's own Contact link (web-followup S4)
  assert.match(html, /Questions\? <a href="mailto:[^"]+">Contact us<\/a>/);
  assert.match(html, /Text <code>SAIL<\/code> to the number above \(any message works, SAIL is just easiest\)/);
  assert.match(html, /<div class="phone" role="img" aria-label="Example text conversation with Text to Sail\. You: SAIL\. Text to Sail: Welcome[^"]*You: J1\.">/);
});

test('privacy: leads with the summary; no boilerplate sections', () => {
  const html = read('privacy.html');
  assert.match(html, /Forecast requests carry no identity\./);
  assert.doesNotMatch(html, /<h2>Children|<h2>Changes|does not sell or share data with anyone/);
  for (const h of ['Forecast requests', 'Custom locations', 'Place search', 'Current Location']) assert.match(html, new RegExp(`<h3>${h}</h3>`));
});

test('run label hint: model, run in UTC and local time, "as of"', async () => {
  const { toForecast, runHint } = await import('../lib/derive.js');
  const f = toForecast(JSON.parse(readFileSync(join(WEB, '..', 'fixtures', 'payload-reference.json'), 'utf8')));
  assert.equal(runHint(f, f.location.tz),
    `HRRR is NOAA's 3 km hourly wind model. 15Z is the model run that started at 15:00 UTC (8 am PDT). "as of" is when this page last got new data.`);
});

test('sailable window: first daylight run of 2+ hours at 7–20 kn in the next 48 h', async () => {
  const { toForecast, sailableWindow } = await import('../lib/derive.js');
  const f = toForecast(JSON.parse(readFileSync(join(WEB, '..', 'fixtures', 'payload-reference.json'), 'utf8')));
  const now = new Date(f.start.getTime() + 30 * 60e3); // Wed 9:30am; the windy hours tonight are dark
  const w = sailableWindow(f, now);
  assert.deepEqual({ from: w.from, to: w.to, text: w.text }, { from: 23, to: 25, text: 'Looks sailable tomorrow morning · 7–8 kn NW' });
  // Too light everywhere → nothing
  const calm = { ...f, hours: f.hours.map(h => ({ ...h, kn: 3 })) };
  assert.equal(sailableWindow(calm, now), null);
  // Too strong everywhere → nothing
  const gale = { ...f, hours: f.hours.map(h => ({ ...h, kn: 25 })) };
  assert.equal(sailableWindow(gale, now), null);
  // Steady 12 kn W in daylight → names this afternoon
  const nice = { ...f, hours: f.hours.map(h => ({ ...h, kn: 12, dirFrom: 270 })) };
  assert.match(sailableWindow(nice, now).text, /^Looks sailable this (morning|afternoon) · 12 kn W$/);
});

test('the Pages worker is the directory form and renders with the same templates (t2s-endpoints §4.3)', async () => {
  const { existsSync } = await import('node:fs');
  assert.ok(existsSync(join(WEB, '_worker.js/index.js')));
  assert.match(read('_worker.js/index.js'), /export default \{/);
  assert.doesNotMatch(read('_worker.js/index.js'), /^export (?!default)/m); // workerd rejects other named exports
  const tpl = await import('../lib/pages-template.js');
  assert.equal(typeof tpl.listPage, 'function');
  assert.equal(typeof tpl.sharePage, 'function');
  const tool = await import('../tools/pages-template.mjs');
  assert.equal(tool.sharePage, tpl.sharePage); // the tool re-exports
  assert.match(read('deploy.sh'), /worker-dist\.mjs/);
});

test('the provenance line names how a replay was recorded (replays-share §4.5)', async () => {
  const { provenance } = await import('../lib/pages.js');
  const wind = { station: 'KWAPORTT71' };
  assert.equal(provenance({ wind }), 'Sail Replay · recorded on Apple Watch with Wind Watch · wind from station KWAPORTT71 · start and finish hidden');
  assert.equal(provenance({ wind, source: 'watch' }), 'Sail Replay · recorded on Apple Watch with Wind Watch · wind from station KWAPORTT71 · start and finish hidden');
  assert.equal(provenance({ wind, source: 'gpx' }), 'Sail Replay · recorded with Wind Watch · wind from station KWAPORTT71 · start and finish hidden');
  assert.equal(provenance({ source: 'other' }), 'Sail Replay · recorded with Wind Watch · start and finish hidden');
  const detail = JSON.parse(read('../fixtures/t2s/replay-7Q2K.json'));
  assert.equal(detail.source, 'watch');
  assert.match(read('r/7Q2K/index.html'), /Sail Replay · recorded on Apple Watch with Wind Watch · wind from station/);
});

test('404.html is deployed and works at any depth: every local URL is absolute', () => {
  const html = read('404.html');
  assert.match(read('deploy.sh'), /^cp -R [^\n]*\b404\.html\b/m); // without it Pages answers a missing path with the home page, 200
  const urls = [...html.matchAll(/\b(?:src|href)="([^"]+)"/g)].map(m => m[1]);
  assert.ok(urls.includes('/styles.css') && urls.includes('/site.css') && urls.includes('/text2sail/'));
  for (const u of urls) assert.match(u, /^(?:\/(?!\/)|https:|mailto:)/, u);
  assert.match(html, /<meta name="robots" content="noindex">/);
  assert.doesNotMatch(html, /rel="canonical"/);
});
