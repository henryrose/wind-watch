// node --test — app-awareness slice 1: banner app-argument, AASA generator, _headers, /l/* redirect, Open in app.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { APP_LINK, appArgument } from '../lib/awareness.js';
import { buildAASA, parseXcconfig } from '../tools/build-aasa.mjs';

const WEB = join(dirname(fileURLToPath(import.meta.url)), '..');
const read = f => readFileSync(join(WEB, f), 'utf8');
const loc = href => new URL(href, 'https://wind.watch');

test('appArgument keeps allow-listed paths only, never a query or fragment (S2)', () => {
  const cases = [
    ['/', 'https://wind.watch/'],
    ['/?lat=1&lon=2', 'https://wind.watch/'],
    ['/?fixture=1&strip=1#x', 'https://wind.watch/'],
    ['/replays/', 'https://wind.watch/'],
    ['/r/7Q2K/', 'https://wind.watch/r/7Q2K'],
    ['/r/7Q2K?utm=x', 'https://wind.watch/r/7Q2K'],
    ['/r/../x', 'https://wind.watch/'],
    ['/r/7q2k', 'https://wind.watch/'],
    ['/r/7Q2I', 'https://wind.watch/'], // I is not in the id alphabet
    ['/r/ABCDEFGHJ', 'https://wind.watch/'], // 9 chars
    ['/l/48.11,-122.77', 'https://wind.watch/l/48.11,-122.77'],
    ['/l/48.0907,-122.7773/', 'https://wind.watch/l/48.0907,-122.7773'],
    ['/l/91,0', 'https://wind.watch/'],
    ['/l/0,181', 'https://wind.watch/'],
    ['/l/48.1234567,-122', 'https://wind.watch/'],
    ['/text2sail/', 'https://wind.watch/'],
    ['/compare.html', 'https://wind.watch/'],
  ];
  for (const [path, want] of cases) assert.equal(appArgument(loc(path)), want, path);
  assert.equal(appArgument(loc('/r/7Q2K/'), 'http://localhost:8080'), 'http://localhost:8080/r/7Q2K');
  assert.ok(APP_LINK.test('/') && !APP_LINK.test('/o/ABCD'));
});

test('build-aasa: one app id, exactly three components, no /o/; refuses placeholders', () => {
  const json = JSON.parse(buildAASA('ABCDE12345', 'com.acme'));
  const [detail] = json.applinks.details;
  assert.deepEqual(detail.appIDs, ['ABCDE12345.com.acme.windwatch']);
  assert.deepEqual(detail.components.map(c => c['/']), ['/', '/l/*', '/r/*']);
  assert.ok(!JSON.stringify(json).includes('/o/'));
  for (const [team, prefix] of [['', 'com.acme'], ['ABCDE12345', ''], ['ABCDE12345', 'com.example'], ['ABCDE12345', 'com.example.foo'], ['abc', 'com.acme'], [undefined, undefined]]) {
    assert.throws(() => buildAASA(team, prefix), `${team} ${prefix}`);
  }
  assert.match(read('.well-known/apple-app-site-association.template'), /"\{\{APP_ID\}\}"/);
});

test('build-aasa CLI writes the file; --from-xcconfig reads WW_TEAM_ID / WW_BUNDLE_PREFIX; placeholder config fails', () => {
  const dir = mkdtempSync(join(tmpdir(), 'aasa-'));
  try {
    execFileSync(process.execPath, [join(WEB, 'tools/build-aasa.mjs'), 'ABCDE12345', 'com.acme', dir], { stdio: 'pipe' });
    assert.equal(JSON.parse(readFileSync(join(dir, '.well-known/apple-app-site-association'), 'utf8')).applinks.details[0].appIDs[0], 'ABCDE12345.com.acme.windwatch');
    const env = { ...process.env }; delete env.WW_TEAM_ID; delete env.WW_BUNDLE_PREFIX;
    assert.throws(() => execFileSync(process.execPath, [join(WEB, 'tools/build-aasa.mjs'), '--from-xcconfig', join(WEB, '../apple/Config/Local.xcconfig.example'), dir], { stdio: 'pipe', env }));
  } finally { rmSync(dir, { recursive: true, force: true }); }
  assert.deepEqual(parseXcconfig('// c\nWW_TEAM_ID = ABCDE12345 // team\nWW_BUNDLE_PREFIX = com.acme\n'), { WW_TEAM_ID: 'ABCDE12345', WW_BUNDLE_PREFIX: 'com.acme' });
});

test('_headers serves the AASA as JSON; _redirects sends /l/* home; deploy.sh ships both and generates the AASA', () => {
  assert.match(read('_headers'), /^\/\.well-known\/apple-app-site-association\n {2}Content-Type: application\/json\n {2}Cache-Control: public, max-age=3600$/m);
  assert.match(read('_redirects'), /^\/l\/\* \/ 302$/m);
  const deploy = read('deploy.sh');
  assert.match(deploy, /_redirects _headers/);
  assert.match(deploy, /build-aasa\.mjs/);
  assert.match(deploy, /set -euo pipefail/);
});

test('the home page no longer passes location.href to the app; app.js sets the validated argument', () => {
  const html = read('index.html');
  assert.ok(!/location\.href/.test(html));
  assert.match(html, /id="itunes-meta" content="app-id=6825620891, app-argument=https:\/\/wind\.watch\/"/);
  assert.match(read('app.js'), /appArgument\(location\)/);
});

test('/replays/ argument is the home link; /r/<id>/ Open in app is the universal link, hidden off Apple', () => {
  assert.match(read('replays/index.html'), /app-argument=https:\/\/wind\.watch\/">/);
  const r = read('r/7Q2K/index.html');
  assert.match(r, /<a class="open-app" href="https:\/\/wind\.watch\/r\/7Q2K" rel="noopener" data-event="open_app">Open in app →<\/a>/);
  assert.match(r, /app-argument=https:\/\/wind\.watch\/r\/7Q2K"/);
  const openApp = r.slice(r.indexOf('class="open-app"'), r.indexOf('</a>', r.indexOf('class="open-app"')));
  assert.ok(!openApp.includes('apps.apple.com'));
  assert.match(read('replay-page.js'), /!isIOS\(navigator\.userAgent, navigator\.maxTouchPoints\)\) openApp\.hidden = true/);
});
