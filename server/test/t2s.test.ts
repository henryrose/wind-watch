import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { SELF, env } from "cloudflare:test";
import { etagFor, etagMatches } from "../src/index.js";
import { mediaMaxAge, mediaTarget, proxyTarget, purge, resetPurgeRate, rewriteMedia, safeEqual, serveMedia, serveProxied, type ProxyMeta, type ProxyTarget } from "../src/t2s.js";
// text2sail's three public bodies (fixtures/t2s/, written by web/tools/t2s-fixtures.mjs from the static sails).
import NEXT from "../../fixtures/t2s/next-sail.json";
import REPLAYS from "../../fixtures/t2s/replays-list.json";
import DETAIL from "../../fixtures/t2s/replay-7Q2K.json";
// The site's own copy of the same sail.
import STATIC from "../../web/sails/7Q2K/sail.json";

// text2sail proxy (docs/capabilities/t2s-endpoints.md §4.2). Upstream is a stubbed global fetch; the clock is
// passed to serveProxied directly, and routing is exercised through SELF.

const ORIGIN = "https://text2sail.test";
const CORS = { "Access-Control-Allow-Origin": "*" };
const T0 = Date.parse("2026-12-12T18:00:00Z");

const SITE = "https://wind.watch";

interface Upstream { calls: string[] }

/** `site` answers the static-sail lookup after a 404; by default the home page as 200 HTML, as Pages does for a missing file. */
function upstream(
  answer: (url: URL) => Response | Promise<Response>,
  site: (url: URL) => Response | Promise<Response> = () => new Response("<!doctype html>", { headers: { "Content-Type": "text/html; charset=utf-8" } }),
): Upstream {
  const u: Upstream = { calls: [] };
  vi.stubGlobal("fetch", async (input: RequestInfo | URL, init?: RequestInit) => {
    const req = new Request(input, init);
    u.calls.push(req.url);
    const url = new URL(req.url);
    if (url.origin === SITE && url.pathname.startsWith("/sails/")) return site(url);
    if (url.origin !== ORIGIN) throw new Error(`unexpected outbound fetch: ${req.url}`);
    return answer(url);
  });
  return u;
}

