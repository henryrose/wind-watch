# Capability: t2s-endpoints

Queue #2 · repos: text2sail, wind-watch (Worker proxy, web) · matrix rows: Hear about new sails (web, iOS); List upcoming sails (iOS); Sails published through text2sail (web, iOS) · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 below were written in one sitting from `SIGNOFF-2026-12-12.md` (2a proxy yes · 2b fields · 2c display name shown), not by separate PM / design / engineer / security roles. Stage 6 is the hand-off; Claude Code builds from it unattended, one slice per PR.

Sources: `docs/capabilities/SIGNOFF-2026-12-12.md` §2, `docs/adr/0001-sails-system-boundaries.md`, `docs/design/sail-replays/HANDOFF.md` §3, text2sail `SPEC.md` §4 §5a §17, `src/api/routes.ts`, `src/db/schema.ts`, `src/core/repo.ts`, `server/src/index.ts`, `web/sails/sails.json`, `web/sails/<id>/sail.json`, `web/tools/build-sails.mjs`, `web/tools/pages-template.mjs`, `web/_worker.js`.

## 1. PM · coherence — done 2026-12-12

**What it is.** text2sail exposes, with no person data, the two things the forecast surfaces want to show: the next sail (when, where, spots open, the wind line) and the published replays (list, one). The Wind Watch Worker proxies them under one base URL with a 60 s cache so web and apps keep one host and one cache. The web list and share pages read the proxy and fall back to the static `sails.json` while text2sail has no replays.

**Who, when.** Anyone on wind.watch (home card, `/replays`, `/r/<id>`) and, later, the iOS app (`text-to-sail-upcoming`, `replays-ios`). The sailor publishing a replay (`replays-share`) is the writer; this capability is the readers.

**The job nothing else does.** It is the seam ADR 0001 asks for: text2sail is the system of record, the Worker serves it nameless and cached, no client talks to Fly. Six capabilities wait on it (6, 7, 8, 9, 10-deferred, 11).

