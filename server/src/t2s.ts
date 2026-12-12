// text2sail public reads, proxied (docs/capabilities/t2s-endpoints.md §4.2, DESIGN §4.2c).
//
// Three routes on wind.watch map onto text2sail's nameless public API. Each answer is kept in KV with its
// status and ETag: younger than 60 s it is served without asking text2sail; older, text2sail is asked
// (4 s timeout). 200, 204 and 404 answers replace the copy. When text2sail errors or times out, a copy
// younger than a day is served with `X-WW-Stale: <age s>`; with no usable copy the answer is 503.

import {
  SITE_ORIGIN,
  T2S_DEFAULT_ORIGIN,
  T2S_FRESH_S,
  T2S_STALE_MAX_S,
  T2S_UPSTREAM_TIMEOUT_MS,
} from "./config.js";

/** KV metadata beside a proxied body. */
export interface ProxyMeta {
  status: number;
  etag: string | null;
  /** Epoch ms when text2sail answered. */
  fetchedAt: number;
  contentType: string | null;
}

export interface ProxyEnv {
  WIND: KVNamespace;
  T2S_ORIGIN?: string;
}

export interface ProxyTarget {
  /** Path and query on text2sail. */
  upstreamPath: string;
  kvKey: string;
  /** Rewrites a 200 body before it is stored (replay media paths). */
  transform?: (body: string) => string;
}

/** Replay ids text2sail issues (no I, O, 0, 1). Anything else 404s without a KV read or an upstream call. */
export const REPLAY_ID = /^[A-HJ-NP-Z2-9]{4,8}$/;

const CACHED_STATUSES = new Set([200, 204, 404]);

/**
 * The text2sail route for a wind.watch path, or null when the path is not a proxied one.
 * `/v1/replays` takes only `limit`, `since` and `venue`, re-serialised in that order (cache keys can't be
 * poisoned); invalid values are a 400 here, before any upstream call (dossier §5 S4).
 */
export function proxyTarget(url: URL): ProxyTarget | { error: number; code: string } | null {
  if (url.pathname === "/v1/sails/next") return { upstreamPath: "/api/v1/public/next-sail", kvKey: "t2s:next" };
  if (url.pathname === "/v1/replays") {
    const q = url.searchParams;
    const limitRaw = q.get("limit");
    const since = q.get("since");
    const venue = q.get("venue");
    let limit = 20;
    if (limitRaw !== null) {
      if (!/^\d{1,4}$/.test(limitRaw)) return { error: 400, code: "bad_limit" };
      limit = Math.min(50, Math.max(1, Number(limitRaw)));
    }
    if (since !== null && (since.length > 40 || Number.isNaN(Date.parse(since)))) return { error: 400, code: "bad_since" };
    if (venue !== null && venue.length > 60) return { error: 400, code: "bad_venue" };
    const up = new URLSearchParams({ limit: String(limit) });
    if (since !== null) up.set("since", since);
    if (venue !== null) up.set("venue", venue);
    const key = `t2s:replays:${limit}:${encodeURIComponent(since ?? "")}:${encodeURIComponent((venue ?? "").toLowerCase())}`;
    return { upstreamPath: `/api/v1/public/replays?${up}`, kvKey: key };
  }
  const m = /^\/v1\/replays\/([^/]+)$/.exec(url.pathname);
  if (m) {
    const id = m[1]!;
    if (!REPLAY_ID.test(id)) return { error: 404, code: "not_found" };
    return { upstreamPath: `/api/v1/public/replays/${id}`, kvKey: `t2s:replay:${id}`, transform: (b) => rewriteMedia(b, id) };
  }
  return null;
}

/**
 * Replay media move from text2sail paths to wind.watch (the media proxy ships in replays-share):
 * `/api/v1/public/replays/7Q2K/still.png?v=…` → `https://wind.watch/v1/replays/7Q2K/still.png?v=…`.
 */
