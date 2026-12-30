// node --test — deploy-time asset versioning (tools/version-assets.mjs): new HTML never runs old scripts.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { versionHTML, versionJS, versionAssets } from '../tools/version-assets.mjs';

test('HTML: local .js and .css URLs get ?v=, nothing else does', () => {
  const html = `<link rel="stylesheet" href="../site.css"><script src="config.js"></script>
<script type="module" src="../../replay-page.js"></script>
<a href="compare.html">x</a><a href="https://cdn.example.com/a.js">cdn</a><script src="https://www.googletagmanager.com/gtag/js?id=G-1"></script>
<a href="sms:+18773606751?&amp;body=SAIL">sms</a><link rel="icon" href="icons/favicon-32.png">`;
  const out = versionHTML(html, 'abc');
  assert.match(out, /href="\.\.\/site\.css\?v=abc"/);
  assert.match(out, /src="config\.js\?v=abc"/);
  assert.match(out, /src="\.\.\/\.\.\/replay-page\.js\?v=abc"/);
  assert.match(out, /href="compare\.html"/);
  assert.match(out, /href="https:\/\/cdn\.example\.com\/a\.js"/);
  assert.match(out, /gtag\/js\?id=G-1"/);
  assert.match(out, /href="icons\/favicon-32\.png"/);
});

test('JS: relative imports get ?v=, bare and node: specifiers do not', () => {
  const js = `import { a } from './lib/derive.js';\nimport "../x.js";\nexport { b } from './b.js';\nconst m = await import('./lazy.js');\nimport fs from 'node:fs';`;
  const out = versionJS(js, 'abc');
  assert.match(out, /from '\.\/lib\/derive\.js\?v=abc'/);
  assert.match(out, /import "\.\.\/x\.js\?v=abc"/);
  assert.match(out, /from '\.\/b\.js\?v=abc'/);
  assert.match(out, /import\('\.\/lazy\.js\?v=abc'\)/);
  assert.match(out, /from 'node:fs'/);
});

test('the Pages worker is told the id (after worker-dist copied it)', () => {
  const dir = mkdtempSync(join(tmpdir(), 'ww-dist-'));
  try {
    mkdirSync(join(dir, '_worker.js'));
    writeFileSync(join(dir, '_worker.js/version.js'), "export const VERSION = '';\n");
    writeFileSync(join(dir, 'index.html'), '<script src="/config.js"></script>');
    const { v } = versionAssets(dir);
    assert.equal(readFileSync(join(dir, '_worker.js/version.js'), 'utf8'), `export const VERSION = '${v}';\n`);
    assert.equal(readFileSync(join(dir, 'index.html'), 'utf8'), `<script src="/config.js?v=${v}"></script>`);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
  const web = new URL('../', import.meta.url);
  assert.match(readFileSync(new URL('_worker.js/index.js', web), 'utf8'), /version: VERSION/);
  assert.match(readFileSync(new URL('_worker.js/version.js', web), 'utf8'), /^export const VERSION = '';$/m); // the source stays unversioned
  const deploy = readFileSync(new URL('deploy.sh', web), 'utf8');
  assert.ok(deploy.indexOf('worker-dist.mjs" "$dist"') < deploy.indexOf('version-assets.mjs" "$dist"'));
});

test('a dist: one id for every file; the id changes when any code changes', () => {
  const dir = mkdtempSync(join(tmpdir(), 'ww-dist-'));
  try {
    mkdirSync(join(dir, 'lib'));
    writeFileSync(join(dir, 'index.html'), '<script type="module" src="app.js"></script>');
    writeFileSync(join(dir, 'app.js'), "import { f } from './lib/derive.js'; f();");
    writeFileSync(join(dir, 'lib/derive.js'), 'export const f = () => 1;');
    writeFileSync(join(dir, '_worker.js'), "export default {}; // import './never.js'");
    const { v } = versionAssets(dir);
    assert.match(v, /^[0-9a-f]{10}$/);
    assert.equal(readFileSync(join(dir, 'index.html'), 'utf8'), `<script type="module" src="app.js?v=${v}"></script>`);
    assert.equal(readFileSync(join(dir, 'app.js'), 'utf8'), `import { f } from './lib/derive.js?v=${v}'; f();`);
    assert.match(readFileSync(join(dir, '_worker.js'), 'utf8'), /'\.\/never\.js'/); // the Pages worker is left alone

    const dir2 = mkdtempSync(join(tmpdir(), 'ww-dist-'));
    mkdirSync(join(dir2, 'lib'));
    writeFileSync(join(dir2, 'index.html'), '<script type="module" src="app.js"></script>');
    writeFileSync(join(dir2, 'app.js'), "import { f } from './lib/derive.js'; f();");
    writeFileSync(join(dir2, 'lib/derive.js'), 'export const f = () => 2;');
    assert.notEqual(versionAssets(dir2).v, v);
    rmSync(dir2, { recursive: true, force: true });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
