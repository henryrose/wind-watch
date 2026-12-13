// /text2sail/: the next sail above the SAIL number (text-to-sail-upcoming §3). lib/next-sail.js does the work.
import { installNextSail } from '../lib/next-sail.js';

let storage = null;
try { storage = window.localStorage; } catch { /* storage blocked */ }
installNextSail({
  el: document.getElementById('next-sail'),
  config: window.WW_CONFIG || {},
  search: location.search,
  fixtureUrl: new URL('../../fixtures/t2s/next-sail.json', location.href).href,
  storage,
});
