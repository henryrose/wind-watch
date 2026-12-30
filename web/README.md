# Wind Watch — web

One static page: `index.html`, `styles.css`, `app.js`, `config.js`, and two pure
modules, `lib/derive.js` (payload → view model, all derivations) and
`lib/cache.js` (the live-mode cache record). No build step, no dependencies,
no CDN.

## Modes

`config.js` is the only place an API URL lives:

```js
window.WW_CONFIG = { apiBase: "" };
```

| `apiBase` | Mode | Data |
|---|---|---|
| `""` (committed default) | **Fixture** | `../fixtures/payload-reference.json`, relative to the page. Clock pinned to `start + 30 min` so the reference reads as fresh. |
| `"https://wind-watch.<account>.workers.dev"` | **Live** | `GET <apiBase>/v1/wind` with `If-None-Match`; last payload cached in `localStorage` (`ww.payload.v1`); live clock. |

## Run locally (fixture mode)

Serve the **repo root** so the fixture path resolves:

```sh
cd <repo root>
python3 -m http.server 8080
open http://localhost:8080/web/
```

Opening `index.html` from the filesystem does not work: `app.js` is an ES module
and the payload is fetched, both of which browsers block on `file://`.

## Live mode

Set `apiBase` to the deployed Worker origin (no trailing slash needed) and serve
the page from anywhere; it only needs `index.html`, `styles.css`, `app.js`,
`config.js` and `lib/`. What the page does:

1. **First paint from cache.** If `localStorage` holds a previous payload it is
   rendered immediately with the `updating` trust line (14 px ring,
   `updating · as of HH:MM`). Numbers are never covered by a spinner.
2. **Conditional check.** `fetch(<apiBase>/v1/wind, { cache: "no-store" })`
   with `If-None-Match: <cached etag>`. `200` → new body + ETag stored,
   `savedAt = now`. `304` → body kept, `lastChecked` updated. Network error or
   5xx → cached body kept with `lastCheckOK = false`.
3. **Trust states** (HANDOFF §3) from the live clock, re-rendered every minute
   so the 90-min and 6-h flips happen without a reload:
   - `as of HH:MM PDT · HRRR 17Z · forecast ends Fri 5am` (`… · ends Fri 5am`
     under 600 px) — fresh (< 90 min since the server
     last got new model data), or amber when stale (< 6 h) / old (≥ 6 h, with
     the day name; numbers and chart desaturate).
   - `Couldn't reach server · showing data from HH:MM` (amber, wifi-slash) —
     the last check failed but a cached payload exists. Age rules still apply.
   - `No forecast · last run HRRR 17Z Wed` — the clock is past the last
     forecast hour; hero shows `—`.
   - `No data yet. Needs cellular or Wi-Fi once.` + `trying…` — nothing cached
     and the check failed (first run). A `503 {"error":"no_data"}` from a
     Worker that has not baked yet shows `No data yet. The server has not baked
     a forecast yet.`
4. **Re-check** every 10 minutes while the tab is visible, and on
   `visibilitychange` when the last check is older than 10 minutes.

### Local test recipe (against the Worker in `server/`)

```sh
export PATH="$HOME/.nvm/versions/node/v24.13.0/bin:$PATH"   # this machine

# 1. Worker on :8787, baked once
cd server && pnpm wrangler dev --test-scheduled --port 8787 &
curl "http://localhost:8787/__scheduled?cron=*/10+*+*+*+*"
curl -i localhost:8787/v1/wind            # 200 + ETag

# 2. Page on :8080 with a TEMPORARY config.js
#    window.WW_CONFIG = { apiBase: "http://localhost:8787" };
cd <repo root> && python3 -m http.server 8080 &
open http://localhost:8080/web/           # trust line: as of HH:MM PDT · HRRR NNZ · forecast ends …

# 3. Offline with cache: stop the Worker, reload the page
pkill -f "wrangler dev"                   # → amber "Couldn't reach server · showing data from HH:MM"

# 4. Restore config.js to apiBase: "" before committing.
```

