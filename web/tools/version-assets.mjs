#!/usr/bin/env node
// Deploy step: give every script and stylesheet URL in the built site one version, so a deploy is
// never half old and half new in a visitor's browser.
//
//   node web/tools/version-assets.mjs <dist dir>        (web/deploy.sh runs it on the dist it uploads)
//
// Why: the zone serves .js and .css with `max-age=14400` (4 h) but HTML with `max-age=0`. After a
// deploy, a returning visitor got the new HTML with their cached old app.js, and old code against new
// markup can throw (it did: the iOS-Chrome strip lookup). With `?v=<id>` on every local .js/.css URL,
// in the HTML and in the module imports between scripts, new HTML can only load the new files.
//
// <id> is a hash of the whole site's code, so any change makes every URL new; files are tiny.
// The Pages worker gets the same id in _worker.js/version.js. Assets ignore the query, so while a deploy spreads the
// old deployment answers `app.js?v=<new>` with its old app.js; knowing its own id, the worker marks that no-store.
// Only the dist copy is rewritten; the source in web/ stays plain for local serving and tests.
import { existsSync, readFileSync, writeFileSync, readdirSync, statSync } from 'node:fs';
import { join, extname, relative } from 'node:path';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';
import { versionHTML } from '../lib/asset-version.js';

// _worker.js/ is the Pages worker, bundled by wrangler: its imports must stay plain file paths.
const SKIP_DIRS = new Set(['sails', 'fixtures', 'icons', 'node_modules', '_worker.js']);

function walk(dir, out = []) {
  for (const name of readdirSync(dir).sort()) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) { if (!SKIP_DIRS.has(name)) walk(p, out); }
    else out.push(p);
  }
  return out;
}

// import … from './x.js'   import './x.js'   import('./x.js')   export … from './x.js'
const JS_REF = /(\b(?:from|import)\s*\(?\s*)(['"])(\.{1,2}\/[^'"?#]+?\.js)\2/g;

export { versionHTML };

export function versionJS(js, v) {
  return js.replace(JS_REF, (m, a, q, url) => `${a}${q}${url}?v=${v}${q}`);
}

/** Rewrites the dist in place; returns { v, files } (files: paths changed, relative to dist). */
export function versionAssets(dist) {
  const files = walk(dist).filter(p => ['.html', '.js', '.css'].includes(extname(p)) && !p.endsWith('_worker.js'));
  const h = createHash('sha256');
  for (const p of files) { h.update(relative(dist, p)); h.update(readFileSync(p)); }
  const v = h.digest('hex').slice(0, 10);
  const changed = [];
  for (const p of files) {
    const ext = extname(p);
    if (ext === '.css') continue; // no url() to local css/js in the stylesheets
    const before = readFileSync(p, 'utf8');
    const after = ext === '.html' ? versionHTML(before, v) : versionJS(before, v);
    if (after !== before) { writeFileSync(p, after); changed.push(relative(dist, p)); }
  }
  const worker = join(dist, '_worker.js', 'version.js');
  if (existsSync(worker)) writeFileSync(worker, `export const VERSION = '${v}';\n`);
  return { v, files: changed };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const dist = process.argv[2];
  if (!dist) { console.error('usage: version-assets.mjs <dist dir>'); process.exit(2); }
  const { v, files } = versionAssets(dist);
  console.log(`assets versioned ?v=${v} in ${files.length} files`);
}