const json = (status: number, data: unknown, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json; charset=utf-8", ...headers } });

const testEnv = () => ({ WIND: env.WIND, T2S_ORIGIN: ORIGIN });
const target = (url: string) => proxyTarget(new URL(url)) as ProxyTarget;
const serve = (url: string, now: number, init?: RequestInit) =>
  serveProxied(new Request(url, init), testEnv(), target(url), { now, cors: CORS, etagFor, etagMatches });

beforeEach(async () => {
  const list = await env.WIND.list({ prefix: "t2s:" });
  await Promise.all(list.keys.map((k) => env.WIND.delete(k.name)));
  vi.stubGlobal("fetch", async (input: RequestInfo | URL) => {
    throw new Error(`unmocked fetch: ${new Request(input).url}`);
  });
});

afterEach(() => vi.unstubAllGlobals());

describe("serveProxied", () => {
  it("fetches, stores, then serves a fresh copy without asking text2sail", async () => {
    const u = upstream(() => json(200, NEXT, { ETag: '"sha256-0123456789abcdef"' }));
    const first = await serve("https://wind.watch/v1/sails/next", T0);
    expect(first.status).toBe(200);
    expect(first.headers.get("Cache-Control")).toBe("public, max-age=60");
    expect(first.headers.get("ETag")).toBe('"sha256-0123456789abcdef"');
    expect(first.headers.get("Access-Control-Allow-Origin")).toBe("*");
    expect(await first.json()).toEqual(NEXT);
    const again = await serve("https://wind.watch/v1/sails/next", T0 + 59_000);
    expect(again.status).toBe(200);
    expect(await again.json()).toEqual(NEXT);
    expect(u.calls).toEqual([`${ORIGIN}/api/v1/public/next-sail`]);
    const stored = await env.WIND.getWithMetadata<ProxyMeta>("t2s:next");
    expect(stored.metadata).toMatchObject({ status: 200, fetchedAt: T0 });
  });

  it("asks text2sail again after 60 s", async () => {
    const u = upstream(() => json(200, NEXT));
    await serve("https://wind.watch/v1/sails/next", T0);
    await serve("https://wind.watch/v1/sails/next", T0 + 61_000);
    expect(u.calls).toHaveLength(2);
  });

  it("serves the stale copy with X-WW-Stale when text2sail fails", async () => {
    upstream(() => json(200, NEXT));
    await serve("https://wind.watch/v1/sails/next", T0);
    upstream(() => json(500, { error: "boom" }));
    const res = await serve("https://wind.watch/v1/sails/next", T0 + 120_000);
    expect(res.status).toBe(200);
    expect(res.headers.get("X-WW-Stale")).toBe("120");
    expect(await res.json()).toEqual(NEXT);
    upstream(() => { throw new Error("connect refused"); });
    const down = await serve("https://wind.watch/v1/sails/next", T0 + 3_600_000);
    expect(down.headers.get("X-WW-Stale")).toBe("3600");
  });

  it("503 when text2sail is down and there is no usable copy", async () => {
    upstream(() => { throw new Error("timeout"); });
    const res = await serve("https://wind.watch/v1/sails/next", T0);
    expect(res.status).toBe(503);
    expect(await res.json()).toEqual({ error: "upstream" });
    // A copy older than a day is not served.
    upstream(() => json(200, NEXT));
    await serve("https://wind.watch/v1/sails/next", T0);
    upstream(() => json(502, {}));
    expect((await serve("https://wind.watch/v1/sails/next", T0 + 86_401_000)).status).toBe(503);
  });

  it("passes 204 through, empty, and caches it", async () => {
    const u = upstream(() => new Response(null, { status: 204 }));
    const res = await serve("https://wind.watch/v1/sails/next", T0);
    expect(res.status).toBe(204);
    expect(await res.text()).toBe("");
    expect(res.headers.get("ETag")).toBeNull();
    expect((await serve("https://wind.watch/v1/sails/next", T0 + 30_000)).status).toBe(204);
    expect(u.calls).toHaveLength(1);
  });

  it("caches a 404 detail", async () => {
    const u = upstream(() => json(404, { error: "not_found" }));
    expect((await serve("https://wind.watch/v1/replays/ABCD", T0)).status).toBe(404);
    expect((await serve("https://wind.watch/v1/replays/ABCD", T0 + 10_000)).status).toBe(404);
    expect(u.calls).toEqual([`${ORIGIN}/api/v1/public/replays/ABCD`, `${SITE}/sails/ABCD/sail.json`]);
  });

  it("answers with the site's static sail when text2sail doesn't have the replay, and caches it", async () => {
    const u = upstream(() => json(404, { error: "not_found" }), () => json(200, STATIC));
    const res = await serve("https://wind.watch/v1/replays/7Q2K", T0);
    expect(res.status).toBe(200);
    expect(res.headers.get("Content-Type")).toContain("application/json");
    const body = await res.json<typeof STATIC>();
    expect(body.still).toBe("https://wind.watch/sails/7Q2K/still.png");
    expect(body.video).toBe("https://wind.watch/sails/7Q2K/replay.mp4");
    expect({ ...body, still: STATIC.still, video: STATIC.video }).toEqual(STATIC);
    expect(res.headers.get("ETag")).toBe(await etagFor(JSON.stringify(body)));
    expect((await serve("https://wind.watch/v1/replays/7Q2K", T0 + 30_000)).status).toBe(200);
    expect(u.calls).toHaveLength(2);
  });

  it("prefers text2sail's copy, and never looks for a static sail when text2sail is down or for other routes", async () => {
    const both = upstream(() => json(200, DETAIL), () => json(200, STATIC));
    expect((await (await serve("https://wind.watch/v1/replays/7Q2K", T0)).json<typeof DETAIL>()).still).toContain("/v1/replays/7Q2K/");
    const down = upstream(() => json(500, {}), () => json(200, STATIC));
    expect((await serve("https://wind.watch/v1/replays/9DQF", T0)).status).toBe(503);
    const list = upstream(() => json(404, {}), () => json(200, STATIC));
    expect((await serve("https://wind.watch/v1/replays", T0)).status).toBe(404);
    for (const u of [both, down, list]) expect(u.calls).toHaveLength(1);
  });

  it("stays 404 when the site fails, has no such file, or answers with another sail", async () => {
    const answers = [
      () => { throw new Error("connect refused"); },
      () => json(404, {}),
      () => json(200, { ...STATIC, id: "9DQF" }),
      () => new Response("not json", { headers: { "Content-Type": "application/json" } }),
    ];
    for (const [i, site] of answers.entries()) {
      upstream(() => json(404, { error: "not_found" }), site);
      const res = await serve("https://wind.watch/v1/replays/7Q2K", T0 + i * 61_000);
      expect(res.status).toBe(404);
      expect(await res.json()).toEqual({ error: "not_found" });
    }
  });

  it("an unshared replay goes back to 404", async () => {
    upstream(() => json(200, DETAIL));
    await serve("https://wind.watch/v1/replays/7Q2K", T0);
    upstream(() => json(404, { error: "not_found" }));
    expect((await serve("https://wind.watch/v1/replays/7Q2K", T0 + 61_000)).status).toBe(404);
  });

  it("304 on a matching If-None-Match; HEAD has no body", async () => {
    upstream(() => json(200, NEXT, { ETag: '"sha256-0123456789abcdef"' }));
    await serve("https://wind.watch/v1/sails/next", T0);
    const res = await serve("https://wind.watch/v1/sails/next", T0 + 1000, { headers: { "If-None-Match": '"sha256-0123456789abcdef"' } });
    expect(res.status).toBe(304);
    const head = await serve("https://wind.watch/v1/sails/next", T0 + 1000, { method: "HEAD" });
    expect(head.status).toBe(200);
    expect(await head.text()).toBe("");
  });

  it("rewrites replay media onto wind.watch and re-hashes the body", async () => {
    upstream(() => json(200, DETAIL, { ETag: '"sha256-upstreamupstream"' }));
    const res = await serve("https://wind.watch/v1/replays/7Q2K", T0);
    const body = await res.json<typeof DETAIL>();
    expect(body.still).toBe("https://wind.watch/v1/replays/7Q2K/still.png?v=1765000000");
    expect(body.video).toBe("https://wind.watch/v1/replays/7Q2K/replay.mp4?v=1765000000");
    expect(res.headers.get("ETag")).toBe(await etagFor(JSON.stringify(body)));
    // Everything but the two media URLs passes through untouched (track, stats, shore).
    expect({ ...body, still: DETAIL.still, video: DETAIL.video }).toEqual(DETAIL);
  });

  it("passes the replays list through byte for byte with text2sail's ETag", async () => {
    const text = JSON.stringify(REPLAYS);
    const u = upstream(() => new Response(text, { headers: { "Content-Type": "application/json; charset=utf-8", ETag: '"sha256-listlistlistlist"' } }));
    const res = await serve("https://wind.watch/v1/replays?limit=20", T0);
    expect(u.calls).toEqual([`${ORIGIN}/api/v1/public/replays?limit=20`]);
    expect(res.status).toBe(200);
    expect(await res.text()).toBe(text);
    expect(res.headers.get("ETag")).toBe('"sha256-listlistlistlist"');
    expect(REPLAYS.total).toBe(REPLAYS.replays.length);
  });
});

describe("proxyTarget", () => {
  const t = (u: string) => proxyTarget(new URL(u));
  it("maps the three routes and nothing else", () => {
    expect(t("https://wind.watch/v1/sails/next")).toMatchObject({ upstreamPath: "/api/v1/public/next-sail", kvKey: "t2s:next" });
    expect(t("https://wind.watch/v1/replays/7Q2K")).toMatchObject({ upstreamPath: "/api/v1/public/replays/7Q2K", kvKey: "t2s:replay:7Q2K" });
    expect(t("https://wind.watch/v1/wind")).toBeNull();
    expect(t("https://wind.watch/v1/replays/7Q2K/still.png")).toBeNull();
  });
  it("allow-lists and re-serialises the list query; clamps limit", () => {
    expect(t("https://wind.watch/v1/replays?foo=1&venue=Port%20Townsend%20Bay&limit=500&since=2026-12-01")).toEqual({
      upstreamPath: "/api/v1/public/replays?limit=50&since=2026-12-01&venue=Port+Townsend+Bay",
      kvKey: "t2s:replays:50:2026-12-01:port%20townsend%20bay",
    });
    expect(t("https://wind.watch/v1/replays")).toMatchObject({ upstreamPath: "/api/v1/public/replays?limit=20", kvKey: "t2s:replays:20::" });
  });
  it("rejects bad ids and bad parameters before any upstream call", () => {
    for (const id of ["..%2F..", "abcd", "IO01", "ABC", "ABCDEFGHJ"]) expect(t(`https://wind.watch/v1/replays/${id}`)).toEqual({ error: 404, code: "not_found" });
    expect(t("https://wind.watch/v1/replays?limit=ten")).toEqual({ error: 400, code: "bad_limit" });
    expect(t("https://wind.watch/v1/replays?since=yesterday")).toEqual({ error: 400, code: "bad_since" });
    expect(t(`https://wind.watch/v1/replays?venue=${"x".repeat(61)}`)).toEqual({ error: 400, code: "bad_venue" });
  });
  it("leaves foreign media paths alone", () => {
    expect(JSON.parse(rewriteMedia(JSON.stringify({ still: "https://elsewhere/still.png" }), "7Q2K")).still).toBe("https://elsewhere/still.png");
  });
});

describe("fetch routing", () => {
  it("serves /v1/sails/next through the proxy with CORS that exposes X-WW-Stale", async () => {
    // SELF uses wrangler.toml's T2S_ORIGIN; answer whatever origin it is.
    vi.stubGlobal("fetch", async () => json(200, NEXT));
    const res = await SELF.fetch("https://wind.watch/v1/sails/next");
    expect(res.status).toBe(200);
    expect(res.headers.get("Access-Control-Expose-Headers")).toContain("X-WW-Stale");
    expect(await res.json()).toEqual(NEXT);
  });
  it("404s a bad replay id without an upstream call", async () => {
    const res = await SELF.fetch("https://wind.watch/v1/replays/..%2Fetc");
    expect(res.status).toBe(404);
  });
});

describe("replay media proxy (replays-share §4.4)", () => {
  const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 1, 2, 3, 4]);
  const media = async (url: string, init?: RequestInit) => {
    const cache = await caches.open("t2s-media-test");
    const t = mediaTarget(new URL(url));
    if (!t || t === "bad") throw new Error("not a media url");
    return serveMedia(new Request(url, init), testEnv(), t, CORS, cache);
  };
  beforeEach(async () => {
    const cache = await caches.open("t2s-media-test");
    for (const f of ["still.png?v=1", "still.png?v=2", "replay.mp4", "still.png"]) await cache.delete(`https://wind.watch/v1/replays/7Q2K/${f}`);
    await cache.delete("https://wind.watch/v1/replays/ZZZZ/still.png");
  });

  it("routes only valid ids and the two file names", () => {
    expect(mediaTarget(new URL("https://wind.watch/v1/replays/7Q2K/still.png"))).toEqual({ id: "7Q2K", file: "still.png" });
    expect(mediaTarget(new URL("https://wind.watch/v1/replays/7Q2K/replay.mp4"))).toEqual({ id: "7Q2K", file: "replay.mp4" });
    expect(mediaTarget(new URL("https://wind.watch/v1/replays/7q2k/still.png"))).toBe("bad");
    expect(mediaTarget(new URL("https://wind.watch/v1/replays/7Q2K/other.png"))).toBeNull();
    expect(mediaTarget(new URL("https://wind.watch/v1/replays/7Q2K"))).toBeNull();
  });

  it("clamps the upstream max-age to 60 s … 1 y", () => {
    expect(mediaMaxAge(null)).toBe(60);
    expect(mediaMaxAge("public, max-age=5")).toBe(60);
    expect(mediaMaxAge("public, max-age=31536000, immutable")).toBe(31_536_000);
    expect(mediaMaxAge("max-age=999999999")).toBe(31_536_000);
  });

  it("caches a 200 by full URL: the second call does not reach text2sail, a new ?v does", async () => {
    const u = upstream((url) => {
      expect(url.pathname).toBe("/api/v1/public/replays/7Q2K/still.png");
      return new Response(PNG, { status: 200, headers: { "Content-Type": "image/png", "Cache-Control": "public, max-age=31536000, immutable" } });
    });
    const a = await media("https://wind.watch/v1/replays/7Q2K/still.png?v=1");
    expect(a.status).toBe(200);
    expect(a.headers.get("Content-Type")).toBe("image/png");
    expect(a.headers.get("Cache-Control")).toBe("public, max-age=31536000");
    expect(a.headers.get("Access-Control-Allow-Origin")).toBe("*");
    expect(new Uint8Array(await a.arrayBuffer())).toEqual(PNG);
    const b = await media("https://wind.watch/v1/replays/7Q2K/still.png?v=1");
    expect(b.status).toBe(200);
    expect(new Uint8Array(await b.arrayBuffer())).toEqual(PNG);
    expect(u.calls).toHaveLength(1);
    expect(u.calls[0]).toBe(`${ORIGIN}/api/v1/public/replays/7Q2K/still.png?v=1`);
    await (await media("https://wind.watch/v1/replays/7Q2K/still.png?v=2")).arrayBuffer();
    expect(u.calls).toHaveLength(2);
  });

  it("passes Range through and never caches the 206", async () => {
    const u = upstream(() =>
      new Response(PNG.subarray(0, 4), { status: 206, headers: { "Content-Type": "video/mp4", "Content-Range": "bytes 0-3/8", "Accept-Ranges": "bytes" } }),
    );
    for (let i = 0; i < 2; i++) {
      const r = await media("https://wind.watch/v1/replays/7Q2K/replay.mp4", { headers: { Range: "bytes=0-3" } });
      expect(r.status).toBe(206);
      expect(r.headers.get("Content-Range")).toBe("bytes 0-3/8");
      await r.arrayBuffer();
    }
    expect(u.calls).toHaveLength(2);
    // And no full copy was stored by the range requests.
    upstream(() => new Response(PNG, { status: 200, headers: { "Content-Type": "video/mp4" } }));
    const full = await media("https://wind.watch/v1/replays/7Q2K/replay.mp4");
    expect(full.status).toBe(200);
  });

  it("caches a 404 for 60 s and does not cache a 5xx", async () => {
    const u = upstream(() => new Response("nope", { status: 404 }));
    expect((await media("https://wind.watch/v1/replays/ZZZZ/still.png")).status).toBe(404);
    const again = await media("https://wind.watch/v1/replays/ZZZZ/still.png");
    expect(again.status).toBe(404);
    expect(again.headers.get("Cache-Control")).toBe("public, max-age=60");
    expect(u.calls).toHaveLength(1);
    const v = upstream(() => new Response("down", { status: 502 }));
    expect((await media("https://wind.watch/v1/replays/7Q2K/still.png")).status).toBe(502);
    expect((await media("https://wind.watch/v1/replays/7Q2K/still.png")).status).toBe(502);
    expect(v.calls).toHaveLength(2);
  });

  it("is routed by the Worker: a bad id 404s without an upstream call", async () => {
    const u = upstream(() => new Response(PNG, { status: 200 }));
    const r = await SELF.fetch("https://wind.watch/v1/replays/0OIl/still.png");
    expect(r.status).toBe(404);
    expect(u.calls).toHaveLength(0);
  });
});