Headless Chrome does not persist `localStorage` between launches unless you
pass `--user-data-dir=<dir>`; use the same dir for the live and the offline
screenshot.

## Verification query strings

Work in both modes (in live mode they are debugging aids only):

| Param | Values | Effect |
|---|---|---|
| `state` | `fresh` `stale` `old` `offline` `horizon` `firstrun` `updating` | Forces a HANDOFF §3 trust state. Each also picks a default `now` (stale = fetched + 2 h, old = fetched + 7 h, horizon = past the last hour) unless `now` is given. `fresh` stays fresh with `now` too (a later fixture clock). `firstrun` ignores the cache. |
| `now` | ISO 8601, e.g. `2026-10-22T06:30:00Z`, or `live` | Pins the clock (`live` = real clock, also in fixture mode). |
| `scheme` | `dark` `light` | Forces a colour scheme instead of `prefers-color-scheme` (headless screenshots). |
| `hover` | slot index, e.g. `15` | Applies the chart hover state (highlight + tooltip) for that slot on render, for screenshots. In 48 h a slot is an hour; in 7 d the HRRR slots come first (hourly on desktop, 3-hourly under the slot rule), then one per NBM block. |
| `fixture` | `1` | Fixture mode (the reference payload) even when `config.js` names a live API base. |
| `range` | `48h` `7d` | Presets the chart range control (not saved). |
| `unit` | `f` `c` | Presets the °F / °C footer control (not saved). |
| `table` | `1` `0` | Opens / closes the hourly table (not saved). |
| `nbm` | `stale` `old` `off` | Reshapes the payload: NBM fetched 2 h / 7 h before HRRR, or `extended: null` (7 d then stops at the HRRR edge with `NBM unavailable`). |
| `sky` | `off` | Drops `temp`/`cloud`/`precip` (no sky band, no temperature), as the server served before §4.2a. |
| `next` | `none` | The next-sail line takes the 204 path (hidden). Fixture mode reads `fixtures/t2s/next-sail.json` two days before its own time unless `now` is given; also on `/text2sail/`. |
| `strip` | `1` | Shows the iOS non-Safari app strip on any browser (normally gated by user agent and the 30-day dismissal). |

Examples:

```
http://localhost:8080/web/?state=fresh
http://localhost:8080/web/?state=old&scheme=light
http://localhost:8080/web/?state=offline&now=2026-10-22T06:30:00Z
http://localhost:8080/web/?state=horizon
http://localhost:8080/web/?fixture=1&state=fresh&now=2026-10-22T17:30:00Z   (2 h sailable nudge)
http://localhost:8080/web/text2sail/?fixture=1                              (next-sail line; &next=none hides it)
```

