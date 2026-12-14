# Capability: app-awareness

Queue #11 · repos: wind-watch (web, iOS) · matrix rows: Open in app via universal links (`/`, `/l/*`, `/r/*`); AASA; the Smart Banner `app-argument` · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 were written in one sitting from `SIGNOFF-2026-12-12.md` §11 (11a ship) with **10 skipped**, so `/o/*` is not in the AASA and no outing handler is built. Stage 6 is the hand-off for unattended Claude Code.

Sources: sign-off §11, `docs/design/web-app-awareness/HANDOFF.md` §3 (universal links) and §1.4, `docs/capabilities/web-followup.md` §5 S3 (the `app-argument` finding), `web/index.html` lines 15–17, `web/tools/pages-template.mjs` (`apple-itunes-app`, `.open-app`), `web/lib/awareness.js`, `web/_redirects`, `web/deploy.sh`, `apple/project.yml`, `apple/WindWatch/WindWatch.entitlements`, `apple/Config/*.xcconfig`, `apple/WindWatch/WindWatchApp.swift`, `WindCore/SavedLocation.swift`, `ForecastSession` (`select`, `tryAddLocation`), `LocationSettingsView` (`WW_CANDIDATE`), `CLAUDE.md` rule "never hardcode team ids, bundle prefixes".

## 1. PM · coherence — done 2026-12-12

**What it is.** When the app is installed, links to `wind.watch/`, `wind.watch/l/<lat>,<lon>` and `wind.watch/r/<id>` open the app at the right place; when it is not, they open the web page as today. The Smart App Banner's `Open` hands the app a validated URL (no query string, allow-listed paths), closing finding S3 from `web-followup`. The `Open in app →` control on a replay page becomes the universal link instead of the App Store.

**Who, when.** An iPhone owner with the app who taps a replay link in Messages, or a saved-spot link later, or `Open` on the banner. Everyone else sees no change.

**The job nothing else does.** Makes the web and the app the same product for someone who has both: one link, the better surface. Also the only place the app validates inbound URLs, which `replays-share` ids and future outing links will flow through.

**Already on main.** Web: `apple-itunes-app` meta on `/` (rewritten to `location.href` by inline script), `/replays/` (fixed argument) and `/r/<id>/` (the canonical URL); `.open-app` on `/r/<id>/` → App Store; `_redirects` `/ios`; `lib/awareness.js` platform rules; Pages `_worker.js` (directory form after `t2s-endpoints` 3). iOS: no URL handling, no associated domains, entitlements carry only the App Group; `SavedLocation`, `ForecastSession.select/tryAddLocation`, the naming sheet with `WW_CANDIDATE`. `replays-ios` (list, detail) and `replays-share` 5 (client) exist before this capability's second slice runs.

**Simplest version.** One AASA file generated at deploy from the deploy Mac's team id and bundle prefix (never committed), one `_headers` line, one `AppLink` parser in WindCore, one entitlement, two SwiftUI modifiers, an `appArgument()` helper on the web. No design work.

