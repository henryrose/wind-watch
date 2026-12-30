# Wind Watch — build progress

Maintained by the orchestrator loop only (`docs/LOOP_PROMPT.md`). Agents report; the orchestrator
verifies, commits, and edits this file. Plan: `docs/IMPLEMENTATION_PLAN.md`.

Status legend: `todo` · `in-progress` · `done` · `blocked` · `other-machine`

Last updated: 2026-10-25 (design rounds 4–5 and location naming implemented, build 1.0 (9); App Store readiness H1–H9 and review reply R1–R8 above)


## Tasks

_Workstream `W` rows are capability-loop slices (see `docs/capabilities/`). Statuses for them: `todo` → `in-progress` → `pr-open <url>` → `merged` → `deployed`; `blocked` with a note. One slice = one branch `cap/<slug>/<n>` = one PR._

| ID | Workstream | Task | Depends on | Status | Verification | Commit / notes |
|---|---|---|---|---|---|---|
| A1 | foundation | Repo hygiene: .gitignore, Local.xcconfig.example, CLAUDE.md skeleton, commit docs | — | done | `git status` clean | 9d4b3db |
| A2 | foundation | Toolchain: xcodegen, node PATH; confirm watchOS runtime | A1 | done | `xcodegen --version`; `simctl list runtimes` shows watchOS 27.0 | xcodegen 2.46.0, node 24.13.0, watchOS 27.0 runtime; c812af9 |
| A3 | foundation | Fixtures: Open-Meteo forecast + meta captures, payload-reference.json | A2 | done | python loads all three, 45 hours | c812af9; live forecast fixture has 43 non-null hours (16Z run), reference payload has 45 |
| B1 | server | Scaffold + transform.ts + tests | A3 | done | `cd server && pnpm test` |  6b8cfbf; 19 tests; live fixture → 713 B, 43 h |
| B2 | server | sun.ts civil twilight + tests | B1 | done | `pnpm test` |  268b412; 39 tests; payload 931 B with sun |
| B3 | server | summary.ts rules + tests | B2 | done | `pnpm test` |  59 tests; live payload 1,023 B raw |
| B4 | server | index.ts fetch + scheduled, ETag/304, custom path; wrangler dev curl sequence | B3 | done | `pnpm test`; curl 200 then 304 |  79 tests; local dev: cron bake → 200 (994 B, ETag) → 304; custom path cached |
| B5 | server | server/README.md deploy runbook | B4 | done | commands exist in package.json |  all six pnpm scripts exist; no `wrangler cron trigger` exists, README documents waiting or `dev --remote --test-scheduled` |
| C1 | core | Package.swift, Payload, Forecast, Beaufort, Compass, TrustState, derivations + tests | A3 | done | `cd apple/WindCore && swift test` |  (see commit C1); 43 tests, Swift Testing, tools 6.2 |
| C2 | core | Twilight stops + tests | C1 | done | `swift test` |  51 tests total |
| C3 | core | WindClient + AppGroupStore + tests | C2 | done | `swift test` |  e4beb88; 74 tests |
| C4 | core | TimelineBuilder + tests | C3 | done | `swift test` |  84 tests |
| C5 | core | Glyphs, Tokens, TrustLine, WindChart, MiniStrip, previews | C4 | done | `swift build && swift test` |  99 tests, zero warnings |
| D1 | apps | project.yml, xcconfig, entitlements, generated .xcodeproj, build script | A2, C5 | done | iOS sim build + watchOS generic build |  iOS + watchOS sim builds succeed (re-run by orchestrator); both apps launch in simulators with WW_FIXTURE=1 |
| D2 | apps | iPhone app: Main, Location settings, About; fixture/state env; screenshots | D1 | done | build + screenshots reviewed |  iOS build clean, 105 Swift tests; 11 screenshots reviewed (fresh/stale/old/offline/horizon/firstrun/updating dark, fresh light, location, about, AX reflow); shading direction pixel-verified |
| D3 | apps | watchOS app: Now, 12-h strip, Settings | D2 | done | watchOS sim build + screenshots reviewed |  watch + iOS builds clean, 111 Swift tests; 12 screenshots reviewed on 46 mm and 42 mm |
| D4 | apps | Complications: provider + 4 families + previews | D3 | done | watchOS sim build; complication on a face screenshotted |  both builds clean, 112 tests; 5 DEBUG-page screenshots reviewed (all families, frame rule, tinted); real-face rendering is other-machine |
| D5 | apps | Custom-location sync (WatchConnectivity) + watch toggle | D4 | done | both compiles + WindCore test |  116 tests, both builds clean; phone→watch context round trip proven on paired simulators (screenshot d5-watch-settings-synced) |
| E1 | web | Page in fixture mode: chart, table, states, light/dark; node tests; screenshots | A3 | done | `node --test`; screenshots reviewed |  18 node tests; 13 screenshots in docs/screenshots (web-*); 375 px verified via iframe (headless Chrome clamps window width to 500) |
| E2 | web | Live mode against wrangler dev; offline-with-cache | E1, B4 | done | manual curl/reload sequence |  22 tests; live + offline-cached screenshots in docs/screenshots |
| F1 | handoff | docs/HANDOFF-OTHER-MACHINE.md checklist | B5, D5, E2 | done | orchestrator review |  docs/HANDOFF-OTHER-MACHINE.md |
| F2 | handoff | CLAUDE.md complete, README.md | F1 | done | orchestrator review |  CLAUDE.md commands + layout, README.md |
| W-web-followup-1 | W capability | web-followup 1/2: header links to Text to Sail, card disclosure line, phone gate `Android.*Mobile`, strip copy, obfuscated contact on /text2sail/ | — | merged 2026-12-09 | `cd web && node --test`; screenshots home 1280/390, /text2sail/ 390; handoff acceptance 1, 6, 4 | brief: `docs/capabilities/web-followup.md` §6 slice 1; design `docs/design/web-followup/HANDOFF.md`; branch `cap/web-followup/1`; PR #7; notes under WF8 and dossier §6 |
| W-web-followup-2 | W capability | web-followup 2/2: one-row app card (desktop + phone), remove `compMiniHtml`/`next12` and their tests | W-web-followup-1 merged | merged 2026-12-09 | `cd web && node --test`; screenshots home 1280/900/899/390; handoff acceptance 8 | brief: dossier §6 slice 2; branch `cap/web-followup/2`; PR #8; notes under WF9 |
| W-replays-swift-1 | W capability | replays-swift 1/3: SailCardModel + compiling Sails package (move SailCard, extract the pure model, keep all nine tests) | — | merged 2026-12-12 (#9) | `swift test`; `./build.sh all`; still-1080.png vs reference render | brief: `docs/capabilities/replays-swift.md` §6 slice 1; branch `cap/replays-swift/1`; repo wind-watch. Code already compiled on main; slice = model split into `Sails/SailCardModel.swift` (Equatable, `segmentKt`), `SailCard` moved to `Sails/`, `SailTrack.load(fixture:)` + bundled fixture, three previews, tests `modelIsDeterministic`/`stillHasNoBoat`/`fixtureCopiesMatch` (WindCore 200), `docs/screenshots/replays-swift/still-1080.png` |
| W-replays-swift-2 | W capability | replays-swift 2/3: replay player, PNG/MP4 export via ImageRenderer, frame parity with the web (`export-frames.mjs`) | W-replays-swift-1 merged | merged 2026-12-12 (#11) | `swift test` (frameMatchesWebAtFiveTimes, pngHasNoExif); replay-1080.mp4 14 s < 2.5 MB | brief: `docs/capabilities/replays-swift.md` §6 slice 2; branch `cap/replays-swift/2`; repo wind-watch. `SailReplayPlayer` (tap / Reduce Motion steps), exporter `exportMP4(progress:)` 14.0 s 1.2 MB, `SailPNG` strips `eXIf`, `web/tools/export-frames.mjs` → `sail-7Q2K-{frames,raw}.json` (+ web drift test); `docs/screenshots/replays-swift/replay-1080.mp4` |
| W-replays-swift-3 | W capability | replays-swift 3/3: SailBuilder + GPX parser (port of build-sails.mjs; entities off, dock never kept) | W-replays-swift-2 merged | merged 2026-12-13 | `swift test` (builderReproducesFixtureStats, gpxRejectsEntityExpansion, twoFilesStitchIntoOneSession) | brief: `docs/capabilities/replays-swift.md` §6 slice 3; branch `cap/replays-swift/3`; repo wind-watch. Done: `SailBuilder` (`build(recording:)` = fromSailJS+publish, `build(gpx:)` = fromGPX+publish; exact parity with the web on both), `GPXParser` (DTD/entities refused, 20 MB / 200 000 trkpt caps), dock-only tracks refused; fixtures `sail-7Q2K.gpx` + `sail-7Q2K-gpx.json` from `export-frames.mjs`; `SailBuilderTests` (8) |
| W-nav-and-menu-1 | W capability | nav-and-menu 1/1: ⋯ menu sheet (Locations · Sail Replays · Text to Sail · Temperature · Forecast model · About), About reading-only, placeholders | — | merged 2026-12-12 (#10) | `swift test`; `./build.sh all`; screenshots menu medium/large/ax3, about; watch Settings follows a model flip | brief: `docs/capabilities/nav-and-menu.md` §6 slice 1; branch `cap/nav-and-menu/1`; repo wind-watch. ⋯ → `MenuSheet` (List, medium/large), `MenuRoute`/`MenuSubtitle`/`Copy` in WindCore (+6 tests), About reading only, `ComingSoonView` ×2, `WW_SCREEN=menu`, `WW_SHEET=menu-large`; screenshots `docs/screenshots/nav-and-menu/`; canvas renders + live watch flip not done (dossier §6 notes) |
| W-run-label-1 | W capability | run-label 1/1: iOS run-label popover; `runHint` shared through `fixtures/run-hints.json` | W-nav-and-menu-1 merged | merged 2026-12-12 (#12) | `cd web && node --test` (+4); `swift test` (runHintMatchesWebFixtures); screenshot ios-popover | brief: `docs/capabilities/run-label.md` §6 slice 1; branch `cap/run-label/1`; repo wind-watch. `Copy.runHint` + `fixtures/run-hints.json` (4 cases, read by web and Swift tests); `runHint(…, {subject})` (web keeps "this page"); `TrustLineView(runLabel:)` splits around the run (watch unchanged); `RunLabelPopover` (`WW_POPOVER=run`); web 97→101; screenshots `docs/screenshots/run-label/` |
| W-text-to-sail-subscribe-1 | W capability | text-to-sail-subscribe 1/1: Text to Sail screen — Text SAIL to Messages, disclosure, three steps, links; copy drift test vs web/text2sail | W-nav-and-menu-1 merged | merged 2026-12-12 (#13) | `swift test` (TextToSailCopyTests); `./build.sh all`; screenshots t2s, ax3, no-sms; button opens Messages | brief: `docs/capabilities/text-to-sail-subscribe.md` §6 slice 1; branch `cap/text-to-sail-subscribe/1`; repo wind-watch. `Copy.TextToSail` (web strings, `smsURL`), `TextToSailView` + `StepRow`, `tools/sync-t2s-copy.sh` + `text2sail-index.html` test copy, `TextToSailCopyTests` (5), `LSApplicationQueriesSchemes: [sms]`, `WW_NO_SMS` / `WW_SCROLL`; screenshots `docs/screenshots/text-to-sail-subscribe/` |
| W-t2s-endpoints-1 | W capability | t2s-endpoints 1/4: public next-sail and replays reads (nameless, 60 s cache headers, 120/min/IP) | — | merged 2026-12-12 (text2sail#9) | `pnpm check`; `curl -i localhost:3000/api/v1/public/next-sail` 204 → 200 after seeding | brief: `docs/capabilities/t2s-endpoints.md` §6 slice 1; branch `cap/t2s-endpoints/1`; repo text2sail. `src/api/public.ts` (next-sail 204/200, replays, replays/:id), `ratelimit.ts` 120/min/IP, `EmptyReplayStore`; 16 tests; live 204 → 200 via `/sim` |
| W-t2s-endpoints-2 | W capability | t2s-endpoints 2/4: Worker proxies text2sail public reads with KV 60 s cache and stale-if-error (`/v1/sails/next`, `/v1/replays`, `/v1/replays/<id>`) | W-t2s-endpoints-1 merged | merged 2026-12-12 (#14) | `cd server && pnpm test && pnpm typecheck`; local `curl -i localhost:8787/v1/sails/next` | brief: `docs/capabilities/t2s-endpoints.md` §6 slice 2; branch `cap/t2s-endpoints/2`; repo wind-watch. `server/src/t2s.ts` (`proxyTarget`, `serveProxied`, `rewriteMedia`), routes in `index.ts`, `wrangler.toml` `routes` + `[vars] T2S_ORIGIN`, usage kind `t2s`, `.dev.vars.example`, README / DESIGN §4.2c / HANDOFF; `test/t2s.test.ts` (14); server 133→147 |
| W-t2s-endpoints-3 | W capability | t2s-endpoints 3/4: web replays pages read the proxy, fall back to static sails.json; `_worker.js` dynamic `/r/<id>` | W-t2s-endpoints-2 merged | merged 2026-12-13 | `cd web && node --test`; `node tools/build-site.mjs --check`; screenshots replays-static-1280, r-dynamic-1280 | brief: `docs/capabilities/t2s-endpoints.md` §6 slice 3; branch `cap/t2s-endpoints/3`; repo wind-watch. Done: `lib/sails-source.js` (proxy first, static fallback, list = API ∪ static), `config.js` `sailsBase`, `replays.js`/`replay-page.js` on it; `lib/pages-template.js` (moved; absolute/null media); `_worker.js/{index,routes}.js` (static by `sails/<id>/sail.json`, dynamic `/r/<id>` and `/replays/`, 60 s); deploy step `tools/worker-dist.mjs` (wrangler can't bundle `../lib/`), `version-assets` skips `_worker.js/`; tests `sails-source.test.js` (11), `worker.test.js` (8); screenshots `docs/screenshots/t2s-endpoints/` |
| W-t2s-endpoints-4 | W capability | t2s-endpoints 4/4: fixtures `fixtures/t2s/*`, local-test-day script entries, HANDOFF route note | W-t2s-endpoints-3 merged | merged 2026-12-13 (#19) | all suites green | brief: `docs/capabilities/t2s-endpoints.md` §6 slice 4; branch `cap/t2s-endpoints/4`; repo wind-watch. Done: `fixtures/t2s/{next-sail,replays-list,replay-7Q2K}.json` generated by `web/tools/t2s-fixtures.mjs` (`--check` in `web/test/t2s-fixtures.test.js`); server proxy tests + web tests read them; `web/tools/local-test-day.sh` stub; HANDOFF Pages-worker → proxy check (`SAILS_API` fallback); README / fixtures README / CLAUDE.md |
| W-text-to-sail-upcoming-1 | W capability | text-to-sail-upcoming 1/2: next-sail line on the home card and /text2sail/; nudge threshold 2 h; shared fixtures | W-t2s-endpoints-4 merged | merged 2026-12-13 (#22) | `cd web && node --test`; screenshots web-home-next-sail-1280, web-t2s-next-sail-390, web-home-nudge-2h | brief: `docs/capabilities/text-to-sail-upcoming.md` §6 slice 1; branch `cap/text-to-sail-upcoming/1`; repo wind-watch. Done: `lib/next-sail.js` (`formatNextSail` in the viewer's zone, ETag fetch of `/v1/sails/next`, 204/errors hide), `#next-sail` on the home card and `/text2sail/` (`text2sail/next-sail.js`), `sailableWindow` minHours 2 + the `· … · see who's going →` form, shared `fixtures/next-sail-lines.json` + `fixtures/sailable-cases.json`, `?next=none`, `?state=fresh` holds with `?now=`; `test/next-sail.test.js` (10); screenshots `docs/screenshots/text-to-sail-upcoming/`; body is `when`, not `startsAt` (dossier slice-1 notes) |
| W-text-to-sail-upcoming-2 | W capability | text-to-sail-upcoming 2/2: iOS sailable nudge, next-sail block, menu subtitle (shared thresholds and copy) | W-text-to-sail-upcoming-1, W-text-to-sail-subscribe-1 merged | merged 2026-12-14 | `swift test` (SailableWindowTests, NextSailTests); `./build.sh all`; screenshots ios-nudge, ios-t2s-next-sail/full/none | brief: `docs/capabilities/text-to-sail-upcoming.md` §6 slice 2; branch `cap/text-to-sail-upcoming/2`; repo wind-watch. NextSail + NextSailStore (10 min ETag cache) + SailableWindow (web port, shared fixtures) in WindCore; NudgeRow, NextSailBlock, menu subtitle on iOS; WW_NEXT_SAIL / WW_NUDGE |
| W-replays-ios-1 | W capability | replays-ios 1/3: SailStore, Main row under the Hourly table, Sail Replays list and empty state, Inter bundled | W-replays-swift-1, W-nav-and-menu-1 merged | merged 2026-12-12 (#15) | `swift test` (SailStoreTests); `./build.sh all`; screenshots main-row, main-row-empty, list, list-ax3, empty | brief: `docs/capabilities/replays-ios.md` §6 slice 1; branch `cap/replays-ios/1`; repo wind-watch. `SailStore` (actor, App Group `sails/`), `SailLibrary`, `SailText`, `SailFixtures`, `SailThumbnail`; `SailsRow` under the Hourly table, `SailsListView` (by month, greyed Import GPX…, storage line), `SailsEmptyView`; menu Sail Replays native (placeholder removed); Inter ×5 + OFL in `apple/Shared/Fonts/` (`UIAppFonts`); `SailStoreTests` (6) + `SailFixturesTests`; screenshots `docs/screenshots/replays-ios/` |
| W-replays-ios-2 | W capability | replays-ios 2/3: replay detail — card, replay, Share (PNG/MP4), boat & sail number, delete | W-replays-ios-1, W-replays-swift-2 merged | merged 2026-12-13 (#18) | `swift test` (shareItemsAreOnlyPngAndMp4); screenshots detail, detail-replaying, edit-sheet, delete-dialog | brief: `docs/capabilities/replays-ios.md` §6 slice 2; branch `cap/replays-ios/2`; repo wind-watch. Done: `SailDetailView` (card + player, Share = PNG now + MP4 behind a cancellable ring → system sheet, `Boat & sail number` → `SailEditSheet`, ⋯ → `Delete sail…` alert), `SailShare` (PNG/MP4 only, temp cleanup), exporter cancellation, `SailRoute.detail`, `NSPhotoLibraryAddUsageDescription`, refresh/seed race fixed; tests `SailShareTests` (4) + `SailLibrarySeedTests`; screenshots detail, detail-replaying, edit-sheet, delete-dialog, share-making, share-sheet |
| W-replays-ios-3 | W capability | replays-ios 3/3: GPX import (multi-file stitch), storage footer, `windwatch://replays/<id>` route | W-replays-ios-2, W-replays-swift-3 merged | merged 2026-12-13 (#23) | `swift test` (importDedupesSameFile, deepLinkRoutesToDetail); screenshots import-preview, import-error, list-footer | brief: `docs/capabilities/replays-ios.md` §6 slice 3; branch `cap/replays-ios/3`; repo wind-watch. Done: `SailImport` (WindCore: parse + stitch + venue within 5 nm + §3 error strings, `SailLink` for `windwatch://replays/<id>`), `GPXImportSheet` (Files picker, off-main build, preview, Venue/Boat/Sail number, duplicate notice) from `+` / sync row / empty state, `MainView.onOpenURL`, `windwatch` URL scheme registered, `WW_SCREEN=import` / `WW_IMPORT=error`; `SailImportTests` (8); screenshots import-preview, import-error, list-footer; HANDOFF §6 row 12 (AirDrop the GPX files) |
| W-replays-share-1 | W capability | replays-share 1/5: SMS-code sign-in, bearer tokens, /me (reuse the SMS Person, no subscription) | W-t2s-endpoints-1 merged | merged 2026-12-13 | `pnpm check` (`test/auth.test.ts`); `/sim` shows the last code | brief: `docs/capabilities/replays-share.md` §6 slice 1; branch `cap/replays-share/1`; repo text2sail. Done: migration `0001_replays_auth`, `AuthService` (`App.auth`), `/api/v1/auth/*` + `/api/v1/me` with `requireBearer`, log redaction, `/sim` App sign-in panel; an app-only Person's first SMS runs the normal signup; `test/auth.test.ts` (25), `pnpm check` 190 passed |
| W-replays-share-2 | W capability | replays-share 2/5: replay upload, list, unshare; files on the volume; public media routes; DbReplayStore | W-replays-share-1 merged | merged 2026-12-13 (text2sail #11) | `pnpm check` (`test/replays.test.ts`: 201/200 same clientId/404/204/429/400/413) | brief: `docs/capabilities/replays-share.md` §6 slice 2; branch `cap/replays-share/2`; repo text2sail. Done (text2sail): `POST/GET /api/v1/replays`, `DELETE /api/v1/replays/:id`, `DbReplayStore` as `App.replays`, files under `REPLAYS_DIR`, public media routes (404 until slice 3), purge call, `DELETE /me` removes replays, vendored `sailcard.js`; the upload is the full recording and the server hides ends once (dossier slice-2 notes); `test/replays.test.ts` (19) |
| W-replays-share-3 | W capability | replays-share 3/5: server renderer (resvg still, ffmpeg MP4), shore job, caps and retention, Docker | W-replays-share-2 merged | merged 2026-12-13 (text2sail #13) | `pnpm check`; still.png by eye vs Sail-Card.png; `docs/replays/still-7Q2K-server.png` committed | brief: `docs/capabilities/replays-share.md` §6 slice 3; branch `cap/replays-share/3`; repo text2sail. 2026-12-13: `pnpm check` 227 pass (render.test.ts 18). The still is rendered in the upload request, the shore and MP4 by jobs; the shore port matches the static 7Q2K bake; MP4 ~14 s locally; resvg tspan-space workaround (`forResvg`); new config `REPLAY_FPS`, `REPLAY_SHORE` |
| W-replays-share-4 | W capability | replays-share 4/5: Worker media proxy + purge hook; web provenance source word | W-replays-share-3, W-t2s-endpoints-4 merged | merged 2026-12-14 | `cd server && pnpm test && pnpm typecheck`; `cd web && node --test` | brief: `docs/capabilities/replays-share.md` §6 slice 4; branch `cap/replays-share/4`; repo wind-watch. Worker media proxy (Cache API, Range uncached) + POST /v1/internal/purge (PURGE_SECRET); provenance source word; text2sail detail lacks `source` (dossier slice 4 notes) |
| W-replays-share-5 | W capability | replays-share 5/5: iOS SailsClient, keychain account, Sign in to get a link (link row on the replay detail) | W-replays-share-4, W-replays-ios-2 merged | merged 2026-12-14 (#28) | `swift test` (SailsClientTests); `./build.sh all`; screenshots ios-signin-phone/code/name, ios-link-row, ios-unshare | brief: `docs/capabilities/replays-share.md` §6 slice 5; branch `cap/replays-share/5`; repo wind-watch. Done 14 Dec: SailsClient + KeychainToken + SailsAccount (WindCore), SignInSheet, link row, menu account row; 15 SailsClientTests; 8 screenshots; upload sends the trimmed track (12c open) |
| W-app-awareness-1 | W capability | app-awareness 1/2: AASA generated at deploy, validated Smart Banner app-argument, Open in app as universal link | W-t2s-endpoints-3 merged | merged 2026-12-13 (#20) | `cd web && node --test`; `node tools/build-aasa.mjs ABCDE12345 com.acme /tmp/d`; screenshots r-7Q2K-390, r-7Q2K-1280 | brief: `docs/capabilities/app-awareness.md` §6 slice 1; branch `cap/app-awareness/1`; repo wind-watch. Done: AASA template + `tools/build-aasa.mjs` (deploy-time, refuses placeholders), `_headers`, `/l/* / 302`, `appArgument()` (allow-listed path, no query) set by `app.js`, `/replays/` argument → home, `Open in app →` = `https://wind.watch/r/<id>` hidden off Apple, `deploy.sh` generates the AASA; `test/app-links.test.js` (6); screenshots `docs/screenshots/app-awareness/` |
| W-app-awareness-2 | W capability | app-awareness 2/2: associated domain, AppLink parser and router (home, location, replay) | W-app-awareness-1, W-replays-share-5 merged | merged 2026-12-14 (#29) | `swift test` (AppLinkTests ≥ 20 cases); `./build.sh all`; `xcrun simctl openurl … "windwatch://r/7Q2K"` | brief: `docs/capabilities/app-awareness.md` §6 slice 2; branch `cap/app-awareness/2`; repo wind-watch. Done 14 Dec: AppLink parser (55-case table), AppLinkRouter, RemoteSailView, associated domain, WW_OPEN_URL; 5 screenshots |
| W-replays-record-1 | W capability | replays-record 1/3: raw recording format (NDJSON), live stats, store import, HealthKit entitlements + usage strings + App Review note | W-replays-ios-1, W-replays-swift-3 merged | merged 2026-12-13 (#21) | `swift test` (SailRecordingTests); `./build.sh all`; `docs/design/replays-record/` renders committed | brief: `docs/capabilities/replays-record.md` §6 slice 1; branch `cap/replays-record/1`; repo wind-watch. Done: `SailRecording` (NDJSON writer/reader, truncated line skipped), `RecordingStats` (distance hacc ≤ 30, 3-fix median top, streamed turns = `estimateTurns`, tacks/gybes with wind, `stillSince`), `SailStore.insert(fromRecording:)` (raw file deleted, dedupe by recording id) + `sync.json`, `SailFixtures.rawRecording7Q2K`; HealthKit entitlement + strings on iOS and watch, `workout-processing`; `docs/design/replays-record/HANDOFF.md`; `SailRecordingTests` (16) |
| W-replays-record-2 | W capability | replays-record 2/3: the watch Record page — start, live readout, hold to stop, auto-pause prompt, saved, recovery | W-replays-record-1 merged | merged 2026-12-13 (#24) | `swift test` (holdToStopCancelsOnEarlyRelease, promptFiresOnceAtTenMinutes); `./build.sh watch`; screenshots watch-idle/recording/paused/saved/synced/denied | brief: `docs/capabilities/replays-record.md` §6 slice 2; branch `cap/replays-record/2`; repo wind-watch 2026-12-13: `RecordModel` (WindCore, 8 tests) + `RecordEngine` (`SailRecorder` HealthKit/CoreLocation, `FixtureRecordEngine`); Record page at index 0 (strip still default); `.saved`/`last.json` markers, recovery ≤ 7 d; Health gets time only (no sailing distance type); screenshots `docs/screenshots/replays-record/watch-*.png` |
| W-replays-record-3 | W capability | replays-record 3/3: watch → iPhone sync over WatchConnectivity (PhoneWatchSession, SyncSender/Receiver), sync rows | W-replays-record-2 merged | merged 2026-12-14 | `swift test`; `./build.sh all`; device: a recorded sail appears in Sail Replays within a minute | brief: `docs/capabilities/replays-record.md` §6 slice 3; branch `cap/replays-record/3`; repo wind-watch. WatchSync (routing, SyncSender, SyncReceiver, rows) in WindCore; LocationSync → PhoneWatchSession; list sync rows, WW_SYNC |
| W-local-test-day-1 | W capability | local-test-day 1/2: `tools/local-test-day.sh` in wind-watch — runs all suites, serves web with fixtures, boots iPhone 18 Pro + Series 12 simulators and opens every new screen in sequence (`WW_SCREEN`, `WW_PAGE`, `WW_SAILS`, `WW_NEXT_SAIL`, `WW_STATE`), prints the checklist from every dossier's "Local test day" section | all wind-watch W rows above merged | pr-open https://github.com/henryrose/wind-watch/pull/30 | `tools/local-test-day.sh` exits 0; checklist printed | brief: `docs/capabilities/SIGNOFF-2026-12-12.md` "Local test day" + each dossier's section; branch `cap/local-test-day/1`; repo wind-watch. Done 14 Dec: `tools/local-test-day.sh` (suites, unsigned sim builds, 26 iPhone + 10 watch fixture screens screenshotted to git-ignored `.local-test-day/`, `--pause` to step through by hand, every dossier's "Local test day" + a device list for app-awareness/replays-share; `--serve` hands to `web/tools/local-test-day.sh --serve-only`). Full run 7 min, exit 0. Sims are launched one screen at a time, not paired: the watch↔phone sync stays a device check |
| W-local-test-day-2 | W capability | local-test-day 2/2: `tools/local-test-day.sh` in text2sail — `pnpm check`, `pnpm dev` with `/sim` seeded (subscribers, an active outing 2 days out, one uploaded replay), prints the public endpoints and sign-in code panel | W-replays-share-3 merged | merged 2026-12-14 | script exits 0; `curl` of the three public routes shown | brief: `docs/capabilities/t2s-endpoints.md` and `replays-share.md` "Local test day"; branch `cap/local-test-day/2`; repo text2sail. Script + `POST /sim/api/seed-demo` (subscribers, outing 48 h out with 2 spots open, 7Q2K shared by Henry); `--no-check --no-serve --port` |
| W-fix-watch-sync | W fix | Watch → iPhone sync lost short sails silently (found on device with 1.2 (17)): the watch deleted its copy and showed `On your iPhone` when the file transfer finished, the phone then rejected a recording that never left 100 m of the start (`SailBuilder.BuildError.neverLeftTheDock`) and dropped it, and the empty list hid the sync row | replays-record 3 merged | pr-open https://github.com/henryrose/wind-watch/pull/34 | `swift test` 302 (new `receiverRejectsARecordingThatNeverLeftTheDockWithTheReason`, sender acks); `./build.sh all`; device: a short test sail shows `Too short for a replay` on both, a real sail lands and only then reads `On your iPhone` | branch `fix/watch-sync`. Phone acks each recording with `transferUserInfo` (saved / rejected + reason); the watch deletes only on the ack (`.sent` holds a resend off 5 min, then resends; phone dedupes); rejected reason on the watch Saved screen and the phone row (`WW_SYNC=rejected`, `WW_STATE=rejected`); sync row shown over the empty list; opening Sail Replays asks the watch to send; screenshots `docs/screenshots/fix-watch-sync/` |
| LATER-1 | web | Replace the personal Gmail on `web/text2sail/terms.html` and `web/text2sail/privacy.html` with the site's Contact address (`CONTACT` in `lib/pages.js`), kept visible | Henry confirms that inbox is read, and which support contact the toll-free SMS registration lists (the two should match) | later | `cd web && node --test`; no Gmail under `web/` | deferred by Henry 2026-12-09; from web-followup S4; not for the loop until set to `todo` under `W` |

## Design package reconciliation (docs/design, 2026-10-21 evening)

Henry dropped the Claude Design package into `docs/design/` (README → DESIGN-HANDOFF → renders,
artboards, `chart_reference.py`). `docs/design/GAP-ANALYSIS.md` records the render-vs-build audit
made before any change (removed by the round-two package; it is in git history at `da65590`).
The old `docs/WINDWATCH-DESIGN-HANDOFF.md` was a strict subset and is gone.

| ID | Screen(s) | Task | Status | Verification | Notes |
|---|---|---|---|---|---|
| G1 | Chart spec | Port `chart_reference.py::svg()` into one `WindChart` (Canvas) over a pure `ChartGeometry`; styles phonePortrait / phoneLandscape / phoneClamped / watchStrip / mini; selection; 12-hour labels; day band | done | `cd apple/WindCore && swift test` (122; `ChartReferenceTests` compare bars, gust vertices, caps, sun dots, grid, now/edge rules, stops, arrows, ticks, day dividers with `reference/charts/*.svg`) | Swift Charts dropped; MiniStrip is now `WindChart(.next6, .mini)` |
| G2 | iPhone main, scrub, landscape, trust states, AX table, location, about | Header 22 + card gear; readout 60 with scrub plate; full-bleed chart card with title + hint; summary under the chart; table `W` / `B`; landscape view; AX reflow; Location/About to the artboards | done | iOS build; `docs/screenshots/d6-iphone-*.png` reviewed against `Phone-*.png` | `WW_SCRUB`, `WW_LANDSCAPE` DEBUG env; landscape orientations enabled in Info.plist |
| G3 | Watch Now, strip, settings; rectangular dash | Hero 84, artboard rhythm, `ViewThatFits` summary (3 → 2 → 1 lines), first-run copy split, two-line settings labels + blue check, 42 mm metrics preset, 40×5 dash | done | watch + iOS builds, 122 package tests; `d6-watch-now-{fresh,stale,offline,firstrun,updating}.png`, `-42` variants, `d6-watch-strip-{fresh,short}.png`, `d6-watch-settings-fresh.png`, `d6-watch-complications-rectangular*.png` reviewed against `Watch-*.png` / `Comp-Rectangular.png` | orchestrator rebuilt and reviewed the screenshots |
| G5 | All | Acceptance checklist §11 walked line by line | done | "Acceptance checklist" below: 14 pass, item 11 pass/held (Smart Stack) | |
| G6 | Round two (§6.4d) | Fixed 96 pt readout plate on iPhone (`Now · Wed 9:25am` label, same structure while scrubbing, ring only), edge-to-edge 402 pt chart, collapsible hourly table (`@AppStorage("hourlyTableExpanded")`, 52/60 pt row), footer attribution; landscape 48 pt header with the now label, plot = screen − 40 (834); watch strip is the launch page with the compact hero line; web `<details>` table remembered in `localStorage`; first day label at x + 4 and never hidden | done | 123 package tests (`phonebig`/`phonesel`/`land` re-copied at 402/834 and day-label x checked), 38 web tests (`webhover.svg` regenerated from the round-two script: only `Wed` moved 5 → 4); `d7-iphone-*`, `d7-watch-*`, `web-d7-*` reviewed against the round-two renders | readout top row shares label + peak text (artboard's third column overflows 354 pt; the render clips it); 42 mm strip plot 74 pt |
| G7 | Brand (§10a) | "Wake" app icon from `reference/brand_icon.py` (full/small/tiny tiers, Icon Composer layers, round watch icon), wordmark lockups on iPhone main eyebrow / About / web header, favicon + apple-touch-icon, footers "Wind Watch · weather data by Open-Meteo.com", watch Settings footer; About and Watch-Settings artboards revised | done | deploy Mac | 2026-10-22. `apple/scripts/render_icons.swift` renders every PNG from the brand_icon.py geometry (square, no alpha; iPhone 20 pt tiny, 29/40 pt small, 60 pt + 1024 full; watch 1024 full, clipped by watchOS; web favicon 16/32 tiny, apple-touch 180 full). `WindCore/UI/Brand.swift`: `BrandMark` (tier by size, round option), `Wordmark`, `BrandLockup`. iPhone eyebrow 17/15 portrait only, About lockup 30/26 + version, watch Settings footer (round mark 12 + "Wind Watch <ver>" Rounded Bold 11, artboard at 2×), web lockup row 28/26 (24/22 under 600 px, tagline shortens to "HRRR wind"), title "Wind Watch — <location>". Not done: Icon Composer `.icon` layers (tinted/glass); flat PNGs ship instead. Version text reads CFBundleShortVersionString (0.1.0 until MARKETING_VERSION becomes 1.0). |
| H1 | 26 Oct handoff (`docs/design/handoff-2026-10-26/`) | 1 rectangular complication: 12-hour strip, 11 pt trust text, `ViewThatFits` fallbacks, grow-only y domain per run (`stripDomains`, `StripScale`), past-horizon card · 2 locations: up to 12, all equal, permanent Edit, naming sheet, watch list, migration from default + custom · 3 readout fix-ups · 4 NBM after the HRRR horizon (Worker `extended`, §4.2a) with a 48 h / 7 d range on iPhone, landscape and web · 5 sky band · 6 temperature (scrub readout, table, °F/°C on About and web footer) · 7 sunrise filled / sunset ring | done | 171 package tests, 117 server, 55 web; iOS + watch builds; local Worker baked live NBM (41 blocks, `from` = HRRR horizon); screenshots reviewed against every 26 Oct render | 2026-10-26. Not built: Smart Stack variant, "HRRR missing, NBM present" (payload still needs ≥ 1 HRRR hour). 7 d ends at the last NBM block (never padded); NBM table header uses the first block's start (`Fri 6am`). Worker not deployed yet (deploy Mac); clients show `NBM unavailable` until it is. |
| G4 | Web desktop + phone | Port `svg()` to JS (`webhover` / `webphone` geometry), hover tooltip + keyboard, legend, table, header/footer, phone layout | done | `cd web && node --test` (37; `chart.test.js` vs `webhover.svg` / `webphone48.svg`); `web-d6-desktop-{dark,light,hover}.png`, `web-d6-phone-dark.png` reviewed against `Web-Desktop.png` / `Web-Phone.png` | orchestrator re-ran tests and reviewed all four screenshots |

## App Store submission readiness (evaluated 2026-10-23, deploy Mac)

Verified on this Mac: 134 WindCore tests pass, iOS and watch simulator builds clean with zero
warnings, Worker live (200 + ETag, bake a few minutes old), TestFlight builds 0.1.0 (1)–(6)
uploaded 2026-10-22/23 from the archive → export-upload flow in docs/HANDOFF-OTHER-MACHINE.md §7.

Already in place, no task: bundle ids and the App Group come from xcconfig; app icons at every
iPhone size plus 1024 marketing, watch 1024, none with alpha; `ITSAppUsesNonExemptEncryption = NO`
in all three Info.plists; four privacy manifests (app, watch, complications, WindCore) that match
`web/privacy.html` and `server/src/usage.ts` (Product Interaction + Coarse Location, not linked,
no tracking, UserDefaults reasons CA92.1/1C8F.1); no `NSLocation*UsageDescription` needed (place
search is `MKLocalSearch` + `CLGeocoder`, no `CLLocationManager`); DEBUG-only surfaces gated
(`ComplicationsDebugView`, `WW_SAVE_CUSTOM`, `WW_CANDIDATE`; the `WW_*` env reads in release
code are inert outside a debugger); Open-Meteo CC BY 4.0 attribution, privacy link and contact
address on About; iOS 18 / watchOS 11 targets with `#available(iOS 26)` guards around the new
MapKit APIs; landscape, Dynamic Type/AX reflow and VoiceOver walked in §11 above; watch app
runs independently (`WKRunsIndependentlyOfCompanionApp`). Review-risk read: low. Guideline 4.2
(minimum functionality) is covered by the chart, scrub, table, custom HRRR locations, watch app
and four complication families; no sign-in, no demo account, no background modes.

| ID | Task | Status | Verification | Notes |
|---|---|---|---|---|
| H1 | Version for release: `MARKETING_VERSION` 0.1.0 → 1.0 and `CURRENT_PROJECT_VERSION` 6 → 7 in `apple/project.yml`; `./build.sh gen`; revert the `Local.xcconfig` file ref gen adds to `project.pbxproj` on this Mac | done | 2026-10-23: project.yml and pbxproj at 1.0 (7); About screen and watch Settings footer read 1.0 in the simulator (`docs/appstore/iphone-69-05-about.png`, `watch-46-03-settings.png`) | the usage labels (`X-WW-Client`) change to `ios/1.0+7` etc.; `pnpm usage` groups by version |
| H2 | Device test matrix, HANDOFF §6 rows 1–10, on the paired iPhone + watch from the TestFlight build, including the iOS 18 first-launch Welcome fix (e4b8467) | todo | tick the rows in "Needs the other machine" below with the date and build | the simulator cannot prove rows 3–6 (real face, cellular, hour rollover, 90 min / 6 h flips); none is ticked yet |
| H3 | App Store screenshots. iPhone: a 6.9" set (1320 × 2868; iPhone 18 Pro Max simulator — the `d7-iphone-*` set is 1206 × 2622, the optional 6.3" slot) of main, scrub, table open, location, about, dark scheme, `WW_FIXTURE=1` so the numbers are stable. Apple Watch: 416 × 496 (Series 12/11/10 46 mm; the Series 12 simulator already produces this size, `d7-watch-*.png`) of strip, now, settings, plus a face carrying the rectangular + circular complications captured on the real watch (unsigned simulators get no shared App Group, see "Needs the other machine") | in-progress | simulator sets done 2026-10-23 in `docs/appstore/`: `iphone-69-01-main`, `02-scrub`, `03-table`, `04-location`, `05-about` (1320 × 2868, iPhone 18 Pro Max, dark, 9:41 status bar) and `watch-46-01-strip`, `02-now`, `03-settings` (416 × 496, Series 12 46 mm); all PNG, alpha stripped. Left for Henry: a watch face carrying the rectangular + circular complications, captured on the real watch | `xcrun simctl status_bar <udid> override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3` before iPhone captures; ASC accepts up to 10 per slot, 3–5 is plenty 2026-10-23 later: ASC's required iPhone slot is "Dynamic Island (medium display)" = 1179×2556 or 1206×2622; the 1320×2868 set belongs in the optional "large display" slot (uploading it there was refused as "File dimensions are invalid"). Added `iphone-63-01…05.png` (1206×2622, iPhone 18 Pro simulator) for the required slot. |
| H4 | App Store Connect listing: confirm the public name ("Wind Watch Sailing" on the record; bundle display name is "Wind Watch"), subtitle, promotional text, description, keywords, support URL (`https://windwatch.wilder-roses.com`), privacy policy URL (`…/privacy.html`), category Weather, copyright, age-rating questionnaire (the 2025 questionnaire is mandatory for new submissions), App Privacy answers published (Product Interaction + Coarse Location, not linked, no tracking, matches the manifests), price Free, availability, watchOS app information with the watch screenshots | todo | every ASC section shows no red "missing" marker; Version 1.0 ready to submit | keep the description honest about the single default bay and custom HRRR points (CONUS only) so 2.3 metadata accuracy is not a question |
| H5 | App Review notes on the version page: default location is Port Townsend Bay, any HRRR point selectable; where custom locations live (Location screen, search or long-press, refused outside HRRR coverage with the reason shown); the watch app works standalone and the four complication families are added from the face editor under "Wind"; no account or login; the server is public, so no demo credentials; contact `windwatch@wilder-roses.com` | todo | notes saved on the version | reviewers test iPhone-only apps on iPad too; nothing to do, the layout is portrait-safe at iPhone widths |
| H6 | Decision: public listing or unlisted (DESIGN §9 says unlisted). Unlisted needs Apple's request form after the build is submittable, is meant for "limited audiences", and a personal app may be turned down, which falls back to a public listing anyway | done (public) | decision row in the log | default if silent: submit as a public app with manual release, decide at release time; nothing in the build differs between the two |
| H7 | Pre-archive gate: `git status` clean (commit or `git checkout` the two regenerated `.xcscheme` files currently modified), `cd apple && ./build.sh all`, `cd server && pnpm test && pnpm typecheck`, `curl -i …/v1/wind` → 200 + ETag; archive Release, generic iOS device, `-allowProvisioningUpdates`; upload build 7; install it from TestFlight and check the watch app and all four complications before submitting that same build | in-progress (gate passed 2026-10-23: 134 package tests, iOS + watch builds clean with zero warnings, 89 server tests + typecheck, Worker 200 + ETag, tree committed; archive, upload and the TestFlight check are Henry's) | build 7 processed in ASC, TestFlight install run through HANDOFF §6 rows 1–3 | re-login `wrangler` is not needed for an Apple upload; ASC upload needs Xcode's Apple ID session | 2026-10-23 20:55: build 1.0 (7) archived (Release, generic iOS, 4 Swift 6 actor-isolation warnings in `MainView.swift:145` haptics, harmless) and uploaded via `xcodebuild -exportArchive` with method app-store-connect / destination upload; "Upload succeeded". Remaining: TestFlight install check, then attach build 7 to version 1.0 in ASC. |
| H8 | Polish before 1.0, no review impact: the complication gallery description reads "for Port Townsend Bay" whatever location is active (`WindWatchComplications.swift`, `.description`) → location-neutral wording; consider a one-line "Forecast guidance, not a substitute for marine warnings" on About (not required by Apple; honest for a sailing app) | done / open | description now "Sustained wind, gusts and direction, hour by hour" (2026-10-23); the About line is Henry's call and not added | both are one-line edits; do them before H7 so they ship in build 7 | About disclaimer line: no answer from Henry before the build 7 upload, so not in 1.0; candidate for 1.0.1. |
| H9 | After approval: link the App Store page from the web footer and README; stop the 90-day TestFlight cycle; record the route taken in DESIGN §9 | later | | |

### App Review rejection, 2026-10-24 (1.0 build 7): information requested

Apple asked for six things, replied in Resolution Center **and** copied into App Review
Information → Notes. Draft text for items 2–6: `docs/appstore/review-reply.md`.

| ID | Task | Owner | Status | Notes |
|---|---|---|---|---|
| R1 | Screen recording on a physical iPhone on the latest iOS (and watch on latest watchOS): start from launch; first-launch chooser, chart + scrub, hourly table, Location search/pin + Save, About, then watch app pages and a face with the complications. No account/UGC/paid flows exist; the reply says so | Henry | todo | Control Center → Screen Recording; delete and reinstall from TestFlight first so the Welcome chooser shows; the watch cannot screen-record, so film it with another phone and attach that clip too; keep under ~2 min, trim in Photos |
| R2 | Purpose and target audience | Claude | drafted | review-reply.md §2 |
| R3 | Setup instructions, no credentials | Claude | drafted | review-reply.md §3 |
| R4 | External services list | Claude | drafted | review-reply.md §4: own Worker, Open-Meteo, Apple MapKit |
| R5 | Regional differences | Claude | drafted | review-reply.md §5: same everywhere; HRRR coverage limits custom points |
| R6 | Regulated industry / third-party material | Claude | drafted | review-reply.md §6: not applicable; CC BY 4.0 attribution |
| R7 | Henry reviews the draft, edits anything wrong, pastes §1–6 into the Resolution Center reply with the video attached, and into App Review Information → Notes; save | Henry | todo | the reply alone is not enough; Apple asked for both |
| R8 | Resubmit (no new build needed unless the reply prompts one) | Henry | todo | |

## Design package rounds 4–5 (docs/design/CHANGES.md, 2026-10-25)

Pulled `893d30f` from GitHub. The server and the payload are untouched: every change is in the
clients, so builds ≤ 7 in the field keep working against the same `/v1/wind` and `?lat&lon`.

| ID | Change (CHANGES.md) | Status | Verification | Notes |
|---|---|---|---|---|
| R4a | Rectangular complication: one numbers row (`15 · G25 · ▸ from W · as of 23:30`, no `kn`, trust text Medium 11 never smaller), full-width 12-hour strip below (§6.3, §7.1) | done | `ComplicationStripTests` (12 slots, 14 pt slot at 168 pt, no labels/grid/arrows); DEBUG page at 46 mm and `WW_RECT=42` reviewed against `Comp-Rectangular.png` | `ViewThatFits` order: drop `from W` → drop `G` → 20 pt number. Old reads `Wed 09:00` (no "as of"). Past horizon: dash + `No forecast` + `15Z Wed`, dashed box `Open app to refresh`. New `ComplicationStrip` + `ChartWindow.complication12` + `ChartStyle.complicationStrip`; the 6-hour `MiniStrip` is kept for its reference tests but no longer shipped. Smart Stack still held |
| R4b | Locations: up to 12 equal rows, Port Townsend Bay seeded as row 1 but deletable/renamable/reorderable, last row can't be deleted, selected row drives every surface (§8.3) | done | `SavedLocationTests` (fresh install, round trip, build-7 migration, list rules, context incl. legacy keys), `ForecastSessionSyncTests` (fallback to row 1, last row stays, stops at 12); screenshots of 5 and 12 rows | Stored as `locations` + `selectedLocationID` in the App Group; the old `customLocation`/`useCustom` keys are migrated on load and still written (defaults and WatchConnectivity context) so a build-7 watch app follows a build-8 phone. The Port Townsend Bay point (whatever its name) still fetches the baked `/v1/wind`; every other row `?lat&lon`. Rename via the row's context menu; new points get a name field + Add |
| R4c | Watch Settings: the same list, Crown-scrolled; `first in list` / `set on iPhone` | done | watch screenshot with three rows | a wrist tap selects locally; the phone's next context wins (unchanged rule) |
| R5a | Locations: permanent Edit button, swipe still works, full list opens in Edit mode with a `List full (12)` banner, map long-press shows `List full — delete a location first` | done | `loc12` screenshot | standard `List` edit mode puts the minus on the left (the render draws it right) |
| R5b | Scrub readout: degrees back, small and secondary, only while scrubbing; at rest `peak G25 · 12am` over a number-only Beaufort chip; 124 pt number column | done | main + scrub screenshots vs `Phone-Main*.png` | landscape readout follows the same degrees rule. `Derivations.peakReadoutText` adds the day when the peak is ≥ 18 h away |
| R5c | Chart: first day label suppressed while `now` is on the plot; first tick label dropped at the plot edge (portrait phone) | done | `ChartReferenceTests` now also compare tick labels (phone/web) with the refreshed `phonebig`/`phonesel`/`land` SVGs; web `chart.test.js` vs `webhover.svg` | landscape and web keep `9am` in slot 0, as the reference does |
| R5d | Build 8: version 1.0 (8), haptic actor warning fixed | done | `./build.sh all`: 141 Swift tests, both builds zero warnings; server 89, web 38 | |
| R5e | Deploy: Worker redeployed (code unchanged) and checked with old-client requests (200 + ETag, 304, `?lat&lon` 200, outside HRRR 422, payload `v` 1); web on Pages (custom domain serves the new `derive.js`); archive `apple/build/WindWatch-1.0-8.xcarchive` (Release, zero warnings, watch app + complications embedded) | done | 2026-10-25 | |
| R5f | Upload 1.0 (8) to TestFlight | blocked | `xcodebuild -exportArchive` → "App Store Connect access for 76DTB9437K is required" | Xcode's Apple ID session expired. Henry: Xcode → Settings → Accounts, sign in again; then rerun the export (command in the deploy-Mac memory / HANDOFF §7) |


## Location naming (docs/location-naming, 2026-10-25)

**Superseded 2026-10-26 by the merge with GitHub's 26 Oct handoff work (H1).** Both machines
implemented the rectangular complication, the 12-location list and the naming sheet separately;
the merge keeps the GitHub versions (`LocationSheet.swift`, `HRRRCoverage.cell`, `stripDomains`)
and drops this Mac's `LocationDetailSheet`, `ComplicationStrip` and payload-cell probe. The
pre-merge tree is on branch `backup/pre-merge-915f458`. Version stays 1.0 (9); after the merge
`./build.sh all` passed (171 Swift tests, iOS + watch builds), web 55 tests.

| ID | Change | Status | Verification | Notes |
|---|---|---|---|---|
| N1 | Data model: `suggestedName`, HRRR `cellLat`/`cellLon`, `createdAt` on `SavedLocation`; names normalised (trim, collapse spaces, 1–40), never re-geocoded or overwritten; renaming never touches the pin or cell | done | `LocationNamingTests` (normalise, ` 2` suggestion, forecast-point text against the live server's cell, build-8 rows decode, rename vs cell) | the cell is the payload's `loc`; rows from earlier builds learn it on their next refresh |
| N2 | `LocationDetailSheet`: `New Location` · Save after a long-press or a search pick (suggestion selected, typing replaces it); ⓘ on each row opens it with the row's name · Done · Delete Location (hidden on the last row, confirm dialog); name field, helper, map with pin + dashed 3 km cell, POSITION / FORECAST POINT tiles, suggestion chips | done | screenshots of the list, new and existing sheets vs `Phone-Location*.png` | the sheet fetches the point once to learn its cell and Save reuses that payload (`ForecastSession.probe` / `tryAdd(_:probe:)`). SwiftUI can't ask before a swipe-down, so a changed name blocks the swipe and Cancel asks "Discard Changes?" |
| N3 | Geocoder once per pin: areasOfInterest → water → locality → sub-locality → admin area, rest as chips (≤ 4), 4 s timeout | done | build | iOS 26 uses `MKReverseGeocodingRequest` (name, city, region); iOS 18–25 `CLGeocoder` with the handoff's fields. An existing row's chips show its stored suggestion only (the other names aren't stored) |
| N4 | Build 1.0 (9) | done | `./build.sh all`: 147 Swift tests, zero warnings | supersedes build 8, which never uploaded |

## Web → iOS app awareness (docs/design/web-app-awareness, 2026-10-28)

Built §1.1–1.4, §2 and §4 in `web/`: Smart App Banner meta, header link, footer card (live complication drawing + QR
on desktop, store pill on phone), the iOS non-Safari strip (30-day dismissal), GA4 events, `web/_redirects` for `/ios`.
Tests in `web/test/awareness.test.js`.

Adapted: the handoff says `windwatch.app`; the site is `windwatch.wilder-roses.com`, so the QR, the typed URL and
`app-argument` use that domain. Open decisions §5 taken at the drawn defaults: QR on desktop, 30-day dismissal.

Not built:
- §1.5 outing card and `app_card_outing`: there is no `/o/<id>` page or text2sail in this repo.
- §3 universal links (AASA + app handling): the web has no `/l/*` or `/o/*` routes, and the app would need an
  Associated Domains entitlement and a new App Store build. Until then every app link goes to the App Store page,
  which shows **Open** when the app is installed.

## Sail Replays (docs/design/sail-replays/HANDOFF.md, 2026-12-09)

Built from the 8 Dec handoff, with the static tracks Henry supplied as data (until text2sail's API exists).

- **Card + replay, web** — `web/lib/sailcard.js` ports `sailcard2.py` (geometry, hide-ends, ramp, skeleton,
  `frameAt(sail, t)`); `web/lib/replay.js` mounts it and runs `seek(t)` / `play()`. The 5 Dec still matches
  `renders/Sail-Card.png`; replay frames at 0.4 / 0.7 / 6 / 11.7 s match `sail-replay-1080.mp4` (readout `11:06 am · 1.5 kt`,
  stats `0.1 · 4.6 · 2 · 1 · 0`, then `11:30 am · 5.6 kt`, `2.6 · 8.7 · 26 · 8 · 0`); those numbers are pinned in
  `web/test/sailcard.test.js` and `SailCardTests.swift`.
- **Data** — `web/tools/build-sails.mjs --src <gpx folder>` reads `web/sails/manifest.json` and writes
  `web/sails/sails.json` (list rows + inline thumbnails) and `web/sails/<id>/sail.json` (the `GET /api/sails/<id>` shape),
  hide-ends applied before writing; raw GPX is not committed. 5 Dec (`7Q2K`) comes from `docs/sails/data/track-2026-12-05.js`
  (maneuvers + station wind); six GPX outings (30 Jul stitched from four files, 14/21/26/27 Sep, 5 Oct) are cut to the
  time on the water (2–15 kt over 2 min; the drive home at > 12 kt for 4 s ends a recording; first 10 s of each file
  dropped), speed/course derived over ±3 s, top speed held over three fixes. GPX has no maneuvers → `≈` tack counts
  (seconds-based turn counter, 15 on the 5 Dec track vs 17 recorded) and three tiles on the card. No station data for
  them → no wind line.
- **Shoreline (9 Dec)** — `web/tools/build-shore.mjs` bakes NOAA ENC land + coastline (public domain; OSM would need a
  credit on the image) for the area each card's track band shows into `sail.json` as `shore` (1–5 KB, harbour-scale
  charts; all seven sails covered, PT and Shilshole). `sailcard.shoreSVG` draws it under the track (`#171C23` land,
  `#323A45` coastline, band edges faded); the replay fades it in with the furniture. Web only: the Swift `SailCard`
  does not draw it yet.
- **Stills + MP4s** — `web/tools/render-sails.mjs` (Playwright + ffmpeg): the still PNG and 14 s, 30 fps H.264 MP4
  per sail, 270–350 KB each. Stand-in for text2sail rendering on upload.
- **Pages** — `/replays/` (list: 30-day window, `Earlier sails` paging, Everyone | Port Townsend within 25 km,
  `?user=`), `/r/<id>/` (static HTML per sail with og:image / og:video, loads as the still with the Replay pill, replay
  swaps in and plays once when the card comes into view (not under reduced motion; was "no autoplay" in the handoff, changed at the user's request 9 Dec), tap replays, Share copies the link + share sheet with PNG and MP4, fleet card), nav
  `Forecast · Sail Replays · Text to Sail` and footer links on `/`, plus the Text to Sail card under the app card.
- **Swift (not compiled — no Mac in that session)** — `WindCore/Sails/SailTrack.swift` (Codable `SailTrack`,
  `SailMath`, `SailCardModel.frame(at:)`), `UI/SailCard.swift` (one Canvas, `time` parameter, still = 14),
  `Sails/SailReplayExporter.swift` (ImageRenderer → AVAssetWriter, H.264 1080², `stillPNG()`),
  `Tests/…/SailCardTests.swift` + `Resources/sail-7Q2K.json`. First job on the Mac: `swift test`, then compare a
  `SailCard` snapshot with `renders/Sail-Card.png` (text is placed by first baseline to match SVG `<text y>`).

Handoff §6 acceptance:

| Item | Status |
|---|---|
| Still matches `Sail-Card.png` (5 Dec) | pass (web, `docs/screenshots/web-replay-share-desktop.png`); Swift unverified |
| Hide ends 100 m, stats on whole recording, first tack visible | pass (tests) |
| Replay matches the MP4, < 4 MB, no audio | pass (web frames + rendered MP4s); Swift exporter unverified |
| Identity row, number only when set, no avatar | pass (tests) |
| `/replays` and `/r/<id>`; still + pill, og:image | pass (autoplays once in view, by request) |
| Nav on all three pages, footer link, no strip, Text to Sail card on home | pass, with deviations below |
| Fleet card with Text SAIL number and `/text2sail/` | pass |
| `≈` counts on the list and no tacks/gybes tiles without maneuver data | pass |

Deviations / open:
- After merging main (production: `/text2sail/`, `/compare`, Text to Sail promotion): the nav replaces the header's
  "Find people to sail with" pill, the home page keeps main's Text to Sail card, and the footer reads
  Compare models · Sail Replays · Text to Sail · Privacy · Contact. `web/deploy.sh` now ships the replay pages and
  `sails/` (not `sails/manifest.json` or `tools/`). `/compare` keeps its own "← Forecast" link (the handoff puts the nav
  on `/`, `/replays` and `/r/<id>`).
- Absolute share/OG URLs use `https://wind.watch` (`SITE` in `web/lib/pages.js`), the canonical host since main moved the site there.
- "Open in app →" goes to the App Store page (no universal links yet, as for app awareness §3).
- The list's 30-day window shows only 5 Dec today; the other six are behind `Earlier sails`.
- 2026-12-09: `/text2sail/` (index, privacy, terms) carries the same Wind Watch top bar as `/`, `/replays` and `/r/<id>` (nav with Text to Sail active) in place of its "← Wind Watch" return strip; its own Text to Sail lockup stays below as the page header. The replay pages' top bar drops the HRRR strapline, as `/` did on main.
- 2026-12-09: `/text2sail/` header: the bordered brand row (lockup + "Port Townsend small-boat sailing" tagline) is gone, so the site bar is the only bar. The Text to Sail lockup now sits directly above the H1 (inside it on the home page: "Text to Sail: Get on the water together."; a link above "Privacy policy" / "SMS terms"). Screens: `docs/screenshots/web-t2s-header*.png`.
- 2026-12-09: "recorded on Apple Watch" removed from the list subtitle, the share-page provenance line and the meta description (sails will come from any GPX file next).
- 2026-12-09: the replay pages follow the system scheme like `/` (were dark-only); the card, its Replay pill and the list thumbnails stay dark in both. `?scheme=light|dark` works there too. Screenshots `web-replay-share-desktop-light.png`, `web-replays-list-desktop-light.png`.

## Needs the other machine (from plan §7)

| Item | Status | Where verified |
|---|---|---|
| Worker deploy + KV + cron live | done | 2026-10-21: https://wind-watch.wind-watch-server.workers.dev; cron bake verified, 200 + ETag, 304 on If-None-Match, ?lat&lon 200 |
| Real API base in Shared.xcconfig and web/config.js | done | 2026-10-21; web tests 22/22 |
| Signing, device install | done | 2026-10-22: paid team, automatic signing, TestFlight installs on the phone + watch |
| Complications on a real watch face + shared App Group cache between app and extension | other-machine (H2 row 3) | unsigned simulator builds get no group container, so app and extension cannot share the cache here; DEBUG page `WW_PAGE=complications` verified the views |
| Cellular standalone, hour-boundary rollover, 90-min/6-h flips on wrist | other-machine (H2 rows 4–6) | device matrix |
| WatchConnectivity custom-location round trip on hardware (simulator round trip done) | other-machine (H2 rows 8–9) | device matrix rows 8–9 |
| TestFlight upload | done | 0.1.0 builds (1)–(6) uploaded 2026-10-22/23; next upload is build 7 (H1, H7) |

## Decisions log

| Date | Decision | Made by | Why |
|---|---|---|---|
| 2026-10-21 | Wire payload = DESIGN §4.2; view model = HANDOFF §2; see plan §0 | plan | two docs describe two layers |
| 2026-10-21 | Keep six-bar strip on rectangular; hold Smart Stack; keep "G" | plan (defaults for HANDOFF §12) | Henry can overrule |
| 2026-10-21 | XcodeGen project.yml is the source; generated .xcodeproj is also committed | plan | Henry wants the project checked in |
| 2026-10-21 | `run.extended` = lastHour − 48 h, kept only if a 6-hourly UTC init earlier than `run.latest`, else null | server agent (B1) | matches DESIGN §2.3 and the reference payload; −47 h gave a non-init hour |
| 2026-10-21 | `peak` computed on rounded gusts, first occurrence wins; a null in any wind array ends the forecast; empty forecast throws (B4 must catch and keep last bake) | server agent (B1) | wire value always equals some `gust[i]` |
| 2026-10-21 | `server/.npmrc` pins the public npm registry; `compatibility_date = 2026-08-01` | server agent (B1) | `~/.npmrc` on this Mac routes to a private feed (401); the vitest Workers pool's bundled workerd rejects newer dates |
| 2026-10-21 | `@cloudflare/vitest-pool-workers` is deprecated in favour of `@cloudflare/vitest-plugin`; kept for now, migrate in B4 if cheap | server agent (B1) | brief named the old package |
| 2026-10-21 | Swift tools-version 6.2; Swift Testing; `Beaufort.step` returns true 0–12 and colour merging happens in `colorToken` | core agent (C1) | `.v26` platforms need tools 6.2 |
| 2026-10-21 | TrustState precedence: firstRun > pastHorizon > updating > offlineCached > old > stale > fresh; `AgeTier` exposed separately so numbers dim under offline/updating | core agent (C1) | HANDOFF §3 "age rules still apply" |
| 2026-10-21 | Twilight: empty `sun` → day = 1; interpolation on absolute dates so any window shares `day(at:)`; fixture Thu sun times are 07:09/07:41 (handoff text says 07:08/07:40), §6.2 fractions still within ±0.002 | core agent (C2) | fixture is the oracle, not the handoff prose |
| 2026-10-21 | Sun day range is `[start, start+(hours−1)h]` inclusive; polar days clamp (rise=set=noon etc.) with `dawn ≤ rise ≤ set ≤ dusk` always | server agent (B2) | consistent with plan §0 `horizon` |
| 2026-10-21 | `WindClient` is a Sendable final class; requests use `.reloadIgnoringLocalCacheData`; `refresh()` always fetches and callers consult `RefreshPolicy.shouldFetch` first; store writes under `<container>/WindWatch/` and falls back to Application Support when the group is not entitled | core agent (C3) | keeps 304 handling honest; degrades without crashing in unsigned builds |
| 2026-10-21 | Web: tick labels sit inside the plot bottom with a halo; narrow breakpoint uses 22/16 insets; gridline labels live in the card padding; past-horizon boundary = `start + hours·3600`; peak chip dot = Beaufort of the peak gust; `?scheme=` and `?now=` are verification aids | web agent (E1) | §6.1 web insets leave no room below the arrow row |
| 2026-10-21 | Timeline: single past-horizon entry once `now > horizon` (not only after the +1 h boundary); cap drops furthest-out hours first; `lastCheckOK` applies to every entry | core agent (C4) | HANDOFF §3 defines past horizon as `now > horizon` |
| 2026-10-21 | Summary: aligned non-overlapping 6-h windows; whole-forecast calm short-circuits to `Calm through …`; no compass under 4 kn; daytime periods take "by", night periods don't; trims whole clauses easing → gusts → building | server agent (B3) | sliding windows failed the briefed "building to 15 kn W" |
| 2026-10-21 | Chart: `.all` plots every hour from `start` (not from now); arrow cadence/ticks derive from the window; bars use hour-interval x with `.ratio(0.72)`; Old desaturation applied to the whole Chart view; `ChartStyle.watch` in points (198×92 plot); past-horizon trust line is amber; `PreviewData` is `static let` | core agent (C5) | pixel tuning deferred to D2/D3 screenshots |
| 2026-10-21 | Worker tests mock upstream with `vi.stubGlobal("fetch")` (no `fetchMock` in pool-workers 0.23 or vitest-plugin 1.4); stayed on pool-workers. Custom cache key rounds to 2 dp; cached copy max-age 600, client sees no-cache; non-GET → 404 | server agent (B4) | brief's codemod fallback would not have helped |
| 2026-10-21 | Web live mode: 304 keeps the derived forecast; 503 `no_data` → first-run wording; other 5xx/4xx/network → offline-with-cache or first-run; checks coalesced; `?state=` still works in live mode | web agent (E2) | |
| 2026-10-21 | `pnpm dev --test-scheduled` (no `--`): pnpm 12 passes a literal `--` through to wrangler, which then treats the flag as a positional script | server agent (B5) | tripped a probe run |
| 2026-10-21 | Watch app is a single-target watchOS app (no WatchKit extension), embedded by XcodeGen from a plain target dependency; `Local.xcconfig` is included at the end of Shared so it overrides; `WindCore.TimelineEntry` to be renamed `WindTimelineEntry` in D4 to avoid the WidgetKit clash; always address simulators by UDID (two booted sims make `booted` ambiguous) | core agent (D1) | |
| 2026-10-21 | iPhone: arrows drawn in a chartOverlay band under the axis labels; default card shows the sea-cell coords 48.09, −122.78; table rows start at the hero hour; peak chip dot = Beaufort of the peak gust; `WW_TYPE_SIZE` env replaces the content-size launch arg (ignored under simctl); Map tiles don't load in headless screenshots, MKLocalSearch/geocoding need an interactive run | core agent (D2) | |
| 2026-10-21 | Watch: Settings is page 3 of the vertical TabView (no long-press); `Next N h` uses whole hours left; summary fixed at 2 lines; shared `@Observable ForecastSession` in WindCore replaces the app-local model, takes `bundleInfo:` for testability, returns Bool from refresh so each app calls WidgetCenter itself; pages size from GeometryReader ignoring the bottom safe area | core agent (D3) | TabView vertical pages squeezed multi-line text otherwise |
| 2026-10-21 | Complication views live in `apple/Shared/Complications/` compiled into both the extension and the watch app (WindCore stays WidgetKit-free); rectangular past-horizon uses a capsule dash, not the em-dash glyph; rectangular/inline trust text uses the age tier even when offline; corner gauge is a `Gauge(.accessoryLinear)` with a ramp gradient (no discrete segments or dashing on the corner arc); provider treats a `REPLACE` host as no client; `ww.fixture` group flag mirrors fixture data for the extension | core agent (D4) | |
| 2026-10-21 | Location sync: the iPhone is the editor and its `useCustom` wins when a context arrives; the watch toggle is local-only between contexts and never pushes back; `reloadPreferences()` clears the cache only when the active location changed; iOS re-pushes the full preference on activation | core agent (D5) | DESIGN §7 |
| 2026-10-21 | Relative-time bands: morning 05–11, afternoon 12–16, evening 17–22, around midnight 23–00, overnight 01–04; night belongs to the preceding day | core agent (C1) | makes Thu 00:00 peak read "around midnight" at Wed 09:00 per HANDOFF §8.1 |
| 2026-10-21 | Chart is a Canvas port of `chart_reference.py`, not Swift Charts: one `WindChart` for strip/phone/landscape/mini; `ChartStyle.unit` = 0.5 on watch surfaces because the reference draws them at 2× px; tick hours are hour-of-day anchored (3-h at 00/03/…, 6-h at 03/09/15/21) so labels don't drift as the forecast rolls; the y-domain follows §6.1 everywhere (the reference `watchstrip` call pinned 30, rule gives 20 for hours 0–11); sun/twilight events past the horizon edge are not drawn (§6.2); the mini strip keeps 6 slots with an empty tail (§6.3) where the reference `minishort` stretched 4 | orchestrator (G1) | README says port `svg()`; doc wins over the script's pinned defaults |
| 2026-10-21 | iPhone order is header → readout → chart card → summary → table (render / §6.4 "centrepiece"), not §8.1's summary-before-chart; scrub uses `highPriorityGesture` so touching the plot never scrolls; first-day label hidden when `now` sits under it (README nit); landscape plot height flexes (236 on a 402-tall phone) so the hint sits under the tick labels; AX sizes drop the `ends …` suffix (`Phone-Table-LargeType`) | orchestrator (G2) | |
| 2026-10-21 | Location default card shows the sea-cell coordinates to 3 decimals (48.091, −122.777), not the artboard's 48.117, −122.760 (that is the town, not the HRRR point) | orchestrator (G2) | honesty about the actual grid point |
| 2026-10-21 | Web: tooltip also flips right of the rule within 160 px of the left edge; a touch selection stays until a tap outside the chart (doc only says `pointerleave` clears); light-scheme tooltip uses the light ground with a dark ring; hour-of-day tick anchoring as on the phone | web agent (G4) | hours 0–5 would otherwise spill the card; a tap on a phone would only flash the card |
| 2026-10-21 | Watch Now: the system clock inset (~52 pt, not the artboard's 22) leaves room for 2 summary lines at the 84 pt hero on 46 mm, so the summary uses `ViewThatFits` (3 → 2 → 1 lines); 42 mm uses a reduced metrics preset from the artboard's fourth panel (hero 75) because 84 pt leaves no room for any summary there; direction row top padding 11 (measured from the hero box whose pill hangs below the line); `TrustLine.firstRunTitle` / `firstRunBody` split the first-run copy, `firstRunText` stays the accessibility label; strip short-horizon header counts whole hours left (`Next 4 h` at 00:05) | watch agent (G3) | screenshots vs the artboards |
| 2026-10-21 | Corner complication keeps the `Gauge(.accessoryLinear)` gradient and solid amber (render: stepped segments, dashed amber) — WidgetKit draws the corner arc itself | orchestrator (G3) | not reproducible in WidgetKit |
| 2026-10-23 | Public App Store listing with manual release, not unlisted (H6). | Henry | unlisted is for limited audiences and may be refused for a personal app; nothing in the build differs |
| 2026-10-23 | iPhone first-launch Welcome chooser (`WelcomeView`, `Welcome` in ForecastSession): Port Townsend Bay in one tap, or "Somewhere else" → the Location screen, which closes it on Save. Overrides HANDOFF "no onboarding" at Henry's request. Shown only with no flag, no custom location and no cache, so upgrades skip it; `WW_WELCOME=1` forces it. Watch unchanged (it follows the phone). | Henry | fresh-install and relaunch screenshots in the simulator |

## Acceptance checklist (DESIGN-HANDOFF §11), walked 2026-10-21

| # | Item | Result | Evidence |
|---|---|---|---|
| 1 | Hero shows sustained, gust, arrow, `from X`, trust line on first paint from cache, no spinner | pass | `d6-iphone-main.png`; watch `d6-watch-now-fresh.png`; `ForecastSession` paints the cache synchronously, spinner only on first run |
| 2 | Every wind number is an integer in knots, VoiceOver included | pass | `Forecast.Hour` is `Int`; `heroAccessibility` / `rowLabel` tests |
| 3 | Bars use exactly the §4.1 ramp, no interpolation | pass | `hexesMatchHandoff41` test; Canvas fills from `Beaufort.colorToken` |
| 4 | Gust line through cap centres; caps bar + 2 | pass | `ChartReferenceTests` (caps vs reference SVG) |
| 5 | Arrows rotate `dirFrom + 180`; labels say `from`; inline snaps to 8 points | pass | `Compass` tests; `ChartReferenceTests` arrow rotations; inline uses `arrowSymbolName` |
| 6 | Shading ramps linearly dawn→rise, set→dusk; sun dots only at rise/set | pass | `Twilight` tests; reference gradient stops match within 0.0015 |
| 7 | Last bar is the last forecast hour; dashed edge + label; no padding | pass | `ChartReferenceTests` edge at `X(45)`; `d6-iphone-main.png` |
| 8 | Trust flips at 90 min and 6 h without a refresh | pass | `TimelineBuilder` tests (entries at fetched + 90 min / + 6 h); app `tick()` every 60 s |
| 9 | Offline with cache shows the reason and the cached time | pass | `d6-iphone-offline.png`, `d6-watch-now-offline.png` |
| 10 | Circular: `8` and `15` keep arrow/gust still; ring survives tint; stale ring dashed | pass | `d4-complications-circular.png` (frame-rule row and tinted row; views unchanged) |
| 11 | Rectangular never shows the location; Smart Stack does | pass / held | rectangular has no name; Smart Stack widget held (decision 2026-10-21) |
| 12 | Default location one tap, card never moves | pass | `d6-iphone-location.png`: default card first, static; button on the whole card |
| 13 | Phone table reflows at AX; chart clamps at 152 | pass | `d6-iphone-ax.png` (`ChartStyle.phoneClamped`, two-line rows) |
| 14 | Web reads in both schemes and at 375 px with a scrolling table | pass | `web-d6-desktop-dark.png`, `web-d6-desktop-light.png`, `web-d6-phone-dark.png` (compact table in an `overflow-x: auto` wrapper) |
| 15 | VoiceOver: chart `45-hour wind chart: … ends Friday 05:00`; hero `15 knots, gusting 25, from the west, as of 23:30` | pass | `WindChart.accessibilityText`; `heroAccessibility` test |

## Questions for Henry (loop proceeds on the stated default)

| Date | Question | Default taken |
|---|---|---|
| 2026-10-23 | H6: public App Store listing or unlisted (DESIGN §9 chose unlisted; Apple may refuse unlisted for a personal app)? | Henry answered 2026-10-23: public listing, manual release |

## Blockers

| Date | Task | What is blocked | What was tried |
|---|---|---|---|
| 2026-10-25 | R5f | TestFlight upload of 1.0 (8) | export-upload refused: Xcode account session for team 76DTB9437K expired; needs Henry to sign in under Xcode → Settings → Accounts |

## Domain move to wind.watch (2026-10-30)

The web page moves from `windwatch.wilder-roses.com` to **https://wind.watch** (same Pages project
`wind-watch-web`). `web/_worker.js` 301s `www.wind.watch` and the old host to `https://wind.watch`, path and
query kept, so the old QR, `/ios` and the 1.0 app's privacy link keep working. Footer card text, QR
(`https://wind.watch/ios`, regenerated with segno, same settings) and the Smart Banner fallback point at the new
domain; the About screen's privacy link changes in the next app build. `web/deploy.sh` replaces the hand-built
dist dir. Contact email stays `windwatch@wilder-roses.com`; the API stays on `workers.dev`.

| # | Step | State |
|---|---|---|
| W1 | Add `wind.watch` zone to Cloudflare (Free), switch the registrar's nameservers | done 2026-11-06 |
| W2 | Pages `wind-watch-web` → Custom domains: add `wind.watch` and `www.wind.watch`; keep `windwatch.wilder-roses.com` | done 2026-11-06 (apex + www CNAMEs to `wind-watch-web.pages.dev`, proxied, added by hand) |
| W3 | `web/deploy.sh`; check `curl -I https://www.wind.watch/ios` and `https://windwatch.wilder-roses.com/privacy.html` → 301 to wind.watch | done 2026-11-06 |
| W4 | App Store Connect: support URL `https://wind.watch`, privacy policy URL `https://wind.watch/privacy.html` | todo (dashboard) |
| W5 | Build 1.0.2 (12): About screen privacy link → `https://wind.watch/privacy.html`; uploaded 2026-11-06 (1.0.1 was approved and closed, so a new marketing version) | done; attach to a 1.0.2 App Store version |

## Screenshots index

- `docs/screenshots/web-<state>-<scheme>-1180.png` for fresh, stale, old, offline, horizon, firstrun × dark, light; `web-fresh-dark-375.png` (true 375 px via iframe). Captured 2026-10-21 from E1.
- `docs/screenshots/d1-iphone-placeholder.png`, `d1-watch-placeholder.png`: D1 pipeline proof (placeholder UIs, real WindChart on the phone). Chart arrows overlap tick labels here; fixed in D2.
- `docs/screenshots/d2-iphone-<state>-<scheme>.png`: iPhone app states plus location, about, and AX reflow. From D2.
- `docs/screenshots/d3-watch-<page>-<state>.png` (46 mm) and `d3-watch42-<page>-fresh.png` (42 mm): watch app pages. From D3.
- `docs/screenshots/d4-complications-<family>.png`: every family × fresh/stale/old/horizon from the DEBUG page, plus the circular frame rule and tinted rows. From D4.
- `docs/screenshots/d5-watch-settings-synced.png`: watch Settings after the phone pushed a custom location over WatchConnectivity (paired simulators). From D5.
- `docs/screenshots/d6-iphone-<name>.png`: post-design-package iPhone set — main, scrub (hour 15), land / land-idle (landscape), ax (AX3), old, offline, light, location, about. From G2.
- `docs/screenshots/d6-watch-<page>-<state>[-42].png`: watch Now (fresh, stale, offline, firstrun, updating; 42 mm fresh/firstrun), strip (fresh, short horizon), settings, rectangular complication rows. From G3.
- `docs/screenshots/web-d6-{desktop-dark,desktop-light,desktop-hover,phone-dark}.png`: web after the design package (hover = `?hover=15`). From G4.
- `docs/screenshots/d7-iphone-{main,scrub,table-open,ax3,landscape,landscape-scrub}.png`, `d7-watch-{strip,strip-short,strip-42mm,now}.png`, `web-d7-{desktop-hover-table,phone-dark}.png`: round two (§6.4d). From G6.
- `docs/appstore/iphone-69-*.png` (1320 × 2868) and `docs/appstore/watch-46-*.png` (416 × 496): App Store screenshot sets from the simulators with fixture data, no alpha. From H3, 2026-10-23.
- `docs/screenshots/web-replay-share-desktop.png`, `web-replays-list-desktop.png` (after Earlier sails), `web-replays-phone.png` (share + list at 390 px via iframes), `web-home-nav.png`: Sail Replays, 2026-12-09.
- `docs/screenshots/web-live-1180.png` (live against local Worker, HRRR 17Z, 42 h) and `web-offline-cached-1180.png` (Worker killed, cached data with amber offline line). From E2.

## RRFS option (2026-11-11)

HRRR | RRFS switch on the iPhone (About → Forecast model) and the watch (Settings → Model); DESIGN §4.2b.

| # | Step | State |
|---|---|---|
| R1 | Worker: `?model=rrfs`, cron bakes both models, `bad_model` 400; RRFS fixtures; 133 server tests + typecheck | done; verified against live Open-Meteo with `pnpm dev` (RRFS 76 h + 30 NBM blocks) |
| R2 | WindCore `ForecastModel`, `Preferences.model` (synced), `FetchTarget`, model-aware labels; 177 Swift tests | done |
| R3 | iPhone About card + watch Settings plates; watch reloads complications when its cache changes | done; simulator screenshots checked |
| R4 | `pnpm deploy` the Worker | done 2026-11-11 (version 3c8d21e2); live: default HRRR unchanged, `?model=bogus` → 400, custom `?model=rrfs` → 76 h RRFS |
| R5 | Build 1.1 (13): archive + upload | uploaded 2026-11-11 (after an Xcode re-sign-in); the default-location RRFS bake was confirmed live. Henry: create version 1.1 in ASC, attach build 13, submit |

## Model comparison page (2026-11-12)

`/compare` on the web: HRRR, RRFS and NBM hourly stacked on one clock and one knot scale, linked hover, spread.
DESIGN §4.2b (`?model=nbm`), web/README.md.

| # | Step | State |
|---|---|---|
| C1 | Worker: `?model=nbm` (90 h hourly, no NBM tail), cron bakes it under `nbm:*` from the shared NBM meta; NBM hourly fixture; 130 server tests + typecheck | done; `pnpm dev` bake of all three against live Open-Meteo (HRRR 44 h, RRFS 80 h, NBM 90 h, same 17Z start) saved as `fixtures/compare/` |
| C2 | Web: `compare.html`, `compare-page.js`, `lib/compare.js`, chart SVG moved to `lib/chart-svg.js` (id prefix per chart); `chartLayout` `total`/`yMax` options; model-aware run label; footer link; deploy.sh ships the page + fixtures; 68 web tests | done; desktop, phone (375) light/dark screenshots and live mode against the local Worker checked; main page unchanged |
| C3 | Deploy: Worker (`cd server && pnpm deploy`) first, then web (`web/deploy.sh`) | done | Worker 1c1ee91d, Pages 96a3d782 (2026-11-12) |


## Current Location (2026-12-04)

"Current Location" row on iPhone and watch; DESIGN §7.

| # | Step | State |
|---|---|---|
| L1 | WindCore: `CurrentFix`, `Preferences.currentFix` (device-only, stripped from sync), `addCurrentLocation`, `awaitingFix`, `selectedName`; `ForecastSession.addCurrentLocation` / `updateCurrentFix`; widget skips fetch while awaiting a fix; 187 Swift tests | done |
| L2 | `Shared/CurrentLocation.swift` (`CurrentLocationProvider`), `NSLocationWhenInUseUsageDescription` on both apps; iPhone Locations button + row status + Settings link, Welcome "Where I am", header arrow; watch Settings plate | done; iOS + watch simulator builds pass |
| L3 | Simulator check with a simulated location (iPhone + watch), screenshots | done 2026-12-08: iPhone (fix 48.117, −122.760) permission prompt → fix → header "Port Townsend" with arrow, refetched; watch (own fix 47.610, −122.342, Seattle) prompt → fix → Now "Pike Place Market", refetched. `d8-iphone-{location,main}-current.png`, `d8-watch-{settings,now}-current.png`. Polish: watch plate truncates "Current Locati…" beside the arrow; iPhone header arrow is heavy at 22 pt. Seen in passing, not from this change: watch Now hero speed rendered as "● ● ●" (truncated) beside G 29 |
| L4 | `web/privacy.html` Current Location paragraph (deploy with `web/deploy.sh`); App Privacy answers already list coarse location | written, not deployed |
| L5 | Build 1.2 (14): archive + upload | uploaded 2026-12-08 ("Upload succeeded"). Henry: once processed in ASC, add to internal testers; external testers need version 1.2's Beta App Review. Deploy `web/privacy.html` (L4) before external testing |

## Web clean-up (2026-12-09)

`docs/design/web-cleanup/HANDOFF.md`: one header and footer on every page, fewer duplicates, readable labels.

| # | Step | State |
|---|---|---|
| W1 | Shared chrome: `siteHeader` / `siteFooter` in `lib/pages.js`, `site.css`, `tools/build-site.mjs` stamps the hand-written pages; old per-page top bars, footers and the "← Forecast" links gone; "HRRR 3 km" and "Compare models" out of every footer | done |
| W2 | Home: `compare with RRFS and NBM →` in the chart title row; visible `wind.watch/ios` gone (QR and `/ios` stay); card's "Get it on the App Store" shown at every width (it was phone-only, and without the URL line the desktop card had no store link); strip logic unchanged (iOS non-Safari only) | done |
| W3 | Labels: `ILCA 7 · sail 212946`, `Venue` caption, `1 gybe` in alt text, `Hourly table · 45 hours · …`, footer "Contact" | done |
| W4 | Text to Sail: step 1 matches the CTA, Commands table moved to `terms.html#commands` with `All commands →`, HELP repeat and the unnamed Discord sentence removed, speaker labels on the sample thread for screen readers | done |
| W5 | Privacy: three-line summary first, Children/Changes removed, sub-headings under "What the apps send" | done |
| W6 | `/r/<id>`: autoplay-on-view removed (it had landed in a2343a8; the handoff wants the still); there was no "Replay" heading to drop | done |
| W7 | 88 web tests (`test/site.test.js` covers the acceptance list); screenshots at 1280 and 390 of `/`, `/replays/`, `/r/7Q2K/`, `/compare.html`, `/privacy.html`, `/text2sail/` checked. Lighthouse not run. Deploy with `web/deploy.sh` (now ships `site.css`) | done; not deployed |

## Web clean-up follow-up (2026-12-09)

`docs/design/web-cleanup/FOLLOWUP-2026-12-09.md`.

| # | Step | State |
|---|---|---|
| WF1 | §A: strip markup now built by app.js only when it applies (desktop/Safari pages carry none, even hidden); the replay pill's word drawn by CSS so the page text has no "Replay" above the buttons; real spaces in `henry ILCA 7 · sail 212946`; the sample thread is `role="img"` with the conversation as its label; strip wraps its button on phones | done |
| WF2 | §B web: run label is an `<abbr>` with the hint as tooltip, tap/Enter opens a popover linking `compare.html#reading` (`runHint` in derive.js) | done; **iOS popover not done** |
| WF3 | §C1–C5: Text to Sail card before the app card ("Going sailing this week?"), header action `Text SAIL to join a sail →` (sms: on touch, /text2sail/ otherwise), app link in footer line 1, nav Forecast · Text to Sail · Sail Replays, app card one row on desktop | done |
| WF4 | §C7 nudge (`sailableWindow`: first daylight 3 h+ at 7–20 kn in 48 h, Port Townsend only); §C8 fleet line on lists under 3 rows | done |
| WF5 | §C6 next sail | waits on text2sail `GET /api/next-sail` |
| WF6 | Events: one delegated listener in the site header script on every page (`t2s_header`, `t2s_nav`, `t2s_card`, `t2s_card_more`, `t2s_nudge`, `t2s_list`, `t2s_footer`, `app_card`, `app_footer`, `app_strip`); checked with a stub gtag. 92 web tests; 1280/390 screenshots checked. Not deployed | done |
| WF7 | Hotfix: deploy-time asset versioning (`tools/version-assets.mjs`, run by `deploy.sh`). After the WF deploy a browser ran the new HTML with its cached old `app.js` (JS/CSS are cached 4 h, HTML 0); on iOS non-Safari the old strip code would throw on the missing strip markup and leave the page empty. Every local .js/.css URL now carries one `?v=` per deploy | done |
| WF8 | web-followup 1/2 (capability slice `W-web-followup-1`): header action is `Join a sail by text →` to /text2sail/ on every device; card keeps `sms:` on phones (/text2sail/ elsewhere) with the SMS disclosure line; strip copy and one-row phone layout; /text2sail/ contact is the site's role address. 96 web tests; `docs/screenshots/web-home-{1280,390,390-strip}.png`, `web-t2s-390.png` | done; not deployed |
| WF9 | web-followup 2/2 (capability slice `W-web-followup-2`): app card is icon · one sentence · QR · store pill, one row at ≥ 900 px and on phones (`Get it`, no QR), two rows between; the complication drawing (`compMiniHtml`, `next12`), captions and CSS are gone. 95 web tests; `docs/screenshots/web-home-{1280,900,899,600,390}.png` + dark. From review: 600–899 px gets its own chart style, so hour labels no longer overlap the legend (`/compare.html` still has that stretch) | done; not deployed |
| WF10 | Real 404s (2026-12-29): `web/404.html` (shared chrome, absolute URLs) ships in `deploy.sh`, so a missing path or an unknown/unshared `/r/<id>` is a 404, not the home page as a 200. Seen during a deploy: `/lib/next-sail.js?v=…` answered by the old deployment as HTML, cached 4 h, forecast page empty. The Pages worker sends `no-store` on every 404 and on scripts/styles whose `?v=` isn't its own deployment's (id in `_worker.js/version.js`), and adds `?v=` to the pages it renders. Checked with `wrangler pages dev` on a dist built by `deploy.sh`'s steps, before and after. Post-deploy curls in `web/README.md` (Deploy and domains) | done; not deployed |
