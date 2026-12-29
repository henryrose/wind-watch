# Wind Watch — handoff to the deploy Mac

Written 2026-10-21. This is the checklist for the machine that owns the Apple Developer and
Cloudflare accounts. Everything up to here was built and verified on a different Mac with no
accounts: server logic and local run, the Swift package, the iPhone and watch apps and
complications in simulators, and the web page. What is left is deploy, signing, device
behaviour, and TestFlight.

Read first: `CLAUDE.md` (architecture in ten lines), then `progress.md` (what was verified and
the decisions log), then this file. `docs/DESIGN.md` and `docs/design/DESIGN-HANDOFF.md`
are the contracts if you need to change behaviour.

## 1. Clone and tools

```sh
git clone <repo> wind-watch && cd wind-watch
# Node 24 (nvm: `nvm install 24 && nvm use 24`), pnpm 12+, Xcode 27 with the watchOS simulator runtime
brew install xcodegen
```

`server/.npmrc` pins the public npm registry on purpose (the authoring Mac's global npmrc
pointed at a private feed). Leave it.

## 2. Deploy the Worker (Cloudflare account)

Full runbook: `server/README.md`. Short form, all from `server/`:

```sh
pnpm install
pnpm wrangler login
pnpm wrangler kv namespace create WIND     # paste the printed id into wrangler.toml, replacing REPLACE_ON_DEPLOY
pnpm deploy                                 # prints https://wind-watch.<account>.workers.dev
```

Then either wait up to 10 minutes for the cron's first bake, or run it once by hand:

```sh
pnpm wrangler dev --remote --test-scheduled --port 8787
curl -s "http://localhost:8787/__scheduled?cron=*/10+*+*+*+*"     # in another shell → "Ran scheduled event"
```

Confirm:

```sh
curl -i https://wind-watch.<account>.workers.dev/v1/wind | head -20
# expect 200, ETag: "sha256-…", Cache-Control: no-cache, body starting {"v":1,"loc":{"name":"Port Townsend Bay"
curl -i -H 'If-None-Match: "<that etag>"' https://wind-watch.<account>.workers.dev/v1/wind | head -3
# expect 304
```

Commit the `wrangler.toml` change (the KV id is not a secret).

**`wind.watch/v1/*` route (t2s-endpoints 2, Dec 2026).** `wrangler.toml` now has `routes = [{ pattern = "wind.watch/v1/*", zone_name = "wind.watch" }]`
and `[vars] T2S_ORIGIN`. Add the route on the first deploy after that merge: `pnpm deploy` (`wrangler deploy`) creates it
from `routes`, so nothing is clicked. The zone must be proxied (orange cloud). Then check
`curl -i https://wind.watch/v1/sails/next` (204 or 200, `Cache-Control: public, max-age=60`) and that
`https://wind.watch/v1/wind` still answers. Pages keeps the rest of the apex.

**Universal links (app-awareness 1, Dec 2026).** `web/deploy.sh` now generates
`.well-known/apple-app-site-association` from `WW_TEAM_ID` / `WW_BUNDLE_PREFIX` (environment, or `apple/Config/Local.xcconfig`
on this Mac). It aborts if they are empty or still `com.example`. After the deploy:
`curl -sI https://wind.watch/.well-known/apple-app-site-association` → 200, `content-type: application/json`, no redirect.
Apple's CDN (`https://app-site-association.cdn-apple.com/a/v1/wind.watch`) picks it up within a day. Nothing opens the app
until app-awareness 2 ships the entitlement.
app-awareness 2 adds `applinks:wind.watch` to `WindWatch.entitlements`. The App ID needs the **Associated Domains**
capability turned on in the developer portal (automatic signing does it on the first device build). Device check: send
yourself `https://wind.watch/r/7Q2K` in Messages and tap it, and it opens the replay; `https://wind.watch/l/48.1455,-122.7570`
opens the naming sheet. To test before Apple's CDN has the file, add `applinks:wind.watch?mode=developer` to a local,
uncommitted copy of the entitlements and turn on Settings → Developer → Associated Domains Development.

**Pages worker → proxy (t2s-endpoints 3, Dec 2026).** On the first web deploy after that merge, check that the Pages
worker's subrequest to `https://wind.watch/v1/replays…` reaches the Worker route above. Same-zone subrequests from a
Pages function can skip zone routes. The test: once text2sail lists a replay, `curl -s https://wind.watch/replays/`
must list it. If it doesn't, set the Pages env var `SAILS_API` to the Worker's workers.dev origin
(`https://<worker>.<account>.workers.dev`) and redeploy the site. Before that, `web/tools/local-test-day.sh`
(t2s-endpoints 4) runs the web checks and serves the site locally. The bodies text2sail returns are in
`fixtures/t2s/`.