**Next sail** (`docs/capabilities/text-to-sail-upcoming.md`): `lib/next-sail.js` fetches the Worker's
`/v1/sails/next` once per load (ETag in `localStorage` `ww.nextSail`; 204/404/errors hide the line) and writes
`Next sail Thu 3 pm · Point Hudson · 2 spots open` (`· 1 spot open` / `· open sail` / `· full`; `today` / `tomorrow`;
not shown 7+ days out; the viewer's own time zone) into `#next-sail` on the home card and on `/text2sail/`.
`fixtures/next-sail-lines.json` and `fixtures/sailable-cases.json` are the shared cases for this and WindCore.
The sailable nudge needs 2 daylight hours at 7–20 kn (was 3).

## 26 Oct handoff (spec §12a/§12b, `docs/design/handoff-2026-10-26/`)

- **Range control** `48 h | 7 d` in the chart head (`localStorage` `ww.range`, default 48 h). 7 d draws HRRR to its
  horizon, then the NBM blocks from `extended`: seam labels `HRRR` / `NBM · 3-hourly`, NBM region tint, NBM bars 70 %,
  NBM gust line dashed 4/3 at 60 %, day names on the bottom axis, midnight dividers, `ends Tue 9am`. Under 4 px per
  hour (the phone breakpoint) the whole chart goes 3-hourly. Tooltip `Sat 12–3pm · NBM`, peak chip
  `peak G32 · Sat 1pm · NBM`, table rows `Fri 06–09 NBM` under `NBM from Fri 6am · 3-hourly`, trust line
  `… HRRR 15Z + NBM 13Z · forecast ends Tue 9am` with the NBM run amber on its own when NBM is stale (its chart region
  desaturates). `extended` null/missing → 7 d stops at the HRRR edge, `NBM unavailable`.
- **Sun days.** The payload's `sun` covers the HRRR days; for 7 d the missing days are computed in
  `lib/sun.js`, a port of `server/src/sun.ts` (keep the two in step).
- **Sky band** 14 px above the chart (3-h cells, cloud tones, 1–3 rain ticks), whenever the payload has `cloud`.
- **Temperature** only in the tooltip (`Thu 12am · midnight · Overcast · rain · 46°F`) and a table column after
  Beaufort (hidden under 360 px); footer `°F | °C` control (`localStorage` `tempUnit`, default °F), shown only when the
  payload has `temp`.
- **Sun markers**: sunrise filled r 3, sunset ring r 2.25 stroke 1.5. **Item 3**: the first day label is hidden when
  `now` is in the first hour; a tick label that would be clipped by the plot edge is dropped.

## App awareness (`docs/design/web-app-awareness/HANDOFF.md`, 28 Oct)

- **Smart App Banner**: `<meta name="apple-itunes-app" content="app-id=6825620891, app-argument=…">`. Safari on iOS draws it. The argument is never the raw page URL (see Universal links below).
- **App card** between the Text to Sail card and the footer, never dismissed: icon, one sentence, QR and store
  button. One row from 900 px up; QR and button wrap below between 600 and 899; phones get a shorter sentence
  and a `Get it` button, no QR. The footer carries the page's only other App Store link.
- **Strip** under the brand row on iOS browsers that are not Safari (Chrome, Firefox, in-app browsers) only.
  ✕ stores `localStorage.appStripDismissed` (ms timestamp) and hides it for 30 days.
- **QR** is static inline SVG encoding `https://wind.watch/ios` (level M, 2-module quiet zone),
  generated once with `segno`. `_redirects` makes `/ios` a 302 to the App Store page on Cloudflare Pages.
- **Events** (GA4): `app_card`, `app_footer`, `app_strip`, `app_strip_dismiss`.

## Universal links (`docs/capabilities/app-awareness.md`, Dec 2026)

- **AASA.** `.well-known/apple-app-site-association.template` holds `{{APP_ID}}`. The real file names the team id and
  bundle prefix, so it is never committed: `deploy.sh` runs `tools/build-aasa.mjs`, which writes
  `<dist>/.well-known/apple-app-site-association`. It reads `WW_TEAM_ID` / `WW_BUNDLE_PREFIX` from the environment, or else
  `--from-xcconfig ../apple/Config/Local.xcconfig`. It refuses an empty team id or `com.example`, and that failure stops the
  deploy. Paths: `/`, `/l/*`, `/r/*`. Try it locally: `node tools/build-aasa.mjs ABCDE12345 com.acme /tmp/d`.
- **`_headers`** serves it as `application/json`, cached for an hour.
- **Check after a deploy:** `curl -sI https://wind.watch/.well-known/apple-app-site-association` → 200 with
  `content-type: application/json`, no redirect. Apple's CDN copy, `https://app-site-association.cdn-apple.com/a/v1/wind.watch`,
  can lag up to a day.
- **Banner argument.** `lib/awareness.js` `appArgument(location)` is the site plus an allow-listed path (`/`,
  `/l/<lat>,<lon>`, `/r/<id>`) and never a query or fragment; anything else → `https://wind.watch/`. `app.js` sets it on
  `/`; `/replays/` carries `https://wind.watch/`; `/r/<id>/` carries its canonical URL.
- **`Open in app →`** on `/r/<id>/` is the universal link `https://wind.watch/r/<id>`, hidden off Apple devices.
  Tapped in Safari on the same domain, iOS shows its own Open bar instead of jumping; from Messages, Mail or Chrome it opens the app.
- **`/l/*`** 302s to `/` on the web (`_redirects`) until `web-locations` gives it a page.

## Model comparison page (`/compare`, 12 Nov)

`compare.html` + `compare-page.js`, pure logic in `lib/compare.js`, chart SVG shared with the main page in
`lib/chart-svg.js`. Three GETs (`/v1/wind`, `?model=rrfs`, `?model=nbm`), each conditional and cached in
`localStorage` (`ww.compare.<model>.v1`), re-checked every 10 min while visible.

- **One clock.** `alignForecasts` cuts every forecast to the newest `start` among them (RRFS is baked every 6 h,
  so its first hours are usually past), so hour index i is the same clock hour in all three. The x-scale spans
  the longest model (`chartLayout(…, { total, yMax })`): a shorter model's chart ends at its own edge
  (`ends Sat 4am`) and its ticks and day names carry on across the empty space. One knot scale for all three.
- **Linked selection.** Hover, touch or ←/→ on any chart selects that hour in all three (a model past its end
  shows the rule only). The sticky readout shows the hour in each model plus the **spread** (max − min
  sustained): amber at ≥ 5 kn, red at ≥ 10. With nothing selected it shows the now hour.
- **Table.** `Hourly comparison` (closed by default, remembered): one row per hour from now, a column per
  model and the spread. Phone drops the arrows.
- **Run lines** go amber when a pull is older than its model's cadence allows (HRRR/NBM 90 min, RRFS 8 h).
  A model that fails or isn't baked yet shows `unavailable` and the page works with the others.
- Query strings: `fixture=1` (`fixtures/compare/payload-*.json`, clock at the shared start + 30 min),
  `now=<ISO>`, `hover=<hour index>`, `table=1|0`, `scheme=dark|light`.
- Linked from the main page footer (`Compare models`). Cloudflare Pages serves it at `/compare`.

## Deploy and domains

Cloudflare Pages project `wind-watch-web`; the site is **https://wind.watch** (zone on Cloudflare).
Deploy with `web/deploy.sh` (builds the dist dir, then `wrangler pages deploy`).

`_worker.js/` (Pages advanced mode, directory form: `index.js` is the entry, `routes.js` the logic) 301s
`www.wind.watch` and the old `windwatch.wilder-roses.com` to `https://wind.watch`, path and query kept, so old
links, the old QR and the 1.0 app's privacy link keep working. Keep both hosts attached as Pages custom domains for
that. It also renders Sail Replays that exist only in text2sail (below). Everything else is served from static
assets, where `_redirects` (`/ios`) still applies.

**Missing paths** get `404.html` with status 404, at any depth, so its links and assets start with `/` (serve `web/` as the
site root to preview it). An unknown or unshared `/r/<id>` ends there too. Without a top-level `404.html`, Pages answers
every missing path with the home page as a 200: keep it in `deploy.sh`'s copy list.

**While a deploy spreads**, one page load can reach both the old and the new deployment. The zone caches `.js` and `.css`
for 4 h in browsers and at the edge, so a wrong answer would stick. The worker sends `Cache-Control: no-store` on:

- every 404 (new HTML asking the old deployment for a file it doesn't have);
- a script or stylesheet whose `?v=` isn't this deployment's (assets ignore the query, so the old deployment would answer
  `app.js?v=<new>` with its old `app.js`). The worker knows its id from `_worker.js/version.js`, which `version-assets.mjs`
  writes into the dist.

A load in that window can still fail or mix versions once; a reload fixes it. The answering deployment does the marking, so
the protection starts with the first deploy *after* the one that ships it.

Check after a deploy: `curl -sI 'https://wind.watch/lib/nope.js?v=x'` → 404 with `cache-control: no-store`;
`curl -sI 'https://wind.watch/app.js?v=x'` → 200 with `no-store`; `curl -sI https://wind.watch/r/ZZZZ/` → 404. If the first
two show `max-age=14400`, the zone's Browser Cache TTL is overriding the worker: set it to Respect Existing Headers.

Wrangler copies `_worker.js/` to a temp folder before bundling it, so the worker cannot import `../lib/` there:
`deploy.sh` runs `tools/worker-dist.mjs`, which copies the lib modules the worker reaches into
`<dist>/_worker.js/lib/` and rewrites the imports. `version-assets.mjs` leaves `_worker.js/` alone. Pages env var
`SAILS_API` (optional) points the worker at another proxy origin; the default is `https://wind.watch`.

## Tests

```sh
export PATH="$HOME/.nvm/versions/node/v24.13.0/bin:$PATH"   # this machine
cd web && node --test
```

`test/compare.test.js` checks the comparison page's alignment, per-hour comparison and fixed-span
layout on the three payloads in `fixtures/compare/`. `test/derive.test.js` checks the HANDOFF §10 expected values, the §6.2 twilight
fractions, trust-state transitions, labels, and that `styles.css` carries the
exact §4.1 ramp hexes. `test/chart.test.js` checks the chart port
(`derive.chartLayout`, the JS twin of `docs/design/reference/chart_reference.py`)
against the numbers in `docs/design/reference/charts/webhover.svg` and
`webphone48.svg`: bars, gust polyline and caps, arrows, ticks, 12-hour labels,
day band, sun dots, now and edge rules, gradient stops, hour selection.
`test/range.test.js` covers the 26 Oct handoff: `extended` parsing and its absence, range spans, the slot rule,
HRRR 3-h aggregation, the 7-day layout (seam, NBM bars/gust split, arrows, bottom day names, hit-testing), sun
markers every day, block labels, the range peak chip, sky tones/rain ticks/cells, temperature formatting, table rows
and captions, and the two-model trust line.
`test/cache.test.js` checks the live-mode cache record (200 / 304 / error
folding, serialize/parse).

## Sail Replays (`/replays/`, `/r/<id>/`)

Per `docs/design/sail-replays/HANDOFF.md` §3. Always dark; static HTML, no build step at serve time.

| File | What |
|---|---|
| `lib/sailcard.js` | The card: geometry, hide-ends, speed ramp, `cardSVG(sail, {still})`, `frameAt(sail, t)`, thumbnails. Node + browser. |
| `lib/replay.js` | Mounts the replay on a card skeleton: `seek(t)`, `play(onEnd)`. |
| `lib/pages.js` | Shared markup: the site header and footer (`siteHeader`, `siteFooter`), Text to Sail card, list rows, 30-day / 25 km selection. |
| `site.css` | Styles for that header and footer; every page links it (its own tokens, so it sits on top of `styles.css`, `replays.css` and `text2sail/style.css`). |
| `replays/index.html`, `replays.js` | The list (pre-rendered; JS applies today's window, filter, `?user=`, paging). |
| `lib/sails-source.js` | Where the data comes from: the Worker's text2sail proxy (`/v1/replays`, `/v1/replays/<id>` on the site's origin, `config.js` `sailsBase`) first, the static files below as the fallback. The list is API rows then the static sails (by id); empty, failing or absent API = static only. `?sails=static` (or `?fixture=1`) skips the API. |
| `_worker.js/routes.js` | `/r/<id>`: the static page when `sails/<id>/sail.json` exists, else the proxy's replay rendered with `lib/pages-template.js` (60 s cache), else `404.html` (404). `/replays/`: static unless the proxy lists ≥ 1 replay, then rendered over API + static rows. |
| `r/<id>/index.html`, `replay-page.js` | One replay: still `<img>` + OG tags, replay on tap, Share. |
| `sails/sails.json`, `sails/<id>/{sail.json,still.png,replay.mp4}` | The data, in the shapes text2sail's `GET /api/sails` and `/api/sails/<id>` will serve. |
| `tools/build-sails.mjs` | Tracks → data + pages. `node web/tools/build-sails.mjs --src <folder with the GPX files>` (sails listed in `sails/manifest.json`). |
| `tools/build-shore.mjs` | Shoreline behind each card: NOAA ENC land + coastline (public domain) for the area the track band shows, clipped, simplified to ~2 px, written into `sails/<id>/sail.json` as `shore`. Run after `build-sails.mjs` (which keeps an existing `shore`): `node web/tools/build-shore.mjs [id…]`. |
| `lib/pages-template.js` | `listPage` / `sharePage`: the HTML of `/replays/` and `/r/<id>/`, used by the build tools and by the worker (`tools/pages-template.mjs` re-exports it). A text2sail detail's absolute `still`/`video` URLs are used as is; with no still yet, the page draws the card inline. |
| `tools/t2s-fixtures.mjs` | Writes `fixtures/t2s/` (the three text2sail public bodies: `next-sail.json`, `replays-list.json` = the two newest `sails.json` rows, `replay-7Q2K.json` = `sails/7Q2K/sail.json` with text2sail's media paths) from the static sails. `node web/tools/t2s-fixtures.mjs`; `--check` reports drift and `test/t2s-fixtures.test.js` fails on it. The server proxy tests read the same files. |
| `tools/local-test-day.sh` | Web part of the local test day: `node --test`, the fixture and site-chrome checks, then serves the repo on `:8080` (`PORT=` to change) and prints the URLs to open (forecast fixture, `/replays/?fixture=1`, `/r/7Q2K/`, Text to Sail). `--no-serve` stops after the checks. local-test-day 1/2 grows it into `tools/local-test-day.sh`. |
| `tools/worker-dist.mjs` | Deploy step: makes `<dist>/_worker.js/` self-contained (see Deploy and domains). |
| `tools/build-site.mjs` | Stamps the shared header/footer into the hand-written pages (between `<!-- site-header -->` / `<!-- site-footer -->` markers) and rebuilds `/replays` and `/r/<id>` from the published data. Run it after changing `siteHeader`/`siteFooter`; `--check` reports drift, and `test/site.test.js` fails on it. |
| `tools/version-assets.mjs` | Deploy step (`deploy.sh` runs it on the dist): one `?v=<hash of the site's code>` on every local `.js`/`.css` URL in the HTML and in module imports. The zone caches JS/CSS for 4 h but HTML for 0, so without it a returning visitor can run new HTML with an old script. It also writes the id into `<dist>/_worker.js/version.js`, and the worker adds it to the pages it renders (`lib/asset-version.js`). The source in `web/` stays unversioned. |
| `tools/render-sails.mjs` | Still PNG + 14 s MP4 per sail (Playwright + ffmpeg): `node web/tools/render-sails.mjs [id…]`. |
| `tools/export-frames.mjs` | The Swift parity fixtures: `frameAt` for 7Q2K at 0, 3.5, 7, 10.5 and 14 s, plus 7Q2K's untrimmed fixes, the same fixes as `sail-7Q2K.gpx` and what `build-sails.mjs` publishes from that GPX (`sail-7Q2K-gpx.json`, the expected output of Swift `SailBuilder`'s GPX path), written to `apple/WindCore/Tests/WindCoreTests/Resources/sail-7Q2K-{frames,raw,gpx}.json` and `sail-7Q2K.gpx`. Run `node web/tools/export-frames.mjs` after changing `frameAt` or `build-sails.mjs`; `--check` reports drift, and `test/export-frames.test.js` fails on it. |

Serve `web/` as the site root to try them (`python3 -m http.server 8080 --directory web`, then `/replays/`,
`/r/7Q2K/`); `?now=<ISO>` on `/replays/` moves the 30-day window.
