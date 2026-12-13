import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { SELF, env } from "cloudflare:test";
import { etagFor, etagMatches } from "../src/index.js";
import { proxyTarget, rewriteMedia, serveProxied, type ProxyMeta, type ProxyTarget } from "../src/t2s.js";
// text2sail's three public bodies (fixtures/t2s/, written by web/tools/t2s-fixtures.mjs from the static sails).
import NEXT from "../../fixtures/t2s/next-sail.json";
import REPLAYS from "../../fixtures/t2s/replays-list.json";
import DETAIL from "../../fixtures/t2s/replay-7Q2K.json";

// text2sail proxy (docs/capabilities/t2s-endpoints.md §4.2). Upstream is a stubbed global fetch; the clock is
// passed to serveProxied directly, and routing is exercised through SELF.

const ORIGIN = "https://text2sail.test";
const CORS = { "Access-Control-Allow-Origin": "*" };
const T0 = Date.parse("2026-12-12T18:00:00Z");

interface Upstream { calls: string[] }

function upstream(answer: (url: URL) => Response | Promise<Response>): Upstream {
  const u: Upstream = { calls: [] };
  vi.stubGlobal("fetch", async (input: RequestInfo | URL, init?: RequestInit) => {
    const req = new Request(input, init);
    u.calls.push(req.url);
    const url = new URL(req.url);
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
    expect(u.calls).toHaveLength(1);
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
