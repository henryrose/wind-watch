// text2sail public reads, proxied (docs/capabilities/t2s-endpoints.md §4.2, DESIGN §4.2c).
//
// Three routes on wind.watch map onto text2sail's nameless public API. Each answer is kept in KV with its
// status and ETag: younger than 60 s it is served without asking text2sail; older, text2sail is asked
// (4 s timeout). 200, 204 and 404 answers replace the copy. When text2sail errors or times out, a copy
// younger than a day is served with `X-WW-Stale: <age s>`; with no usable copy the answer is 503.
//
// A replay text2sail doesn't have may be one of the site's own sails (web/sails/<id>/): on its 404 the Worker
// asks the site for that file, so a `wind.watch/r/<id>` link opens in the app as well as on the web.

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
  /** The replay id to look for among the site's static sails when text2sail answers 404. */
  staticId?: string;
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
    return { upstreamPath: `/api/v1/public/replays/${id}`, kvKey: `t2s:replay:${id}`, transform: (b) => rewriteMedia(b, id), staticId: id };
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

/**
 * One of the site's static sails (`web/sails/<id>/sail.json`, the same shape as text2sail's detail) with absolute
 * media URLs, or null. The site may answer a missing file with an HTML page, so the type and the id are checked.
 */
async function staticSail(id: string): Promise<string | null> {
  const dir = `${SITE_ORIGIN}/sails/${id}/`;
  try {
    const res = await fetch(`${dir}sail.json`, {
      headers: { Accept: "application/json" },
      signal: AbortSignal.timeout(T2S_UPSTREAM_TIMEOUT_MS),
    });
    if (res.status !== 200 || !(res.headers.get("Content-Type") ?? "").includes("json")) return null;
    const detail = await res.json<Record<string, unknown>>();
    if (detail.id !== id) return null;
    return JSON.stringify({ ...detail, still: `${dir}still.png`, video: `${dir}replay.mp4` });
  } catch (e) {
    console.error(`static sail ${id}: ${e instanceof Error ? e.message : String(e)}`);
    return null;
  }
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

  if (upstream?.status === 404 && target.staticId) {
    const body = await staticSail(target.staticId);
    if (body !== null) {
      const meta: ProxyMeta = { status: 200, etag: await o.etagFor(body), fetchedAt: now, contentType: "application/json; charset=utf-8" };
      await env.WIND.put(target.kvKey, body, { metadata: meta, expirationTtl: T2S_STALE_MAX_S });
      return respond(request, body, meta, o, null);
    }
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

// ---------------------------------------------------------------------------
// Replay media (docs/capabilities/replays-share.md §4.4)
//
// `/v1/replays/<id>/still.png` and `/replay.mp4` pass through to text2sail's public media behind
// `caches.default`, keyed by the full URL (the `?v` changes when a sail is re-rendered). Full 200s are kept
// for the upstream `Cache-Control` max-age clamped to 60 s … 1 y; 404s for 60 s. A `Range` request (the MP4
// in a <video>) goes straight to text2sail and is never cached (§5 S10).

export const MEDIA_FILES = ["still.png", "replay.mp4"] as const;
export type MediaFile = (typeof MEDIA_FILES)[number];
export const MEDIA_MIN_S = 60;
export const MEDIA_MAX_S = 31_536_000;
const MEDIA_TIMEOUT_MS = 15_000;

/** `{id, file}` for a media path, `"bad"` for a media path with an id text2sail never issues, else null. */
export function mediaTarget(url: URL): { id: string; file: MediaFile } | "bad" | null {
  const m = /^\/v1\/replays\/([^/]+)\/(still\.png|replay\.mp4)$/.exec(url.pathname);
  if (!m) return null;
  return REPLAY_ID.test(m[1]!) ? { id: m[1]!, file: m[2] as MediaFile } : "bad";
}

/** The max-age to keep a 200 for: the upstream one, clamped. */
export function mediaMaxAge(cacheControl: string | null): number {
  const m = /max-age=(\d+)/.exec(cacheControl ?? "");
  const s = m ? Number(m[1]) : MEDIA_MIN_S;
  return Math.min(MEDIA_MAX_S, Math.max(MEDIA_MIN_S, s));
}

export async function serveMedia(
  request: Request,
  env: ProxyEnv,
  t: { id: string; file: MediaFile },
  cors: Record<string, string>,
  cache: Cache = caches.default,
): Promise<Response> {
  const url = new URL(request.url);
  const head = request.method === "HEAD";
  const key = new Request(url.toString(), { method: "GET" });
  const range = request.headers.get("Range");
  const origin = (env.T2S_ORIGIN || T2S_DEFAULT_ORIGIN).replace(/\/+$/, "");
  const upstreamUrl = `${origin}/api/v1/public/replays/${t.id}/${t.file}${url.search}`;

  if (!range) {
    const hit = await cache.match(key);
    if (hit) return head ? new Response(null, { status: hit.status, headers: hit.headers }) : hit;
  }

  let upstream: Response;
  try {
    upstream = await fetch(upstreamUrl, {
      headers: range ? { Range: range } : {},
      signal: AbortSignal.timeout(MEDIA_TIMEOUT_MS),
    });
  } catch (e) {
    console.error(`t2s media: ${t.id}/${t.file}: ${e instanceof Error ? e.message : String(e)}`);
    return new Response(null, { status: 503, headers: { "Cache-Control": "no-store", ...cors } });
  }

  const headers = new Headers(cors);
  for (const h of ["Content-Type", "Content-Length", "Content-Range", "Accept-Ranges", "ETag", "Last-Modified"]) {
    const v = upstream.headers.get(h);
    if (v) headers.set(h, v);
  }

  if (range || (upstream.status !== 200 && upstream.status !== 404)) {
    headers.set("Cache-Control", upstream.status === 206 ? (upstream.headers.get("Cache-Control") ?? "public, max-age=60") : "no-store");
    return new Response(head ? null : upstream.body, { status: upstream.status, headers });
  }

  if (upstream.status === 404) {
    headers.delete("Content-Length");
    headers.set("Cache-Control", `public, max-age=${MEDIA_MIN_S}`);
    const res = new Response(null, { status: 404, headers });
    await cache.put(key, res.clone());
    return res;
  }

  headers.set("Cache-Control", `public, max-age=${mediaMaxAge(upstream.headers.get("Cache-Control"))}`);
  const body = await upstream.arrayBuffer();
  const res = new Response(body, { status: 200, headers });
  await cache.put(key, res.clone());
  return head ? new Response(null, { status: 200, headers }) : res;
}

// ---------------------------------------------------------------------------
// Purge (§4.4, §5 S7): text2sail calls this on unshare and account deletion.

export interface PurgeEnv extends ProxyEnv {
  PURGE_SECRET?: string;
}

export const PURGE_PER_MINUTE = 60;
let purgeWindow = { start: 0, count: 0 };

/** Test hook: forget the rate window. */
export function resetPurgeRate(): void {
  purgeWindow = { start: 0, count: 0 };
}

/** Constant-time string compare (lengths are not secret: the secret's length is fixed). */
export function safeEqual(a: string, b: string): boolean {
  const ea = new TextEncoder().encode(a);
  const eb = new TextEncoder().encode(b);
  let diff = ea.length ^ eb.length;
  for (let i = 0; i < Math.max(ea.length, eb.length); i++) diff |= (ea[i] ?? 0) ^ (eb[i] ?? 0);
  return diff === 0;
}

/**
 * `POST /v1/internal/purge` `{id}` with `Authorization: Bearer <PURGE_SECRET>`: drops the detail copy, every
 * list copy and both media URLs (without `?v`; versioned URLs can't be listed, and nothing links them once
 * the detail is gone). 204 even when nothing matched; 401 without the secret; 429 past 60 a minute.
 */
export async function purge(request: Request, env: PurgeEnv, cors: Record<string, string>, cache: Cache = caches.default, now = Date.now()): Promise<Response> {
  const secret = env.PURGE_SECRET ?? "";
  const auth = request.headers.get("Authorization") ?? "";
  const given = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  const plain = (status: number) => new Response(null, { status, headers: { "Cache-Control": "no-store", ...cors } });
  if (!secret || !safeEqual(given, secret)) return plain(401);

  if (now - purgeWindow.start >= 60_000) purgeWindow = { start: now, count: 0 };
  if (++purgeWindow.count > PURGE_PER_MINUTE) return plain(429);

  let id: unknown;
  try {
    id = ((await request.json()) as { id?: unknown }).id;
  } catch {
    return plain(400);
  }
  if (typeof id !== "string" || id.length > 16) return plain(400);
  if (!REPLAY_ID.test(id)) return plain(204);

  await env.WIND.delete(`t2s:replay:${id}`);
  let cursor: string | undefined;
  do {
    const page: KVNamespaceListResult<unknown, string> = await env.WIND.list(cursor ? { prefix: "t2s:replays:", cursor } : { prefix: "t2s:replays:" });
    await Promise.all(page.keys.map((k) => env.WIND.delete(k.name)));
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor);
  const origins = new Set([new URL(request.url).origin, SITE_ORIGIN]);
  for (const o of origins) for (const f of MEDIA_FILES) await cache.delete(new Request(`${o}/v1/replays/${id}/${f}`));
  return plain(204);
}