describe("POST /v1/internal/purge (replays-share §4.4, S7)", () => {
  const SECRET = "s3cret-for-tests";
  const purgeEnv = () => ({ WIND: env.WIND, T2S_ORIGIN: ORIGIN, PURGE_SECRET: SECRET });
  const call = async (body: unknown, auth: string | null = `Bearer ${SECRET}`, e: { PURGE_SECRET?: string } = purgeEnv(), now = T0) => {
    const cache = await caches.open("t2s-media-test");
    const headers: Record<string, string> = { "Content-Type": "application/json" };
    if (auth) headers.Authorization = auth;
    return purge(new Request("https://wind.watch/v1/internal/purge", { method: "POST", headers, body: JSON.stringify(body) }), { WIND: env.WIND, ...e }, CORS, cache, now);
  };
  beforeEach(() => resetPurgeRate());

  it("401 without the right bearer, or when no secret is configured", async () => {
    expect((await call({ id: "7Q2K" }, null)).status).toBe(401);
    expect((await call({ id: "7Q2K" }, "Bearer wrong")).status).toBe(401);
    expect((await call({ id: "7Q2K" }, `Bearer ${SECRET}x`)).status).toBe(401);
    expect((await call({ id: "7Q2K" }, "Bearer ", {})).status).toBe(401);
    expect(safeEqual("abc", "abc")).toBe(true);
    expect(safeEqual("abc", "abd")).toBe(false);
  });

  it("is 401 through the Worker when the secret is unset, and 405 for GET", async () => {
    expect((await SELF.fetch("https://wind.watch/v1/internal/purge", { method: "POST", body: '{"id":"7Q2K"}' })).status).toBe(401);
    expect((await SELF.fetch("https://wind.watch/v1/internal/purge")).status).toBe(405);
  });

  it("204: the detail, every list copy and the media are gone; other keys stay", async () => {
    const meta: ProxyMeta = { status: 200, etag: '"x"', fetchedAt: T0, contentType: "application/json" };
    await env.WIND.put("t2s:replay:7Q2K", "{}", { metadata: meta });
    await env.WIND.put("t2s:replay:9MR4", "{}", { metadata: meta });
    await env.WIND.put("t2s:replays:20::", "[]", { metadata: meta });
    await env.WIND.put("t2s:replays:5::port%20townsend", "[]", { metadata: meta });
    await env.WIND.put("t2s:next", "{}", { metadata: meta });
    const cache = await caches.open("t2s-media-test");
    await cache.put("https://wind.watch/v1/replays/7Q2K/still.png", new Response("png", { headers: { "Cache-Control": "max-age=600" } }));
    await cache.put("https://wind.watch/v1/replays/7Q2K/replay.mp4", new Response("mp4", { headers: { "Cache-Control": "max-age=600" } }));

    expect((await call({ id: "7Q2K" })).status).toBe(204);
    expect(await env.WIND.get("t2s:replay:7Q2K")).toBeNull();
    expect((await env.WIND.list({ prefix: "t2s:replays:" })).keys).toHaveLength(0);
    expect(await env.WIND.get("t2s:replay:9MR4")).not.toBeNull();
    expect(await env.WIND.get("t2s:next")).not.toBeNull();
    expect(await cache.match("https://wind.watch/v1/replays/7Q2K/still.png")).toBeUndefined();
    expect(await cache.match("https://wind.watch/v1/replays/7Q2K/replay.mp4")).toBeUndefined();
  });

  it("204 for an id that never existed; 400 for a bad body; 429 past 60 a minute", async () => {
    expect((await call({ id: "ZZZZ" })).status).toBe(204);
    expect((await call({ id: "not an id" })).status).toBe(204);
    expect((await call({ nope: 1 })).status).toBe(400);
    resetPurgeRate();
    for (let i = 0; i < 60; i++) expect((await call({ id: "ZZZZ" }, undefined, undefined, T0 + 1000)).status).toBe(204);
    expect((await call({ id: "ZZZZ" }, undefined, undefined, T0 + 2000)).status).toBe(429);
    expect((await call({ id: "ZZZZ" }, undefined, undefined, T0 + 62_000)).status).toBe(204);
  });
});
