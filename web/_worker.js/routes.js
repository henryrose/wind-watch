// Routing for the Pages worker (_worker.js/index.js). Pure apart from the `fetch` and `env.ASSETS` it is given.
//
// 1. windwatch.wilder-roses.com and www.wind.watch 301 to https://wind.watch with the path and query kept, so old
//    links, the old QR (/ios) and the app's privacy link keep working.
// 2. /r/<id>: the static page when the sail is static (sails/<id>/sail.json exists; the seven sails built by
//    tools/build-sails.mjs are served byte for byte as deployed); otherwise the replay from the text2sail proxy rendered with lib/pages-template.js `sharePage`
//    (`Cache-Control: public, max-age=60`); otherwise the static 404.
// 3. /replays/: the static page, unless the proxy lists at least one replay; then `listPage` over the API rows
//    followed by the static rows (de-duplicated by id).
// Everything else is a static asset; _redirects still applies to those. Any failure falls back to the static asset.
//
// Caching (`uncache`): the zone gives .js, .css and images 4 h in browsers and at the edge, whatever they are. While a
// deploy spreads, one page load can reach both the old and the new deployment, so two answers must never be stored:
// a 404 (the file is only in the other deployment), and a script or stylesheet asked for with another deployment's
// `?v=` (assets ignore the query, so the body is this deployment's file under the other one's URL).
import { listPage, sharePage } from '../lib/pages-template.js';
import { API_LIMIT, mergeRows } from '../lib/sails-source.js';
import { versionHTML } from '../lib/asset-version.js';

export const CANONICAL_HOST = 'wind.watch';
export const REDIRECT_HOSTS = new Set(['windwatch.wilder-roses.com', 'www.wind.watch']);
/** The proxy's origin: the site itself (wind.watch/v1/* is the Worker route). Pages env `SAILS_API` overrides it. */
export const DEFAULT_SAILS_API = `https://${CANONICAL_HOST}`;
const SHARE = /^\/r\/([A-HJ-NP-Z2-9]{4,8})\/?$/;
const LIST = /^\/replays\/?$/;

const html = (body, version) => new Response(body && version ? versionHTML(body, version) : body, { headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'public, max-age=60' } });

async function api(deps, env, path) {
  const base = (env.SAILS_API || DEFAULT_SAILS_API).replace(/\/+$/, '');
  const res = await deps.fetch(`${base}${path}`, { headers: { Accept: 'application/json' }, cf: { cacheTtl: 60 } });
  if (res.status !== 200) return null;
  return res.json();
}

async function isStatic(env, u, id) {
  try {
    const res = await env.ASSETS.fetch(new Request(new URL(`/sails/${id}/sail.json`, u), { method: 'HEAD' }));
    return res.ok && (res.headers.get('Content-Type') ?? '').includes('json');
  } catch { return false; }
}

function uncache(res, u, version) {
  const foreign = version && /\.(?:js|css)$/.test(u.pathname) && u.searchParams.get('v') !== version;
  if (res.status !== 404 && !foreign) return res;
  const out = new Response(res.body, res); // ASSETS responses have immutable headers
  out.headers.set('Cache-Control', 'no-store');
  return out;
}

/** `deps`: `fetch`, `version` (this deployment's asset id, _worker.js/version.js; '' = unversioned), `now` (tests). */
export async function handle(request, env, deps = { fetch: globalThis.fetch }) {
  return uncache(await route(request, env, deps), new URL(request.url), deps.version);
}

async function route(request, env, deps) {
  const u = new URL(request.url);
  if (REDIRECT_HOSTS.has(u.hostname)) return Response.redirect(`https://${CANONICAL_HOST}${u.pathname}${u.search}`, 301);
  const method = request.method;
  if (method !== 'GET' && method !== 'HEAD') return env.ASSETS.fetch(request);

  const share = SHARE.exec(u.pathname);
  if (share) {
    // "Is this sail static?" is asked of its data file: every static sail has sails/<id>/sail.json, and a missing one
    // is a 404. The JSON type is checked too: without 404.html, Pages would answer with the home page as a 200.
    if (await isStatic(env, u, share[1])) return env.ASSETS.fetch(request);
    if (!u.pathname.endsWith('/')) return Response.redirect(`${u.origin}${u.pathname}/${u.search}`, 308); // as Pages does for static pages
    try {
      const detail = await api(deps, env, `/v1/replays/${share[1]}`);
      if (detail?.id === share[1] && Array.isArray(detail.pts)) return html(method === 'HEAD' ? null : sharePage(detail), deps.version);
    } catch { /* not in text2sail either */ }
    return env.ASSETS.fetch(request); // 404.html, status 404
  }

  if (LIST.test(u.pathname)) {
    try {
      const listed = await api(deps, env, `/v1/replays?limit=${API_LIMIT}`);
      const rows = Array.isArray(listed?.replays) ? listed.replays : [];
      if (rows.length) {
        let all = rows;
        try {
          const stat = await env.ASSETS.fetch(new Request(new URL('/sails/sails.json', u), { method: 'GET' }));
          if (stat.ok) all = mergeRows(rows, (await stat.json()).sails ?? []);
        } catch { /* API rows alone */ }
        all.sort((a, b) => Date.parse(b.start) - Date.parse(a.start));
        return html(method === 'HEAD' ? null : listPage(all, deps.now ? deps.now() : Date.now()), deps.version);
      }
    } catch { /* static list */ }
  }
  return env.ASSETS.fetch(request);
}
