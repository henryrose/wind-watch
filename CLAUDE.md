# Wind Watch

Personal iPhone + Apple Watch app (plus a one-page web version) showing the hourly HRRR wind
forecast for Port Townsend Bay, WA. One user. Watch complications are the primary surface.

## Architecture in ten lines

1. A Cloudflare Worker (`server/`) runs a cron every 10 min, pulls HRRR (and NBM after the HRRR
   horizon, §4.2a) from Open-Meteo (`cell_selection=sea`), bakes one ~2.4 KB JSON payload into KV, and serves it at `GET /v1/wind`
   with an ETag. `?lat&lon` serves a custom location on demand.
2. Clients never call Open-Meteo. The payload is the only contract: `docs/DESIGN.md` §4.2.
3. `apple/WindCore` (Swift package) decodes the payload into a `Forecast` view model and holds
   all derivations: Beaufort, compass, trust state, twilight stops, timeline entries, the chart.
   The chart is one Canvas drawing (`WindChart`) over a pure `ChartGeometry` that ports
   `docs/design/reference/chart_reference.py`; the watch strip, phone, landscape and the
   complication mini strip are the same view with different `ChartStyle`s.
4. Three Apple targets link it: iOS app, watchOS app, watchOS widget extension (complications).
5. Watch app and widget share an App Group cache; the widget's timeline is built from one fetch,
   one entry per hour, so complications roll forward with no network.
6. Stale data is always labelled (fresh < 90 min, stale < 6 h, old beyond). Chart ends at the
   HRRR horizon; nothing is padded.
7. `web/` is a static page consuming the same payload.
8. Signing, bundle prefix, API base come from xcconfig; nothing machine-specific is committed.
9. Accounts (Apple Developer, Cloudflare) live on a different Mac; see
   `docs/HANDOFF-OTHER-MACHINE.md` for deploy, signing, device tests and TestFlight.
10. Build state and decisions: `progress.md`.
11. Sails (upcoming sails, tracks, notes, recaps) belong to **text2sail**, not the Worker; the
    forecast never needs an account. Boundaries: `docs/adr/0001-sails-system-boundaries.md`.

## Documents

- `InitialPrompt.md` — the brief.
- `docs/DESIGN.md` — architecture, API contract, refresh model, costs, staged plan.
- `docs/design/` — the UI design package. Read `README.md` first, then `DESIGN-HANDOFF.md`
  (the contract: tokens, chart spec, scrub, per-surface layouts, acceptance checklist; wins over
  the renders), `reference/renders/*.png`, `reference/artboards/*.dc.html` (exact values),
  `reference/chart_reference.py` (chart maths). §6.4d (round two) supersedes anything above it.
- `docs/IMPLEMENTATION_PLAN.md` — multi-agent task breakdown. §0 reconciles the two docs above.
- `docs/LOOP_PROMPT.md` — orchestrator prompt.
- `docs/adr/` — architecture decision records. 0001: who owns what once Sails arrive.
- `docs/sails/SAILS-CONTEXT.md` — Sails discussion so far: current focus (share card), canvas link, parked ideas.
- `docs/design/sail-replays/` — **Sail Replays** design handoff (8 Dec 2026): the share card, the 14 s replay, and the web pages (`/replays`, `/r/<id>`, nav). Read `HANDOFF.md` first; `reference/` has renders, artboards, generators, the MP4. Track data for it: `docs/sails/data/`.

## Commands