**Already on main.** wind-watch: `web/replays/` and `/r/<id>/` are pre-rendered from `web/sails/sails.json` + `web/sails/<id>/sail.json` (7 sails, all Henry's) by `tools/build-sails.mjs`; the client scripts `replays.js` / `replay-page.js` fetch the same static files; `lib/pages.js` has `listRow`, `selectRows`, `identity`, `pageTitle`, `provenance`; `_worker.js` only canonicalises the host. Worker: `GET /v1/wind` only, KV namespace `WIND`, cron `*/10`. text2sail: `/api/v1` is admin-only (`requireAdmin`), `outings` carry `forecastLine`, `spotsOffered`; `participants` give the joined count; no public route exists.

**Simplest version.** Three nameless reads in text2sail, three proxy routes in the Worker, the web reading the proxy with a static fallback. No new tables in this capability (replays rows come with `replays-share`; until then the list endpoint returns `[]`, which is exactly the "fallback" state). Nothing to decide: display name shown (2c), fields per 2b, proxy per 2a.

**Neighbours.** `replays-share` (#9) writes what `/public/replays` reads and owns the `replays` table + media; this dossier defines the read shape so #9 fills it. `text-to-sail-upcoming` (#6) consumes `/v1/sails/next`. `app-awareness` (#11) relies on `/r/<id>` ids being stable, which the proxy keeps. Must not: put outing or person logic in the Worker beyond pass-through + cache; name anyone except the replay's display name.

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| text2sail API | belongs | The system of record; three public routes under `/api/v1/public/`. |
| Worker (wind.watch/v1) | belongs | Signed-off 2a: one base URL, one 60 s cache, stale-if-error, CORS already there. |
| Web | belongs | `/replays`, `/r/<id>` and the home card read the proxy; fallback to static while empty. |
| iOS | later | `WindClient` gains nothing here; `text-to-sail-upcoming` and `replays-ios` add the readers. |
| watchOS | no | Forecast only, by rule. |
| SMS / Discord | no | Unchanged. |

## 3. Design — no UI

API-only. The web keeps the shipped Sail Replays design (`docs/design/sail-replays/HANDOFF.md` §3; renders `reference/renders/Web-Sails-List.png`, `Web-Sail-Share.png`). The next-sail line and card are drawn in `text-to-sail-upcoming`, not here.

## 4. Engineer · technical design — done 2026-12-12

### 4.1 text2sail

**Routes** — new file `src/api/public.ts`, mounted in `src/server.ts` as `hono.route('/api/v1/public', publicRoutes(app, config))` **before** `/api/v1` so `requireAdmin` never sees it (Hono matches the longer mount first when registered first; add a test that `/api/v1/public/next-sail` answers without a cookie). No auth. Every response: `Cache-Control: public, max-age=60, stale-while-revalidate=60, stale-if-error=86400`, `Access-Control-Allow-Origin: *`, `Vary: Accept-Encoding`, `ETag` (sha256 of body, first 16 hex, same form as the Worker).

`GET /api/v1/public/next-sail` → 200 or **204 No Content** (no body) when there is none.
```json
{ "when": "2026-12-13T22:30:00.000Z", "tz": "America/Los_Angeles", "place": "Boat Haven",
  "spotsOpen": 2, "windSummary": "Wind SW 9 g14 kt, flood til 6:40, sunset 7:02.", "code": 7 }
```
Rules: the earliest outing with `status = 'active'` and `startsAt > now` and `startsAt < now + 14 d`. `place` = `outings.location` as typed. `spotsOpen` = `spotsOffered − joined participants` clamped ≥ 0, or `null` when `spotsOffered` is null (open sail). `windSummary` = `outings.forecastLine` or `null`. `code` = the short code (needed for the SMS deep link `sms:…?body=J7`); it is not person data. **Never**: organiser name, roster, notes, outing id.

`GET /api/v1/public/replays?limit=20&since=<ISO>&venue=<text>` → always 200:
```json
{ "replays": [ { "id": "7Q2K", "user": "henry", "boat": "ILCA 7", "no": "212946",
    "start": "2026-12-05T19:04:09Z", "tz": "America/Los_Angeles", "venue": "Port Townsend Bay",
    "at": [48.11, -122.77], "stats": { "dist": 5.04, "top": 8.7, "mins": 53, "tacks": 16, "gybes": 1 },
    "est": null, "wind": { "dir": 110, "lo": 14, "hi": 23, "station": "KWAPORTT71" },
    "thumb": "<svg …>" } ], "total": 1 }
```
Row shape = `web/sails/sails.json` rows exactly (`build-sails.mjs publish().row`). `user` = `people.displayName` (2c). `at` rounded to 2 decimals. `limit` 1–50 (default 20), `since` filters `start >= since`, `venue` exact match, case-insensitive. Newest first. Only rows with `shared_at IS NOT NULL AND deleted_at IS NULL` (columns arrive in `replays-share`; in this capability the handler reads from a `ReplayStore` interface whose only implementation returns `[]` / `undefined` — see 4.1 modules). `total` = count after filters, before `limit`.

`GET /api/v1/public/replays/:id` → 200 detail (= `web/sails/<id>/sail.json` shape: `id user boat no start dur tz venue lat0 stats est wind max man topBefore pts shore still video`) or 404 `{"error":"not_found"}`. `still` / `video` are **paths on this host**: `/api/v1/public/replays/7Q2K/still.png?v=<renderedAt epoch>`, `/api/v1/public/replays/7Q2K/replay.mp4?v=…` (media routes themselves ship in `replays-share`; here they 404). Ids: `^[A-HJ-NP-Z2-9]{4,8}$`; anything else 404 without a DB hit.

**Modules.** `src/api/public.ts` (routes + headers), `src/core/public-views.ts` (pure: `nextSailView(outing, joinedCount)`, `replayRow(detail)` which trims the detail to the row shape and computes `at`; `thumb` comes from the stored row). `src/core/replay-store.ts`: `interface ReplayStore { list(q): Promise<{rows, total}>; get(id): Promise<Detail|undefined> }` + `EmptyReplayStore`. `App` gains `replays: ReplayStore` (default empty). `Repo.nextActiveOuting(now, horizonDays)` and `Repo.joinedCount(outingId)` (one `count(*)` where status = 'joined').

**Migrations.** None in this capability.

**Tests** (`test/public-api.test.ts`, harness): 204 with no outings; 200 with the next of three; `spotsOpen` null / 2 / 0 (never negative); `windSummary` null when weather failed; cancelled and pending outings skipped; the body contains none of the seeded names or phones (assert on `JSON.stringify(body)` against every seeded name and `+1555…`); no cookie needed; headers present; `replays` returns `[]` with `total 0`; `replays/XYZ!` 404 without touching the store; `limit=500` → 50. `pnpm check` green.

### 4.2 Worker (wind-watch/server)

**Route onto the apex.** `wrangler.toml`: `routes = [{ pattern = "wind.watch/v1/*", zone_name = "wind.watch" }]`. Pages keeps everything else; Workers routes take precedence on a proxied zone, so `wind.watch/v1/wind` starts answering too (the apps keep `WW_API_BASE` on workers.dev; nothing moves). Deploy-Mac step; `docs/HANDOFF-OTHER-MACHINE.md` gets a line.

**Config.** `src/config.ts`: `T2S_ORIGIN` from `env.T2S_ORIGIN` (wrangler `[vars] T2S_ORIGIN = "https://text2sail.fly.dev"`; `.dev.vars` may point at `http://localhost:3000`), `T2S_FRESH_S = 60`, `T2S_STALE_MAX_S = 86400`, `T2S_UPSTREAM_TIMEOUT_MS = 4000`.

**Module** `src/t2s.ts`: `serveProxied(request, env, ctx, upstreamPath, kvKey)`:
1. `env.WIND.getWithMetadata(kvKey)` → `{ body, metadata: { status, etag, fetchedAt, contentType } }`.
2. If present and `now − fetchedAt < 60 s` → serve.
3. Else fetch `T2S_ORIGIN + upstreamPath` with `AbortSignal.timeout(4000)`. On 200/204/404 store `{status, body}` (404 and 204 are cached too, 60 s) and serve. On error / 5xx / timeout: serve the stale copy if `now − fetchedAt < 86400` with `X-WW-Stale: <age s>`; otherwise 503 `{"error":"upstream"}`.
4. Response headers: upstream `Content-Type`, `ETag` (upstream's or `etagFor(body)`), `Cache-Control: public, max-age=60`, CORS (existing `CORS_HEADERS`, widened with `Access-Control-Expose-Headers: ETag, X-WW-Stale`), 304 via `etagMatches`. HEAD honoured.

Routes in `fetch()` (before the `/v1/wind` 404 guard):

| wind.watch | upstream | KV key |
|---|---|---|
| `GET /v1/sails/next` | `/api/v1/public/next-sail` | `t2s:next` |
| `GET /v1/replays?limit&since&venue` | same query, params allow-listed and re-serialised in that order | `t2s:replays:<limit>:<since>:<venue>` (lower-cased, URL-encoded) |
| `GET /v1/replays/<id>` (`^[A-HJ-NP-Z2-9]{4,8}$`) | `/api/v1/public/replays/<id>` | `t2s:replay:<id>` |

For `/v1/replays/<id>` the proxy rewrites `still` and `video` from upstream paths to `https://wind.watch/v1/replays/<id>/still.png?v=…` / `replay.mp4?v=…` (the media proxy routes ship in `replays-share` slice 5; until then those URLs 404 and the web shows nothing — no static sail is affected because static pages never hit the proxy). `recordUsage` gets a `kind` of `t2s` so `pnpm usage` separates them.

**Tests** (`test/t2s.test.ts`, miniflare/vitest as `index.test.ts`): fresh hit served from KV without an upstream call; 61 s later refetches; upstream 500 → stale body + `X-WW-Stale`; upstream down and no copy → 503; 204 passes through as 204; id regex rejects `../`; query allow-list drops `?foo`; `still`/`video` rewritten; ETag/304. 

### 4.3 Web (wind-watch/web)

**Data access** — new `web/lib/sails-source.js` (pure fetch helpers, Node-testable): `loadRows({apiBase, root, fetch})` → tries `${apiBase}/v1/replays?limit=50`; if non-2xx, throws, or `replays.length === 0` → falls back to `${root}sails/sails.json`, returning `{ rows, source: 'api' | 'static' }`. `loadDetail({apiBase, root, id})` → `${apiBase}/v1/replays/${id}` then `${root}sails/${id}/sail.json`. `apiBase` = the **site origin** (`''` → relative `/v1/…`, since the route lives on wind.watch; `config.js` gains `sailsBase: ""`; fixture mode with `?fixture=1` or `sailsBase === null` skips the API). `replays.js` and `replay-page.js` use them; the static `still`/`video` paths keep working because the detail carries absolute URLs when it came from the API and relative ones when static.

**Server-rendered pages for dynamic ids** — `web/_worker.js` becomes the directory form `web/_worker.js/index.js` (Pages advanced mode; wrangler bundles imports on `pages deploy`), importing `../lib/pages-template.js` (moved from `tools/pages-template.mjs`; the tool re-exports from the new place; `siteHeader` etc. unchanged). Routing: for `GET /r/<id>` or `/r/<id>/`: if `env.ASSETS` has the static page (`ASSETS.fetch` 200) serve it — the seven static sails stay byte-identical; else fetch `https://wind.watch/v1/replays/<id>` (`cf: { cacheTtl: 60 }`), 200 → `sharePage(detail)` with `Cache-Control: public, max-age=60`, else the static 404. `/replays/` is served statically **unless** `/v1/replays?limit=50` returns ≥ 1 row, in which case `listPage(apiRows ∪ staticRows, now)` is rendered (union, de-duplicated by id, API first) — so Henry's seven stay listed next to API replays until he republishes them through the app. `sharePage`'s `og:image` uses `s.still` when absolute. Host canonicalisation stays as is.

**Tests.** `web/test/sails-source.test.js` (fallback matrix with a stub `fetch`: API ok, API empty, API 500, API throws); `site.test.js`: `_worker.js/index.js` exists and `lib/pages-template.js` exports `listPage`/`sharePage`; `build-site.mjs --check` still clean. Deploy: `deploy.sh` copies `_worker.js` (now a directory; `cp -R` already) and `lib/` — nothing else changes.

### 4.4 Compatibility
- Old clients and the static site never break: the proxy is additive; static files stay.
- The apps are untouched (`WW_API_BASE` on workers.dev; `/v1/sails/*` is also reachable there but documented as wind.watch).
- `web/sails/manifest.json` + `build-sails.mjs` remain the way Henry's pre-API sails exist until re-uploaded.

### 4.5 Slice plan (each ≤ 1 day, own PR, branch `cap/t2s-endpoints/<n>`)

| n | repo | title | depends |
|---|---|---|---|
| 1 | text2sail | `t2s-endpoints 1/4: public next-sail and replays reads (nameless, 60 s cache headers)` | — |
| 2 | wind-watch | `t2s-endpoints 2/4: Worker proxies text2sail public reads with KV 60 s cache and stale-if-error` | 1 merged |
| 3 | wind-watch | `t2s-endpoints 3/4: web replays pages read the proxy, fall back to static sails.json` | 2 merged |
| 4 | wind-watch | `t2s-endpoints 4/4: fixtures, local-test-day script entries, HANDOFF route note` | 3 merged |

Consumers (3) hide nothing visibly when the endpoint is absent: they simply show the static set.

## 5. Security & privacy — done 2026-12-12

Scope: three unauthenticated reads on Fly, three cached proxy routes, server-rendered web pages. New public data: next sail's time, place, spots, wind line, short code; replay rows and tracks (ends hidden) with the sailor's chosen display name.

| id | severity | finding | fix |
|---|---|---|---|
| S1 | medium | `next-sail` leaks a live rendezvous (time + place + "2 spots") to anyone, including that a specific outing has a short code that can be joined by SMS. Someone could text `J7` and occupy a spot without being on the list. | Joining still requires an SMS from a number text2sail knows (`SPEC` signup); strangers get the signup flow, not a seat. Accept; keep `code` (needed for the composer) but document in the endpoint comment that it is not a secret. |
| S2 | medium | The replays list is scrape-able: display name + boat + sail number + venue + date is a real-world identity for a club sailor; with `since` paging the whole history is one loop. | That is the published product (2c signed off). Caps: `limit ≤ 50`, no offset (only `since`), `total` but no person ids, and only replays the sailor switched on (`replays-share`). Rate limit the public namespace: 120 req / min / IP in text2sail (`hono-rate-limiter`-style in-memory map; one machine), plus the Worker is the only expected caller. |
| S3 | medium | Fly is reachable directly (`text2sail.fly.dev/api/v1/public/…`), bypassing the Worker cache and rate ceiling, so a hot loop hits PGlite on a 512 MB machine. | S2's per-IP limit; `Cache-Control` headers let Fly's proxy and browsers cache; the `next-sail` query is one indexed select (`outings_status_starts_idx`). Optional later: require a shared header from the Worker and 404 otherwise. |
| S4 | low | Query echoes: `venue` is user text; `JSON.stringify` output is safe, but a future HTML render of `venue` must escape (web already uses `esc()`). The proxy re-serialises params so cache keys cannot be poisoned with header-breaking bytes. | Validate `venue` ≤ 60 chars, `since` parses as a date, `limit` integer; reject otherwise with 400 (both layers). |
| S5 | low | KV cache of 404/204 for 60 s lets an attacker fix a "no next sail" answer for a minute by racing a request right after a cancel — only a staleness artefact, no integrity issue. | Accept (60 s is the contract). |
| S6 | low | `X-WW-Stale` and the 86400 s stale window can serve a replay for up to a day after it was unshared if Fly is down the whole time. | Acceptable given "within a minute" assumes Fly up; document. `DELETE` in `replays-share` also purges `t2s:replay:<id>` and `t2s:replays:*` via a Worker `POST /v1/internal/purge` guarded by a shared secret (see that dossier). |
| S7 | info | Tracks are already end-trimmed on upload and re-trimmed on the server; `lat0`/`at` are coarse. A stranger with a link learns: who (display name, boat, number), when, venue, the trimmed path and speeds. | None beyond the hide-ends rule; the provenance line says so. |
| S8 | info | No cookies, no person ids, no phone numbers anywhere in the three bodies; tests assert it. | Keep the "no seeded name in body" test as the regression guard. |

**PM response.** S1 accept with comment. S2/S3 accept: per-IP limiter in text2sail on `/api/v1/public/*` (slice 1), `limit ≤ 50`, `since` only. S4 accept, both layers (slices 1, 2). S5 accept. S6: purge hook specified in `replays-share`; noted here. S7/S8 noted.

## 6. Hand-off — status: ready

Common to every slice: read the repo `CLAUDE.md` "Capability loop", this dossier, the sign-off header. Branch from `main`, one commit, PR body lists acceptance items, suites run, dossier link; `progress.md` (`PROGRESS.md` in text2sail) row updated to `pr-open <url>`.

**Slice 1 — text2sail — `cap/t2s-endpoints/1`**
What: `src/api/public.ts` with `GET /next-sail`, `GET /replays`, `GET /replays/:id` exactly as §4.1; `src/core/public-views.ts`; `src/core/replay-store.ts` (`ReplayStore`, `EmptyReplayStore`), `App.replays`; `Repo.nextActiveOuting`, `Repo.joinedCount`; a tiny per-IP limiter middleware `src/api/ratelimit.ts` (120/min, `429 {"error":"rate_limited"}`, `Retry-After`); mount in `server.ts` before `/api/v1`. Headers per §4.1. Tests `test/public-api.test.ts` (list in §4.1 Tests) + a limiter unit test. `PROGRESS.md`: section "Capability slices" row; `DECISIONS.md`: "Public reads are nameless, cached 60 s, limited 120/min/IP; display name is shown on replays (sign-off 2c)". Verify: `pnpm check`; `curl -i localhost:3000/api/v1/public/next-sail` 204 then 200 after seeding an outing in `/sim`. PR title above.

**Slice 2 — wind-watch — `cap/t2s-endpoints/2`**
What: `server/src/t2s.ts` (`serveProxied`), config vars, routes in `index.ts`, `wrangler.toml` `[vars] T2S_ORIGIN` + `routes` for `wind.watch/v1/*`, `.dev.vars.example` line, `usage.ts` kind `t2s`, `server/README.md` section "text2sail proxy", `docs/DESIGN.md` §4.2c "Proxied reads" (three routes, cache rule, stale rule), `docs/HANDOFF-OTHER-MACHINE.md`: "add the `wind.watch/v1/*` route on first deploy; `wrangler deploy` does it from `routes`". Tests `server/test/t2s.test.ts` per §4.2. Verify: `pnpm test && pnpm typecheck`; `pnpm dev` with `T2S_ORIGIN=http://localhost:3000` and text2sail `pnpm dev` → `curl -i localhost:8787/v1/sails/next` (204/200, `Cache-Control: public, max-age=60`), second call within 60 s shows no upstream log line. No screenshots.

**Slice 3 — wind-watch — `cap/t2s-endpoints/3`**
What: `web/lib/sails-source.js`; `config.js` `sailsBase: ""`; `replays.js` / `replay-page.js` switched to it; `tools/pages-template.mjs` → `lib/pages-template.js` (tool re-exports); `web/_worker.js` → `web/_worker.js/index.js` with the `/r/<id>` and `/replays/` logic in §4.3 (static first, API second, union list); `web/README.md` query param `sails=static` forces the fallback for screenshots. Tests per §4.3; `cd web && node --test` all green; `node tools/build-site.mjs --check`. Screenshots: `docs/screenshots/t2s-endpoints/replays-static-1280.png` (fallback) and, with a local text2sail seeded via `/sim` and a stub detail, `r-dynamic-1280.png` if available (else state so in the PR). PR title above.

**Slice 4 — wind-watch — `cap/t2s-endpoints/4`**
What: fixtures `fixtures/t2s/next-sail.json`, `fixtures/t2s/replays-list.json` (two rows copied from `sails.json`), `fixtures/t2s/replay-7Q2K.json`; server tests and web tests read them; `tools/local-test-day.sh` stub in `web/tools/` (runs `node --test`, starts `python3 -m http.server 8080`, prints the URLs `…/web/replays/?fixture=1` and `…/web/r/7Q2K/`); README notes. Verify: suites green. PR title above.

### Slice 1 notes (Claude Code, 2026-12-12)

- `publicRoutes(app, limiter?)` takes no config: the time zone is text2sail's `TZ` constant (`America/Los_Angeles`), not a config field.
- `limit` junk (`ten`) is a 400; numeric values outside 1–50 are clamped (`500` → 50, `0` → 1), as §4.1 asks for `limit=500`.
- The limiter keys on `Fly-Client-IP`, then the first `X-Forwarded-For` hop. Requests with neither share one bucket.
- `ETag` is `"sha256-<16 hex>"`, the Worker's exact form, so slice 2 can pass it through.
- `pnpm check` was run as its three steps (`tsc`, `eslint src`, `vitest run`) because corepack wanted to download pnpm 11.1.2 on this machine.

### Slice 2 notes (Claude Code, 2026-12-12)

- `serveProxied(request, env, target, opts)` takes a `ProxyTarget` from `proxyTarget(url)`, which does the routing, the allow-list and the S4 validation (400 `bad_limit` / `bad_since` / `bad_venue`; bad id 404). The dossier's `(request, env, ctx, upstreamPath, kvKey)` signature became this so routing is testable on its own. `opts.now` moves the clock in tests.
- KV entries carry `expirationTtl` = 86400 s (the stale window), so dead keys clear themselves.
- ETag: the upstream's ETag is passed through unchanged, except for a replay detail, where `still`/`video` are rewritten and the body is re-hashed (`etagFor`), so the tag matches the bytes served. 204 has no ETag. 304 only for a 200.
- Usage: `recordUsage(..., "t2s", status)` → `blob3 = "t2s"`. `scripts/usage.mjs` adds a `t2s` column.
- `Access-Control-Expose-Headers` widened to `ETag, X-WW-Stale` for every route, `/v1/wind` included (one header set; an existing test updated).
- Local check (row verification): text2sail on :3300 (`PARSER=fake`, throwaway PGlite) and `wrangler dev --var T2S_ORIGIN:http://localhost:3300`. `/v1/sails/next` → 204 with `Cache-Control: public, max-age=60`; `/v1/replays?limit=500&foo=1` → `{"replays":[],"total":0}`; `/v1/replays/7Q2K` → 404; `?since=nope` → 400. text2sail doesn't log requests, so the "no upstream call within 60 s" check was done by stopping text2sail: a fresh 204 still came from KV, and after 65 s it came back with `X-WW-Stale: 77`. The 200 path was not seeded via `/sim`; the unit tests cover it.

### Slice 3 notes (Claude Code, 2026-12-12)

- **Wrangler can't bundle `../lib/` imports from `_worker.js/`.** `wrangler pages deploy|dev` copies `_worker.js/` into a temp folder before bundling, and `../lib/pages-template.js` then fails to resolve (seen with `wrangler pages dev`). So §4.3's "deploy.sh: nothing else changes" doesn't hold. New deploy step `tools/worker-dist.mjs`: it copies the lib modules the worker reaches (`pages-template`, `pages`, `sailcard`, `sails-source`) into `<dist>/_worker.js/lib/` and rewrites the imports. `version-assets.mjs` now skips `_worker.js/` (it would have added `?v=` to the worker's imports). The source keeps `../lib/` so node tests import it as is. Verified end to end: a dist built like `deploy.sh` (minus the upload) served by `wrangler pages dev` with `--binding SAILS_API=<stub>`.
- **A static sail is detected by its data file.** (Since 2026-12-29 there is a `404.html`: a missing path, an unknown `/r/<id>` included, is a 404. What follows is how it was.) Pages has no `404.html` here, so a missing `/r/<id>/` answers 200 with the home page and the status can't tell. The worker asks for `sails/<id>/sail.json` (JSON content type = static), serves static sails untouched (byte-identical to the deployed file, checked), and otherwise renders from the proxy. An unknown id falls through to the same response as before. A dynamic `/r/<id>` without its slash 308s to it, as Pages does for static pages.
- **The client list merges too**, not only the worker. `loadRows` returns API rows then static rows (by id) when the API has any, else static only. Without this, `replays.js` re-rendering an API-only list would drop the seven static sails that the server-rendered page showed. The API's copy wins on a shared id.
- **The worker's logic lives in `_worker.js/routes.js`** (only a default export is allowed in `index.js`). The proxy origin defaults to `https://wind.watch`, and the Pages env var `SAILS_API` overrides it. Deploy-Mac check: confirm a Pages-function subrequest to `wind.watch/v1/*` reaches the Worker route. If same-zone subrequests skip it, set `SAILS_API` to the workers.dev origin.
- **Share-page media:**
  - A text2sail detail's absolute `still`/`video` are used as is (img, `og:image`, `og:video`, Share files via `data-still`/`data-video`).
  - `video: null` → no `og:video`.
  - `still: null` (before replays-share renders it) → the page draws the still card inline (`cardSVG`), and `replay-page.js` swaps in the replay SVG.
  - Static pages are unchanged apart from `<script src="config.js">` in the head, which `sails-source` reads `sailsBase` from (default `""` = same origin).
- `?sails=static` and `?fixture=1` skip the API.

### Slice 4 notes (Claude Code, 2026-12-12)

- **The fixtures are generated, not hand-copied.** `web/tools/t2s-fixtures.mjs` builds `fixtures/t2s/` from the static sails:
  - `replays-list.json` = the two newest `sails.json` rows (7Q2K, B4TN), `total` 2;
  - `replay-7Q2K.json` = `sails/7Q2K/sail.json` with `still`/`video` as text2sail paths, `?v=1765000000`, written compact like `sail.json` (66 KB);
  - `next-sail.json` = the §4.1 example with its wind line.

  `--check` runs in `web/test/t2s-fixtures.test.js`, so a change to the published shape or the 7Q2K data fails the suite until the fixtures are rewritten.
- **Who reads them:**
  - `server/test/t2s.test.ts`: the next-sail body for every proxy test; the 7Q2K detail for the media rewrite (everything but the two URLs passes through unchanged); a new test that the list passes through byte for byte with text2sail's ETag.
  - `web/test/t2s-fixtures.test.js`: the contract keys (next-sail has no person fields), rows and detail equal to their static counterparts, `loadRows` / `loadDetail` over the proxied fixture.
  - `web/test/worker.test.js`: `/replays/` over the list fixture renders the same sails as the static page, once each.
- **The local-test-day stub is `web/tools/local-test-day.sh`**, as this slice asks: web tests, the fixture and site-chrome checks, then `python3 -m http.server` on the repo root (`PORT`, `--no-serve`), printing the forecast fixture, `/web/replays/?fixture=1`, `/web/r/7Q2K/` and Text to Sail URLs (all four checked 200). local-test-day 1/2 builds the full `tools/local-test-day.sh` (all suites, simulators, checklists) and can call or absorb this.
- **HANDOFF:** slice 2 already wrote the `wind.watch/v1/*` route note. This slice adds the slice-3 deploy check: the Pages worker → proxy subrequest, with `SAILS_API` = the workers.dev origin as the fallback if same-zone subrequests skip the route.

## 7. Engineer · verify

Slice 1: 165 passed (16 new), typecheck and lint clean. Live: 204 with no outings; 200 with `spotsOpen 2` after a `/sim` outing (3 spots, 1 joined); no names or phones in the body.

## 9. Open the PR

Slice 1 PR: https://github.com/henryrose/text2sail/pull/9

Slice 2 PR: https://github.com/henryrose/wind-watch/pull/14

Slice 3 PR: https://github.com/henryrose/wind-watch/pull/17

Slice 4 PR: https://github.com/henryrose/wind-watch/pull/19
