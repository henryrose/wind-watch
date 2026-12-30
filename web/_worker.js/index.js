// Cloudflare Pages advanced-mode worker (directory form: wrangler bundles the imports on `pages deploy`).
// One canonical host, plus server-rendered Sail Replays pages for replays that exist only in text2sail
// (docs/capabilities/t2s-endpoints.md §4.3). The logic lives in routes.js so node --test can import it;
// only the default export is allowed in this file (workerd rejects other named exports).
import { handle } from './routes.js';
import { VERSION } from './version.js';

export default {
  fetch(request, env) {
    return handle(request, env, { fetch: (u, init) => fetch(u, init), version: VERSION });
  },
};