**Replay media + purge (replays-share 4, Dec 2026).** The Worker now serves `/v1/replays/<id>/still.png` and `/replay.mp4`
from text2sail behind the Cache API, and takes `POST /v1/internal/purge` from text2sail on unshare. One shared secret,
set on both sides (any long random string, e.g. `openssl rand -hex 32`; never committed):

```sh
cd server && pnpm exec wrangler secret put PURGE_SECRET        # paste the secret
fly secrets set -a text2sail WORKER_PURGE_URL=https://wind.watch/v1/internal/purge WORKER_PURGE_SECRET=<same secret>
```

Check after the deploy: `curl -s -o /dev/null -w '%{http_code}' -X POST https://wind.watch/v1/internal/purge` → `401`;
once a replay is shared, `curl -sI https://wind.watch/v1/replays/<id>/still.png` → `200 image/png`, and after unsharing it
in the app the page and listing are gone within a minute. Without the secret the purge answers 401 and caches simply
expire (60 s for lists, media until their `?v` is no longer linked).

## 3. Point the clients at it

| File | Setting | Set to |
|---|---|---|
| `apple/Config/Shared.xcconfig` | `WW_API_BASE = https:/$()/REPLACE.workers.dev` | `https:/$()/wind-watch.<account>.workers.dev` (keep the `$()`; it stops xcconfig reading `//` as a comment) |
| `web/config.js` | `window.WW_CONFIG = { apiBase: "" }` | `{ apiBase: "https://wind-watch.<account>.workers.dev" }` |

The apps treat a host containing `REPLACE` as "no server" and never fetch, so until this is set
they only work in fixture mode. Commit both.

## 4. Signing (Apple account)

```sh
cp apple/Config/Local.xcconfig.example apple/Config/Local.xcconfig   # untracked, gitignored
```

Edit `Local.xcconfig`: `WW_TEAM_ID = <10-char team id>`, `WW_BUNDLE_PREFIX = <your reverse-DNS prefix>`.
For Sail Replays links (replays-share 5) also set `WW_T2S_BASE = https:/$()/text2sail.fly.dev` (the text2sail host). Left empty,
the app hides `Get a link`. Device check: sign in with your number, the code arrives by SMS and iOS offers it above
the keyboard; `Get a link` on a sail → `wind.watch/r/<id>`; `Unshare…` → the page 404s within a minute
(`web/404.html`; `curl -sI https://wind.watch/r/<id>/` → 404).
Bundle ids become `<prefix>.windwatch`, `.windwatch.watchkitapp`, `.windwatch.watchkitapp.complications`
and the App Group `group.<prefix>.windwatch`. Nothing else needs editing.

Open `apple/WindWatch.xcodeproj` (or `cd apple && ./build.sh gen` first if you changed
`project.yml`). With automatic signing, Xcode registers the three bundle ids and the App Group
on first build. If it complains about the group, add it once in the developer portal with the
same name.

**HealthKit (replays-record 1, Dec 2026).** Both the iPhone app and the watch app now carry
`com.apple.developer.healthkit` (with an empty `healthkit.access`). The watch also carries `WKBackgroundModes: workout-processing`.
Before the next device build or TestFlight upload, enable **HealthKit** on the `<prefix>.windwatch` and
`<prefix>.windwatch.watchkitapp` App IDs in the developer portal. Automatic signing usually does this itself; if it
doesn't, regenerate the profiles. In App Store Connect, add this to the review notes:

> Recording uses HealthKit only to run a Sailing workout session so GPS stays active with the wrist down; the app writes
> that workout and reads nothing.

The record button arrives in replays-record 2; until then the entitlement is present but unused.

## 5. Build and run on devices

Select the `WindWatch` scheme and your iPhone; the watch app is embedded and installs on the
paired watch. Then select `WindWatchWatch` and the watch to run it standalone for debugging.

Simulator builds without signing still work here: `cd apple && ./build.sh all`.

