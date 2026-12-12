// Where Sail Replays data comes from (docs/capabilities/t2s-endpoints.md §4.3): the Worker's text2sail proxy
// (/v1/replays on the site's own origin) first, the static files baked by tools/build-sails.mjs as the fallback.
// Pure: `fetch` is passed in, so node --test covers the whole matrix.
//
// The list merges: when the API has replays, they come first and the static sails follow (de-duplicated by id),
// so Henry's pre-API sails stay listed until they are republished through the app. When the API is absent,
// failing or empty, the static list alone is the answer.

export const API_LIMIT = 50;

/**
 * The proxy base for this page: `null` = don't ask the API (fixture mode, `?sails=static`, or config
 * `sailsBase: null`); `""` = this origin (wind.watch serves /v1/* through the Worker route).
 */
export function sailsBase(config, search = '') {
  const q = new URLSearchParams(search);
  if (q.get('sails') === 'static' || q.get('fixture') === '1') return null;
  const base = config?.sailsBase;
  if (base === null) return null;
  return typeof base === 'string' ? base.replace(/\/+$/, '') : '';
}

async function json(fetch, url, init) {
  const res = await fetch(url, init);
  if (!res.ok || res.status === 204) throw new Error(`${url}: ${res.status}`);
  return res.json();
}

/** Union by id, first list wins. */
export function mergeRows(first, second) {
  const seen = new Set();
  const out = [];
  for (const r of [...first, ...second]) if (r?.id && !seen.has(r.id)) { seen.add(r.id); out.push(r); }
  return out;
}

/** → `{ rows, source: 'api' | 'static' }`, rows newest first. */
export async function loadRows({ apiBase = '', root = '../', fetch = globalThis.fetch, limit = API_LIMIT } = {}) {
  const fromStatic = () => json(fetch, `${root}sails/sails.json`, { cache: 'no-cache' }).then(d => d.sails ?? []);
  let api = [];
  if (apiBase !== null) {
    try {
      const d = await json(fetch, `${apiBase}/v1/replays?limit=${limit}`);
      api = Array.isArray(d.replays) ? d.replays : [];
    } catch { api = []; }
  }
  if (!api.length) return { rows: await fromStatic(), source: 'static' };
  let rows;
  try { rows = mergeRows(api, await fromStatic()); } catch { rows = api; }
  rows.sort((a, b) => Date.parse(b.start) - Date.parse(a.start));
  return { rows, source: 'api' };
}

/** → `{ detail, source }` for one replay: the API's copy, else the static `sails/<id>/sail.json`. */
export async function loadDetail({ apiBase = '', root = '../../', id, fetch = globalThis.fetch } = {}) {
  if (apiBase !== null) {
    try { return { detail: await json(fetch, `${apiBase}/v1/replays/${encodeURIComponent(id)}`), source: 'api' }; } catch { /* fall back */ }
  }
  return { detail: await json(fetch, `${root}sails/${id}/sail.json`), source: 'static' };
}