**Neighbours.** Depends on `replays-share` (stable `/r/<id>`), `replays-ios` (a screen to land on). `web-locations` (#13, deferred) will give `/l/*` a web page; until then `/l/*` 302s to `/` on the web and is handled fully in the app. `outing-card` (#10, skipped) would add `/o/*` later by one AASA line and one enum case. Must not: hardcode team id or bundle prefix in the repo; accept arbitrary query strings into the app.

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| Web | belongs | AASA file + headers, `app-argument` validation, `Open in app →` target, `/l/*` redirect. |
| iOS | belongs | Associated domain, URL parsing, routing to main / location / replay. |
| watchOS | no | Universal links do not target the watch app; nothing to do. |
| Worker | no | `/.well-known/…` is served by Pages; the Worker route is `/v1/*` only. |
| SMS / Discord / text2sail | no | Outgoing links already use `wind.watch/r/<id>`; nothing changes. |

## 3. Design — no UI

No new screens. Landing states reuse existing ones: main (`/`), the Location screen's naming sheet for an unknown `/l/` point (`docs/design/handoff-2026-10-26` location sheet; `WW_CANDIDATE` hook), the replay detail from `replays-ios` for `/r/<id>`. The web's `Open in app →` keeps its place and label (`docs/design/sail-replays/HANDOFF.md` §3).

## 4. Engineer · technical design — done 2026-12-12

### 4.1 Web

**AASA.** Committed template `web/.well-known/apple-app-site-association.template`:
```json
{ "applinks": { "details": [ { "appIDs": ["{{APP_ID}}"], "components": [
  { "/": "/", "comment": "home" },
  { "/": "/l/*", "comment": "location" },
  { "/": "/r/*", "comment": "replay" } ] } ] } }
```
`web/tools/build-aasa.mjs <teamId> <bundlePrefix> <dist>` writes `<dist>/.well-known/apple-app-site-association` with `APP_ID = <teamId>.<bundlePrefix>.windwatch`; it refuses to run with an empty or `com.example` value. `deploy.sh` reads `WW_TEAM_ID` / `WW_BUNDLE_PREFIX` from the environment or, when unset, parses them from `apple/Config/Local.xcconfig` (deploy Mac only), then calls the tool after the copy step. `web/_headers` (new, Pages):
```
/.well-known/apple-app-site-association
  Content-Type: application/json
  Cache-Control: public, max-age=3600
```
`deploy.sh` copies `_headers`. The file must be served at the apex over HTTPS with no redirect (the `_worker.js` host canonicalisation already leaves `wind.watch` paths alone); `ASSETS.fetch` serves it.

**`app-argument` validation** (S3). `lib/awareness.js` gains
`export const APP_LINK = /^\/(?:$|l\/-?\d{1,2}(?:\.\d{1,5})?,-?\d{1,3}(?:\.\d{1,5})?\/?$|r\/[A-HJ-NP-Z2-9]{4,8}\/?$)/;`
and `export function appArgument(loc, site = SITE) { const p = loc.pathname.replace(/\/+$/, '') || '/'; return site + (APP_LINK.test(p) ? p : '/'); }`. `index.html`'s inline rewrite becomes `document.getElementById('itunes-meta').content = 'app-id=6825620891, app-argument=' + appArgument(location)` inside `app.js` (module), with the static fallback `https://wind.watch/` left in the HTML. `pages-template.js`: `/replays/` argument → `https://wind.watch/` (not an app link; the app opens main); `/r/<id>/` keeps its canonical URL (already query-free).

**`Open in app →`.** `pages-template.js` `.open-app` href → `${SITE}/r/${s.id}` with `rel="noopener"` and `data-event="open_app"`; on non-Apple platforms `replay-page.js` hides it (`isIOS(ua)` false → `hidden`), since the universal link is meaningless there and the App Store badge lives in the footer card. Caveat recorded: a universal link tapped on a page from the same domain does not launch the app directly in Safari; iOS shows its own "Open" affordance at the top instead. That is Apple's behaviour and the Smart Banner is the primary same-domain path; the link still works from Chrome iOS, Messages, Mail and when the page was reached via a redirect.

**`/l/*` on the web.** `_redirects`: `/l/* / 302` until `web-locations` ships (a stranger gets the forecast, not a 404).

**Tests** (`web/test/awareness.test.js`, `site.test.js`): `appArgument` for `/`, `/?lat=1&lon=2` → `/`, `/replays/` → `/`, `/r/7Q2K/` → `/r/7Q2K`, `/r/../x` → `/`, `/l/48.11,-122.77` kept, `/l/91,0` → `/`, `/text2sail/` → `/`; `build-aasa.mjs` with `ABCDE12345 com.acme` produces valid JSON with `ABCDE12345.com.acme.windwatch` and exactly three components, none `/o/`; refuses `com.example`; `_headers` contains the AASA block; `r/7Q2K/index.html` has `class="open-app" href="https://wind.watch/r/7Q2K"` and no `apps.apple.com` in `.open-app`; `index.html` no longer contains `location.href` in the itunes script; `_redirects` has the `/l/*` line.

### 4.2 iOS

**Entitlement.** `apple/WindWatch/WindWatch.entitlements` adds `com.apple.developer.associated-domains` = `[ "applinks:wind.watch" ]` (no team id, no prefix: the domain is public). `project.yml` unchanged except `CFBundleURLTypes` for a custom scheme `windwatch` (`CFBundleURLName: $(WW_BUNDLE_PREFIX).windwatch`), used by tests, screenshots and as the simulator path (`xcrun simctl openurl <udid> "windwatch://r/7Q2K"`); the parser treats `windwatch://<path>` exactly like `https://wind.watch/<path>`.

**Parser** — `WindCore/AppLink.swift`:
```swift
public enum AppLink: Equatable, Sendable {
    case home
    case location(lat: Double, lon: Double)
    case replay(id: String)
    /// nil for anything not on the allow-list. Hosts: wind.watch, www.wind.watch, windwatch (scheme).
    public static func parse(_ url: URL) -> AppLink?
}
```
Rules: scheme `https` + host `wind.watch` / `www.wind.watch`, or scheme `windwatch`; path components after trimming slashes: `[]` → `.home`; `["l", "<lat>,<lon>"]` with both finite, lat ∈ [−90, 90], lon ∈ [−180, 180], rounded to 0.0001 → `.location`; `["r", id]` with `^[A-HJ-NP-Z2-9]{4,8}$` → `.replay`; anything else (including `replays`, `text2sail`, `compare.html`, extra components, `..`, percent-encoded slashes) → `nil`. Query and fragment are ignored entirely. `NSUserActivity.webpageURL` and `onOpenURL` feed the same function.

**Routing** — `apple/WindWatch/AppLinkRouter.swift` (`@Observable final class AppLinkRouter`, in the environment), `WindWatchApp` adds `.onOpenURL { router.open($0) }` and `.onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { if let u = $0.webpageURL { router.open(u) } }`. `open(_:)`: `nil` → dismiss sheets, show main (same as `.home`). `.home` → pop to main. `.location(lat, lon)` → if a saved location is within 300 m (`SavedLocation.distance(to:)`, haversine, new helper) select it; else open the Location screen with the naming sheet for that point (the `WW_CANDIDATE` code path, name prefilled by the geocoder as today) and select on save. `.replay(id)` → open the Sail Replays list (route from `replays-ios`) and push the detail: a local recording whose `sharedId == id` if present, else fetch `GET <WW_API_BASE or https://wind.watch>/v1/replays/<id>` through `SailsClient.publicReplay(id)` (added here; it is a nameless read via the proxy) and show the read-only detail; failure → the list with a toast `Couldn't open that replay.` A pending link while `needsWelcome` is true is kept and applied after the welcome chooser. Fixture hook: `WW_OPEN_URL="https://wind.watch/r/7Q2K"` applies the link 1 s after launch (screenshots and `simctl`-free runs).

**Tests** (`WindCoreTests/AppLinkTests.swift`): the allow-list table above (≥ 20 cases, both hosts and the scheme), rounding, rejection of `/l/48,-122,5`, of `/r/7q2k` (lower-case), of `https://evil.wind.watch/`, of `http://wind.watch/`; `SavedLocation.distance` sanity. UI: `./build.sh ios` with `WW_FIXTURE=1 WW_OPEN_URL=…` for three screenshots.

### 4.3 Compatibility
- Apps without the entitlement keep opening the web; AASA presence changes nothing for them.
- The AASA is fetched by Apple's CDN at install/update; after the first deploy allow up to a day, or check `https://app-site-association.cdn-apple.com/a/v1/wind.watch`. Developer-mode testing on a device: `applinks:wind.watch?mode=developer` is **not** added to the committed entitlements; the deploy Mac may add it to a local Debug copy.
- `/o/*` is deliberately absent (10 skipped); adding it later is one AASA component + one enum case.

### 4.4 Slice plan (branches `cap/app-awareness/<n>`)

| n | repo | title | depends |
|---|---|---|---|
| 1 | wind-watch (web) | `app-awareness 1/2: AASA generated at deploy, validated Smart Banner app-argument, Open in app as universal link` | t2s-endpoints 3 merged |
| 2 | wind-watch (iOS) | `app-awareness 2/2: associated domain, AppLink parser and router (home, location, replay)` | 1 merged, replays-share 5 merged |

## 5. Security & privacy — done 2026-12-12

Scope: a public JSON file naming the app id, URL handling in the app, a web helper that builds the banner argument.

| id | severity | finding | fix |
|---|---|---|---|
| S1 | medium | The inbound URL is attacker-controlled (any page, message or QR can carry `wind.watch/l/…` or `/r/…`). A handler that trusted query strings or took arbitrary paths could be steered into saving locations, fetching arbitrary hosts, or showing spoofed content. | Allow-list parser: three shapes, numeric ranges, id charset, query/fragment dropped, host pinned to `wind.watch`/`www`; unknown → main. `.location` never saves silently: it either selects an existing spot or opens the naming sheet for the user to confirm. `.replay` fetches only `<proxy>/v1/replays/<id>` built from the validated id, never a URL from the link. Tests enumerate the rejections. |
| S2 | medium | `app-argument` was `location.href`, so `?fixture=1`, `?strip=1`, `?lat&lon` or anything else reached the app (web-followup S3). | `appArgument()` = origin + allow-listed pathname only; the app validates again (defence in depth). |
| S3 | low | AASA publishes the Team ID and bundle id. Public by design (every universal-link app does), but the repo rule forbids committing them. | Generated at deploy from the deploy Mac's `Local.xcconfig`; the template holds `{{APP_ID}}`; the generator refuses placeholder values; tests use a dummy id. |
| S4 | low | A universal link to `/` can be used to pop the app to the foreground from a web page (annoyance only); `/l/` could flood the naming sheet. | One link at a time: the router ignores a new link while a sheet opened by a previous link is showing. |
| S5 | low | `Open in app →` becomes a same-origin link; crawlers follow it (loop to the same page, harmless) and GA4 records `open_app` clicks only. | `rel="noopener"`, hidden on non-Apple platforms. |
| S6 | info | `/l/*` 302 to `/` drops the coordinates for web visitors until `web-locations`. No data exposure; a stranger sees the default forecast. | Accept; the app handles the full link. |
| S7 | info | The custom `windwatch://` scheme is callable by any app on the phone; it goes through the same parser and can only open main, a confirmed location sheet or a public replay. | Accept. |

**PM response.** S1 accept (slice 2, with the test table). S2 accept (slice 1). S3 accept — the generator design is the fix. S4 accept (slice 2, one line). S5–S7 noted.

## 6. Hand-off — status: ready

Common: read `CLAUDE.md` "Capability loop", this dossier, the sign-off header. Branch from `main`, one commit, suites green, PR body with acceptance items, tests, screenshots, dossier link; `progress.md` row → `pr-open <url>`.

**Slice 1 — wind-watch — `cap/app-awareness/1`**
What: `web/.well-known/apple-app-site-association.template` (exact JSON in §4.1), `web/tools/build-aasa.mjs` (args `<teamId> <bundlePrefix> <dist>`; refuse empty / `com.example`; also accepts `--from-xcconfig <path>` to parse `WW_TEAM_ID` and `WW_BUNDLE_PREFIX`), `web/_headers` (block in §4.1), `web/deploy.sh` (copy `_headers`; run the generator with `WW_TEAM_ID`/`WW_BUNDLE_PREFIX` or `--from-xcconfig ../apple/Config/Local.xcconfig`; abort the deploy if it fails), `_redirects` `+ /l/* / 302`, `lib/awareness.js` `APP_LINK` + `appArgument`, `app.js` sets the meta, `index.html` inline rewrite removed (static fallback stays), `lib/pages-template.js`: `/replays/` argument `https://wind.watch/`, `.open-app` → `https://wind.watch/r/<id>` with `rel="noopener" data-event="open_app"`, `replay-page.js` hides `.open-app` when `!isIOS(navigator.userAgent, navigator.maxTouchPoints)`; regenerate the static pages with `node tools/build-site.mjs` (it already restamps `/replays/` and the seven `/r/<id>/` pages from `sails/<id>/sail.json`; `build-sails.mjs --src` is not needed), `web/README.md` section "Universal links" (how the AASA is produced, how to check it: `curl -sI https://wind.watch/.well-known/apple-app-site-association` → `content-type: application/json`, and the Apple CDN URL), `docs/HANDOFF-OTHER-MACHINE.md`: deploy step and the CDN check. Tests per §4.1. Verify: `cd web && node --test`, `node tools/build-site.mjs --check`, `node tools/build-aasa.mjs ABCDE12345 com.acme /tmp/d && cat /tmp/d/.well-known/apple-app-site-association`. Screenshot: `docs/screenshots/app-awareness/r-7Q2K-390.png` (iOS UA, `Open in app →` visible) and `r-7Q2K-1280.png` (desktop, hidden). PR title: `app-awareness 1/2: AASA generated at deploy, validated Smart Banner app-argument, Open in app as universal link`.

**Slice 2 — wind-watch — `cap/app-awareness/2`**
What: `WindWatch.entitlements` associated domain `applinks:wind.watch`; `project.yml` `CFBundleURLTypes` (`windwatch` scheme, name `$(WW_BUNDLE_PREFIX).windwatch`) then `./build.sh gen`; `WindCore/AppLink.swift` (§4.2), `SavedLocation.distance(to lat:lon:) -> Double` (metres, haversine); `apple/WindWatch/AppLinkRouter.swift` and the two modifiers in `WindWatchApp.swift`; `.location` → select within 300 m else Location screen + naming sheet (reuse the `WW_CANDIDATE` path; extract it into `LocationSettingsView.present(candidate:)`), `.replay` → Sail Replays list + detail (local by `sharedId`, else `SailsClient.publicReplay(id)` added to `WindCore/Sails/SailsClient.swift`, base = `WW_API_BASE` host replaced by `https://wind.watch` when `WWSailsProxyBase` is unset — add `WW_SAILS_PROXY_BASE = https:/$()/wind.watch` to `Shared.xcconfig` and `WWSailsProxyBase` to Info), toast `Couldn't open that replay.`; pending link held through `needsWelcome`; one-link-at-a-time guard (S4); `WW_OPEN_URL` fixture hook. Tests `AppLinkTests.swift` (table in §4.2, ≥ 20 cases) + distance test; `swift test`; `./build.sh all`. Screenshots `docs/screenshots/app-awareness/`: `ios-link-home.png` (`WW_OPEN_URL=https://wind.watch/`), `ios-link-location-sheet.png` (`WW_OPEN_URL=https://wind.watch/l/48.0907,-122.7773` with `WW_LOCATIONS=1` so it is unknown → naming sheet), `ios-link-replay.png` (`WW_FIXTURE=1 WW_SAILS=3 WW_OPEN_URL=https://wind.watch/r/7Q2K`). Also verify by hand: `xcrun simctl openurl <udid> "windwatch://r/7Q2K"` lands on the replay. `CLAUDE.md` commands block: add `WW_OPEN_URL`. `progress.md` row. PR title: `app-awareness 2/2: associated domain, AppLink parser and router (home, location, replay)`.

### Slice 1 notes (Claude Code, 2026-12-13)

- **`appArgument` checks ranges as well as the §4.1 regex.** The regex allows `/l/99.5,-199`; the helper also refuses
  |lat| > 90 and |lon| > 180, so `/l/91,0` → `/` as §4.1's tests expect. The pattern is unchanged (`APP_LINK`).
- **`build-aasa.mjs` checks a little more than "empty or `com.example`":**
  - the team id must be 10 capitals or digits;
  - the prefix must be a dotted identifier;
  - `com.example.*` is also refused;
  - the output must parse as JSON.

  `WW_TEAM_ID` / `WW_BUNDLE_PREFIX` in the environment win over the xcconfig in both of `deploy.sh`'s paths.
- **The home page's static fallback stays `https://wind.watch/`** and `app.js` overwrites it at load. A page served
  from a path that isn't an app link (`/web/` locally) gets `/`. Checked in Chromium: `?fixture=1&strip=1` → `https://wind.watch/`.
- **The Pages worker leaves `/.well-known/…` to `ASSETS.fetch`,** so `_headers` and `_redirects` apply. Nothing changed in `_worker.js/`.
- **Screenshots** (Playwright, dark): `docs/screenshots/app-awareness/r-7Q2K-390.png` (iPhone UA, `Open in app →`
  visible) and `r-7Q2K-1280.png` (desktop, hidden).

### Slice 2 notes (Claude Code, 2026-12-14)

- **One router for every inbound URL.** `AppLinkRouter` (`apple/WindWatch/`) handles `onOpenURL` and
  `onContinueUserActivity`. It keeps replays-ios's `windwatch://replays[/<id>]` (`SailLink`) and adds `AppLink`.
  `MainView`'s own `onOpenURL` is gone. The router publishes one request, and `MainView` rebuilds its stack from main
  (`carryOut`), so a link never stacks screens on top of whatever was open.
- **The parser** (`WindCore/AppLink.swift`) also refuses:
  - a port;
  - user info;
  - any `%` in a path component;
  - dot segments.

  On the `windwatch://` scheme the first component arrives as the host and is put back in front.
  `AppLinkTests` has 22 accepted and 33 rejected URLs.
- **`.location`**:
  - A saved spot within 300 m is selected. The Current Location row is never matched.
  - Otherwise the Location screen opens its naming sheet through the same `propose` path as a long-press: HRRR
    coverage check, then the geocoder's name. Nothing is saved until Save.
  - A full list shows the list-full toast instead.
- **The §6 screenshot point is a saved spot.** `48.0907,-122.7773` is exactly the default Port Townsend Bay, which
  `WW_LOCATIONS=1` contains, so that link *selects* it. That is right by §4.2 and is kept as
  `ios-link-location-known.png`. `ios-link-location-sheet.png` uses `48.1455,-122.7570` instead, which no saved spot
  is near.
- **`.replay`**:
  - The phone's own sail whose `sharedId` matches opens in its detail (`ios-link-replay-local.png`).
  - Otherwise `RemoteSailView`, a read-only card plus the link, reads `SailsClient.publicReplay(id)` from
    `WW_SAILS_PROXY_BASE` (`https://wind.watch`). Unset, it falls back to `WWAPIBase`, then `wind.watch`.
  - A 404 or a failure goes back to the list with `Couldn't open that replay.` (`ios-link-replay-missing.png`).
  - With `WW_FIXTURE=1`, the id `7Q2K` reads the bundled sail, with no network.
- **S4**: while a naming sheet opened by a link is up, further links are ignored. A link that arrives during Welcome
  is held and applied when it closes.
- **`simctl openurl "windwatch://r/7Q2K"`** brings up iOS's own "Open in Wind Watch?" confirmation for a custom
  scheme, which can't be tapped headless. The same URL through `WW_OPEN_URL` lands on the replay. Universal links
  themselves need a signed build, a device and the deployed AASA (`HANDOFF-OTHER-MACHINE.md`).

## 9. Ship

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/20
Slice 2 PR: https://github.com/henryrose/wind-watch/pull/29
