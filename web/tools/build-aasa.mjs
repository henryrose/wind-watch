#!/usr/bin/env node
// Writes <dist>/.well-known/apple-app-site-association from the committed template (app-awareness §4.1, S3).
// The team id and bundle prefix come from the deploy Mac, never from the repo:
//   node tools/build-aasa.mjs <teamId> <bundlePrefix> <dist>
//   node tools/build-aasa.mjs --from-xcconfig ../apple/Config/Local.xcconfig <dist>   (reads WW_TEAM_ID, WW_BUNDLE_PREFIX)
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const TEMPLATE = join(dirname(fileURLToPath(import.meta.url)), '..', '.well-known', 'apple-app-site-association.template');

/** `KEY = value` lines of an xcconfig; `//` comments dropped. */
export function parseXcconfig(text) {
  const out = {};
  for (const line of text.split('\n')) {
    const m = /^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*(?:\/\/.*)?$/.exec(line);
    if (m) out[m[1]] = m[2];
  }
  return out;
}

/** The AASA text for one app id; throws on a missing or placeholder value. */
export function buildAASA(teamId, bundlePrefix, template = readFileSync(TEMPLATE, 'utf8')) {
  if (!/^[A-Z0-9]{10}$/.test(teamId ?? '')) throw new Error(`team id must be 10 letters/digits, got "${teamId ?? ''}"`);
  if (!bundlePrefix || !/^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$/.test(bundlePrefix)) throw new Error(`bad bundle prefix "${bundlePrefix ?? ''}"`);
  if (/^com\.example(\.|$)/.test(bundlePrefix)) throw new Error('bundle prefix is still com.example: set WW_BUNDLE_PREFIX');
  const text = template.replace('{{APP_ID}}', `${teamId}.${bundlePrefix}.windwatch`);
  JSON.parse(text); // must stay valid JSON
  return text;
}

function main(argv) {
  let teamId, prefix, dist;
  if (argv[0] === '--from-xcconfig') {
    const cfg = parseXcconfig(readFileSync(argv[1], 'utf8'));
    teamId = process.env.WW_TEAM_ID || cfg.WW_TEAM_ID;
    prefix = process.env.WW_BUNDLE_PREFIX || cfg.WW_BUNDLE_PREFIX;
    dist = argv[2];
  } else {
    [teamId, prefix, dist] = argv;
  }
  if (!dist) throw new Error('usage: build-aasa.mjs <teamId> <bundlePrefix> <dist> | --from-xcconfig <path> <dist>');
  const text = buildAASA(teamId, prefix);
  mkdirSync(join(dist, '.well-known'), { recursive: true });
  writeFileSync(join(dist, '.well-known', 'apple-app-site-association'), text);
  console.log(`wrote ${join(dist, '.well-known', 'apple-app-site-association')} for ${teamId}.${prefix}.windwatch`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try { main(process.argv.slice(2)); } catch (e) { console.error(`build-aasa: ${e.message}`); process.exit(1); }
}