export function rewriteMedia(body: string, id: string): string {
  let detail: Record<string, unknown>;
  try {
    detail = JSON.parse(body) as Record<string, unknown>;
  } catch {
    return body;
  }
  for (const k of ["still", "video"] as const) {
    const v = detail[k];
    if (typeof v !== "string") continue;
    const m = /^\/api\/v1\/public\/replays\/([^/]+)\/(still\.png|replay\.mp4)(\?.*)?$/.exec(v);
    if (m && m[1] === id) detail[k] = `${SITE_ORIGIN}/v1/replays/${id}/${m[2]}${m[3] ?? ""}`;
  }
  return JSON.stringify(detail);
}

export interface ProxyOptions {
  /** Epoch ms; tests move the clock. */
  now?: number;
  /** CORS headers of the Worker. */
  cors: Record<string, string>;
  etagFor: (body: string) => Promise<string>;
  etagMatches: (ifNoneMatch: string | null, etag: string) => boolean;
}

/** Serve one proxied read (see the file comment). */
export async function serveProxied(request: Request, env: ProxyEnv, target: ProxyTarget, o: ProxyOptions): Promise<Response> {
  const now = o.now ?? Date.now();
  const stored = await env.WIND.getWithMetadata<ProxyMeta>(target.kvKey);
  const copy = stored.value !== null && stored.metadata ? { body: stored.value, meta: stored.metadata } : null;
  const age = copy ? Math.max(0, Math.floor((now - copy.meta.fetchedAt) / 1000)) : Infinity;
  if (copy && age < T2S_FRESH_S) return respond(request, copy.body, copy.meta, o, null);

  const origin = (env.T2S_ORIGIN || T2S_DEFAULT_ORIGIN).replace(/\/+$/, "");
  let upstream: Response | null = null;
  try {
    upstream = await fetch(origin + target.upstreamPath, {
      headers: { Accept: "application/json" },
      signal: AbortSignal.timeout(T2S_UPSTREAM_TIMEOUT_MS),
    });
  } catch (e) {
    console.error(`t2s: ${target.upstreamPath}: ${e instanceof Error ? e.message : String(e)}`);
  }

  if (upstream && CACHED_STATUSES.has(upstream.status)) {
    let body = upstream.status === 204 ? "" : await upstream.text();
    if (upstream.status === 200 && target.transform) body = target.transform(body);
    // The upstream ETag stays valid unless the body was rewritten.
    const rewritten = upstream.status === 200 && target.transform !== undefined;
    const etag = upstream.status === 204 ? null : (!rewritten && upstream.headers.get("ETag")) || (await o.etagFor(body));
    const meta: ProxyMeta = { status: upstream.status, etag, fetchedAt: now, contentType: upstream.headers.get("Content-Type") };
    // KV's minimum TTL is 60 s; keep the copy for the whole stale window.
    await env.WIND.put(target.kvKey, body, { metadata: meta, expirationTtl: T2S_STALE_MAX_S });
    return respond(request, body, meta, o, null);
  }

  if (upstream) console.error(`t2s: ${target.upstreamPath}: upstream ${upstream.status}`);
  if (copy && age < T2S_STALE_MAX_S) return respond(request, copy.body, copy.meta, o, age);
  return new Response(request.method === "HEAD" ? null : JSON.stringify({ error: "upstream" }), {
    status: 503,
    headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-cache", ...o.cors },
  });
}

function respond(request: Request, body: string, meta: ProxyMeta, o: ProxyOptions, staleAge: number | null): Response {
  const headers: Record<string, string> = { "Cache-Control": "public, max-age=60", ...o.cors };
  if (meta.contentType && meta.status !== 204) headers["Content-Type"] = meta.contentType;
  if (meta.etag) headers.ETag = meta.etag;
  if (staleAge !== null) headers["X-WW-Stale"] = String(staleAge);
  if (meta.status === 200 && meta.etag && o.etagMatches(request.headers.get("If-None-Match"), meta.etag)) {
    return new Response(null, { status: 304, headers });
  }
  const empty = request.method === "HEAD" || meta.status === 204;
  return new Response(empty ? null : body, { status: meta.status, headers });
}