Debug environment variables (set in the scheme's Run → Arguments → Environment):

| Variable | Effect |
|---|---|
| `WW_FIXTURE=1` | load `fixtures/payload-reference.json` instead of the network; also mirrors it into the App Group so complications render it |
| `WW_STATE=stale\|old\|offline\|horizon\|firstrun\|updating` | force a trust state |
| `WW_NOW=<ISO8601>` | pin the clock |
| `WW_SCREEN=location\|about` (iPhone) / `WW_PAGE=now\|strip\|settings\|complications` (watch) | open a screen directly; `complications` is DEBUG-only and takes `WW_FAMILY=rectangular\|circular\|corner\|inline` |
| `WW_TYPE_SIZE=xl…ax5` (iPhone) | Dynamic Type override |
| `WW_SAVE_CUSTOM="Name,lat,lon"` (iPhone, DEBUG) | save and select a custom location at launch, pushing it to the watch |

## 6. Device test matrix

These are the things a simulator cannot prove. Tick them in `progress.md` when done.

| # | Test | Expect |
|---|---|---|
| 1 | Fresh install, phone on Wi-Fi, open the iPhone app | first paint `No data yet…` then live numbers within ~2 s; trust line `as of HH:MM · HRRR nnZ · ends …` |
| 2 | Open the watch app with the phone nearby | same data; `WidgetCenter` reload after the fetch |
| 3 | Add the rectangular, circular, inline and corner complications to a face | all four render from one fetch; circular frame rule: `8` vs `15` do not move the arrow |
| 4 | Phone off or in airplane mode, watch on cellular, open the watch app and pull to the strip | fetch succeeds over cellular; numbers update |
| 5 | Watch in airplane mode for over an hour, glance at the complication across an hour boundary | numbers roll to the next hour with no network; after 90 min the trust text turns amber (`as of HH:MM`), circular ring goes dashed amber |
| 6 | Leave it 6+ hours | numbers dim to `ink.old`, label gains the weekday |
| 7 | Break the server (`wrangler delete` the route, or set a wrong `WW_API_BASE` in a debug build) and open the app | amber `Couldn't reach server · showing data from HH:MM` over the cached numbers, never blank |
| 8 | On the phone, save a custom location (search or long-press the map), select it | phone shows the custom name; watch Settings shows the custom plate within a minute (WatchConnectivity application context; the phone's choice wins over a wrist toggle) and the watch fetches `?lat&lon`. Already proven once on paired simulators; this row confirms it on hardware, including delivery while the watch app is suspended |
| 9 | On the watch, toggle back to Port Townsend Bay with the phone away | works standalone; the toggle is local |
| 10 | Let the forecast run past its horizon (or `WW_STATE=horizon` on device) | complications show `—` / `No forecast — open app`, app shows `No forecast · last run HRRR nnZ <Day>` |
| 11 | Open the web page at the deployed `apiBase` | live data; kill the Worker route → amber offline line with cached data on reload |
| 12 | GPX import (replays-ios 3): AirDrop the GPX exports of Henry's seven sails (the folder `web/tools/build-sails.mjs --src` was run on; not in the repo, which keeps only `apple/WindCore/Sources/WindCore/Resources/sail-7Q2K.gpx`) to the phone → **Save to Files**. In the app: Sail Replays → `+` → pick every file of one day → `Import N files as one sail?` with one preview → Import; repeat per day | seven rows with the right dates and venues (venue prefilled when within 5 nm of a saved location); stats match `wind.watch/replays` for the same days; importing a file again says `Already on this iPhone`; `windwatch://replays/<row id>` in Safari opens the sail |

## 7. TestFlight

Archive `WindWatch` (Product → Archive, Any iOS Device), Distribute → App Store Connect →
Upload. Internal testing needs no review; add yourself as an internal tester and install from
the TestFlight app; the watch app comes along. Builds expire after 90 days, so re-upload
quarterly, or move to an unlisted App Store release later to stop that (DESIGN §9).

Before archiving: `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `apple/project.yml`
(currently 0.1.0 / 1), real app icons in the two `Assets.xcassets` (the sets are empty), and
the About screen's attribution is already in place.

External testers or an App Store listing need a privacy policy URL and support contact:
`https://wind.watch/privacy.html` (`web/privacy.html`; the old `windwatch.wilder-roses.com` 301s there) and
`windwatch@wilder-roses.com` (Squarespace forwarding). App Privacy answers to match the page:
no tracking; Usage Data and Coarse Location (custom spot, rounded to 0.01°) collected, not
linked to the user, used for app functionality and analytics.

## 8. Rows in `progress.md` marked other-machine

| Item | Verified by |
|---|---|
| Worker deploy + KV + cron live | §2 |
| Real API base in Shared.xcconfig and web/config.js | §3 |
| Signing, device install, App Group container shared by app and extension | §4, §5 |
| Cellular standalone, hour-boundary rollover, 90-min / 6-h flips on a wrist | §6 rows 4–6 |
| Complications on a real face | §6 row 3 |
| WatchConnectivity custom-location round trip | §6 rows 8–9 |
| TestFlight upload | §7 |

## 9. Everyday commands afterwards

```sh
# server
cd server && pnpm test && pnpm typecheck      # before deploying
pnpm deploy                                    # redeploy code + cron; KV untouched
pnpm tail                                      # live logs
pnpm kv:get default:etag                       # inspect the bake

# apple
cd apple && ./build.sh all                     # gen + swift test + both simulator builds
cd apple/WindCore && swift test                # package only

# web
cd web && node --test
```