```sh
# Server (Cloudflare Worker, TypeScript)
export PATH="$HOME/.nvm/versions/node/v24.13.0/bin:$PATH"   # authoring Mac only; use nvm/your node 24 elsewhere
cd server && pnpm install && pnpm test && pnpm typecheck
pnpm dev --test-scheduled --port 8787                        # local Worker (no `--` before the flag)
curl -s "http://localhost:8787/__scheduled?cron=*/10+*+*+*+*" # bake into local KV (hits Open-Meteo once)
curl -i localhost:8787/v1/wind                                # 200 + ETag; repeat with If-None-Match → 304
pnpm deploy | pnpm tail | pnpm kv:get default:body            # deploy Mac only (see server/README.md)

# Swift package (pure logic + shared SwiftUI; tests run on macOS)
cd apple/WindCore && swift test

# Apple apps (XcodeGen project; simulator builds need no signing)
cd apple && ./build.sh gen      # regenerate WindWatch.xcodeproj from project.yml after changing targets/files
./build.sh ios                  # WindWatch scheme → iPhone 18 Pro simulator (compiles all three targets)
./build.sh watch                # WindWatchWatch scheme → Apple Watch Series 12 (46mm) simulator
./build.sh all                  # gen + swift test + ios + watch
# Run with fixture data: launch with env WW_FIXTURE=1 (+ WW_STATE=stale|old|offline|horizon|firstrun|updating,
# WW_NOW=<ISO8601>, WW_TYPE_SIZE=ax3, WW_SCREEN=location|about|replays|replays-empty|replay|import|text2sail|menu (import = the GPX import sheet holding sail-7Q2K.gpx, WW_IMPORT=error the too-short sheet; menu = the ⋯ sheet;
# WW_SHEET=menu-large opens it at the large detent), WW_SCRUB=<hour index>, WW_LANDSCAPE=1,
# WW_TABLE=1|0 (hourly table open/closed), WW_CANDIDATE="Name,lat,lon" (naming sheet for that point on the Location screen),
# WW_SHEET=new|edit (naming sheet for a sample pin / the selected row), WW_TOAST=1 (pin the list-full toast), WW_POPOVER=run (run-label popover open), WW_NO_SMS=1 (Text to Sail: Copy number instead of Messages), WW_NEXT_SAIL=none|thu|full|open|far (fixture next sail; Text to Sail block + menu subtitle), WW_NUDGE=1|0 (force the sailable nudge under the summary on/off), WW_SCROLL=bottom (Text to Sail scrolled to the end), WW_SAILS=0|1|3|7 (sample sails in a temporary store), WW_SAILS_ACCOUNT=none|signedin|needsname (fixture sails account; makes the link row show without `WW_T2S_BASE`) + WW_SHEET=signin (sign-in sheet, WW_SIGNIN_STEP=code|name) / WW_SHEET=unshare, WW_SAILS_LINK=7Q2K (newest sail shared), WW_OPEN_URL=<url> (opens an inbound link 1 s after launch: `https://wind.watch/`, `/l/<lat>,<lon>`, `/r/<id>` or `windwatch://…`), WW_SCREEN=replay + WW_SAIL=<index> (a sail's detail, newest first; WW_REPLAY=playing freezes the card at 7 s, WW_SHEET=edit|delete, WW_SHARE=making|start),
# WW_SEARCH="text" / WW_PIN="lat,lon" (real search / long-press naming path, needs network),
# WW_WELCOME=1 (first-launch chooser), WW_RANGE=48h|7d (chart range), WW_UNIT=f|c (temperature unit),
# WW_NBM=none (fixture without NBM `extended`) on iPhone; WW_LOCATIONS=1…12 (sample location list, Marrowstone Pt selected; fixture only)
# on both; WW_PAGE=record|strip|now|settings|complications on watch, strip is the default (record + WW_STATE=idle|recording|paused|stopped|synced|denied|recovered|empty|playing, WW_HOLD=0.4 freezes the stop pill's fill); on iPhone WW_SYNC=syncing|synced|waiting|failed with WW_SAILS (the Sail Replays sync row); WW_HOUR=<index> puts the complication gallery at that fixture hour). Wait ~7 s before a screenshot (first frame compiles a gradient).
# Always address simulators by UDID when two are booted (`xcrun simctl list devices`).

