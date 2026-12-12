// The Swift parity fixtures (apple/WindCore/Tests/WindCoreTests/Resources/sail-7Q2K-{frames,raw}.json) must match what
// web/tools/export-frames.mjs would write today, so a change to frameAt or build-sails fails here until regenerated.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { outputs, TIMES } from '../tools/export-frames.mjs';

const RES = new URL('../../apple/WindCore/Tests/WindCoreTests/Resources/', import.meta.url);

test('export-frames: the Swift parity fixtures are up to date (run node web/tools/export-frames.mjs)', () => {
  for (const [name, body] of Object.entries(outputs())) {
    assert.equal(readFileSync(fileURLToPath(new URL(name, RES)), 'utf8'), body, name);
  }
});

test('export-frames: five times, still has no boat, raw is untrimmed', () => {
  const out = outputs();
  const f = JSON.parse(out['sail-7Q2K-frames.json']);
  assert.deepEqual(f.times.map(x => x.t), TIMES);
  assert.equal(f.times[0].drawn, 0);
  assert.equal(f.times.at(-1).boat, null);
  assert.ok(f.times.slice(1, -1).every(x => x.boat && x.live));
  const raw = JSON.parse(out['sail-7Q2K-raw.json']);
  const sail = JSON.parse(readFileSync(fileURLToPath(new URL('../sails/7Q2K/sail.json', import.meta.url)), 'utf8'));
  assert.ok(raw.pts.length > sail.pts.length, 'raw keeps the hidden ends');
  assert.equal(raw.man.length, sail.man.length);
});
