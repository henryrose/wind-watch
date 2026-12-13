#!/usr/bin/env node
// Deploy step for the Pages worker (web/deploy.sh): make `<dist>/_worker.js/` self-contained.
//
//   node web/tools/worker-dist.mjs <dist dir>
//
// `wrangler pages deploy` copies the `_worker.js/` directory to a temp folder before bundling it, so the worker's
// imports of `../lib/*.js` (pages-template, sails-source and what they import) cannot resolve there. This copies
// every lib module the worker reaches into `<dist>/_worker.js/lib/` and points the imports at `./lib/`. The copies
// are taken from the source tree, so they never carry tools/version-assets.mjs's `?v=` (which skips `_worker.js/`).
// In web/ itself nothing changes: node --test and local serving import `../lib/` as written.
import { readFileSync, writeFileSync, mkdirSync, readdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const WEB = resolve(HERE, '..');
const IMPORT = /(\b(?:from|import)\s*\(?\s*)(['"])(\.{1,2}\/[^'"?#]+?\.js)\2/g;

/** Lib modules reachable from the worker, as file names in web/lib/. */
export function workerLibs(web = WEB) {
  const need = new Set();
  const visit = (file, dir) => {
    for (const m of readFileSync(file, 'utf8').matchAll(IMPORT)) {
      const target = resolve(dir, m[3]);
      if (dirname(target) !== join(web, 'lib')) continue;
      const name = target.slice(join(web, 'lib').length + 1);
      if (need.has(name)) continue;
      need.add(name);
      visit(target, join(web, 'lib'));
    }
  };
  for (const f of readdirSync(join(web, '_worker.js')).filter(n => n.endsWith('.js'))) visit(join(web, '_worker.js', f), join(web, '_worker.js'));
  return [...need].sort();
}

export function workerDist(dist, web = WEB) {
  const libs = workerLibs(web);
  mkdirSync(join(dist, '_worker.js', 'lib'), { recursive: true });
  for (const name of libs) writeFileSync(join(dist, '_worker.js', 'lib', name), readFileSync(join(web, 'lib', name)));
  for (const f of readdirSync(join(web, '_worker.js')).filter(n => n.endsWith('.js'))) {
    const src = readFileSync(join(web, '_worker.js', f), 'utf8');
    writeFileSync(join(dist, '_worker.js', f), src.replace(IMPORT, (m, a, q, p) => (p.startsWith('../lib/') ? `${a}${q}./lib/${p.slice(7)}${q}` : m)));
  }
  return libs;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const dist = process.argv[2];
  if (!dist) { console.error('usage: node web/tools/worker-dist.mjs <dist dir>'); process.exit(2); }
  console.log(`worker lib: ${workerDist(resolve(dist)).join(', ')}`);
}