# Web (static page, no build step)
cd web && node --test
python3 -m http.server 8080     # from the repo root, then open http://localhost:8080/web/?fixture=1&state=fresh
# Web query params (web/README.md): fixture=1 (reference payload whatever config.js says), state=…, now=<ISO>,
# scheme=dark|light, hover=<slot index>, table=1|0, range=48h|7d, unit=f|c, nbm=stale|old|off, sky=off, next=none (next-sail line hidden; state=fresh holds with now=).
# Headless Chrome won't go below ~500 px wide: screenshot narrow widths through an <iframe width=375>.
# Text to Sail copy: tools/sync-t2s-copy.sh [--check]   (web/text2sail/index.html → WindCore test resource; TextToSailCopyTests diffs Copy.TextToSail)
# Site chrome: node web/tools/build-site.mjs   (one header + footer on every page, from lib/pages.js; rebuilds /replays + /r/<id> from sails/)
# Sail Replays: node web/tools/build-sails.mjs --src <gpx folder>  (data + /replays + /r/<id> pages; sails/manifest.json)
#               node web/tools/build-shore.mjs [id…]                (bake NOAA shoreline into sails/<id>/sail.json; network)
#               node web/tools/render-sails.mjs [id…]               (still.png + replay.mp4 per sail; Playwright + ffmpeg)
#               python3 -m http.server 8080 --directory web          (then /replays/ and /r/7Q2K/)
# text2sail fixtures: node web/tools/t2s-fixtures.mjs [--check]   (fixtures/t2s/*.json from the static sails; server + web tests read them)
# Local test day: tools/local-test-day.sh [--no-check] [--no-sims] [--serve] [--pause]   (every suite; builds, boots iPhone 18 Pro +
#   Series 12 and screenshots ~36 fixture screens into .local-test-day/<time>/; prints every dossier's checklist; --serve then serves :8080)
# Local test day (web only): web/tools/local-test-day.sh [--no-serve]    (web tests + fixture/site checks, serves :8080, prints the URLs)
```

## Layout

- `server/` — Worker: `src/transform.ts` (Open-Meteo → payload), `nbm.ts` (NBM window, 3-h blocks, fallback), `sun.ts`, `summary.ts`, `index.ts` (fetch + scheduled), tests in `test/`.
- `apple/WindCore/` — Swift package: `Payload`, `Forecast`, `Beaufort`, `Compass`, `Trust`, `Twilight`, `TimelineBuilder`, `WindClient`, `AppGroupStore`, `ForecastSession`, `SavedLocation` (location list, name rules, geocoder order, migration), `HRRRCoverage`, and `UI/` (tokens, glyphs, `ChartStyle`, `ChartGeometry`, `ChartModel`, `WindChart`, `MiniStrip`, `TrustLineView`). `Tests/…/ChartReferenceTests` checks the geometry against the reference SVGs.
- `apple/WindWatch/` iOS app · `apple/WindWatchWatch/` watchOS app · `apple/WindWatchComplications/` widget extension · `apple/Shared/` views compiled into more than one target (`PhoneWatchSession` = the one WCSession delegate: location list phone → watch, sails watch → phone; `CurrentLocation` = the GPS provider for the "Current Location" row).
- `apple/Config/Shared.xcconfig` (tracked) + `Local.xcconfig` (untracked: team id, bundle prefix).
- `web/` — `index.html`, `app.js`, `lib/derive.js` (pure derivations), `config.js` (API base). Sail Replays: `lib/sailcard.js` (card + replay maths), `lib/replay.js`, `lib/pages.js`, `replays/`, `r/<id>/`, `sails/` (data, stills, MP4s), `tools/`.
- `apple/WindCore/Sources/WindCore/Sails/` + `UI/SailCard.swift` — Sail Replays card (Canvas, `time` param) and MP4 exporter; `SailRecording` (the watch's raw NDJSON) and `RecordingStats` (live readout) for replays-record.
- `fixtures/` — captured Open-Meteo responses and `payload-reference.json` (shared by all tests and previews).
- `docs/` — `DESIGN.md`, `design/` (UI package), implementation plan, screenshots (`d7-*` and `web-d7-*` are the round-two design set; `d6-*` the first pass), `HANDOFF-OTHER-MACHINE.md`.

## Rules

- Use `pnpm`, not `npm`. Node 24.
- Integers in knots. Arrows rotate `dirFrom + 180`. Never hardcode team ids, bundle prefixes,
  KV ids, or API URLs.
- Never commit `apple/Config/Local.xcconfig`.

## Capability loop

Work arrives as slices of a capability. The dossier `docs/capabilities/<slug>.md` is the state (nine stages;
stages 1–5 happen in Cowork, 6–9 here); `docs/capabilities/QUEUE.md` is the order; `docs/capability-matrix.md`
is the surface-by-surface inventory. One slice = one branch `cap/<slug>/<n>` from `main` = one PR titled
`<slug> <n>/<total>: <one line>` whose body lists the acceptance items passed, the suites run, screenshots and
the dossier link. Each slice: code, tests, fixtures, screenshots where UI changed, a `progress.md` entry, one
commit. Before the PR: every suite (`server`, `WindCore`, `web`, `./build.sh all`) and the neighbouring
handoffs' acceptance lists. A text2sail slice that this repo consumes ships first, and the consumer hides the
feature while the endpoint is absent. Never deploy from a dev session: the deploy Mac's scheduled task pulls
merged PRs, validates (`docs/validate/`, `.validate/`, both git-ignored) and deploys when Henry fires it.
Hand-off to Claude Code: stages 1–5 end by adding one row per slice to the Tasks table in `progress.md`
(workstream `W`, ID `W-<slug>-<n>`, status `todo`, the dossier's prompt as the brief). Claude Code then runs
`docs/LOOP_PROMPT.md` (capability mode) with `/loop`: it takes the next `todo` slice whose dependencies are
merged, implements, verifies, opens the PR, marks the row `pr-open` with the URL, and waits for the merge before
the next slice. Nothing here deploys.
