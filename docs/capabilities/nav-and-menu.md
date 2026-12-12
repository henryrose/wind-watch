# Capability: nav-and-menu

Queue #4 · repo: wind-watch (`apple/WindWatch`, `apple/Shared`) · matrix rows: Shared nav (iOS: one menu sheet); Model comparison link (iOS); About simplified; Temperature and Forecast model move to the menu · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 written in one sitting from `SIGNOFF-2026-12-12.md` §4 (defaults accepted: **4a** ⋯ glyph, **4b** the Text to Sail row opens the in-app screen, **4c** HRRR | RRFS stays and moves to the menu). Stage 6 is the hand-off for unattended Claude Code. No dependencies; `replays-ios`, `text-to-sail-subscribe` and `replays-share` hang rows off the menu built here.

Sources: sign-off §4, canvas row **iOS catch-up with the web** (y = 19200: `Phone-Parity-Spec`, `Phone-Main-Catchup`, `Phone-Menu`, `Phone-About-Simplified`), `apple/WindWatch/HeaderView.swift` (gear button), `MainView.swift` (navigation, `WW_SCREEN`), `AboutView.swift` (Temperature + Forecast model cards, model text, legend), `LocationSettingsView.swift`, `SegmentedPicker.swift`, `WindCore/ForecastSession.swift` (`preferences.model`, `setModel`), `TemperatureUnit`, `web/lib/pages.js` (`siteHeader` nav order: Forecast · Text to Sail · Sail Replays · Compare · About).

## 1. PM · coherence — done 2026-12-12

**What it is.** The iPhone gets the same way in as the web: one ⋯ button top-right opens a menu sheet — Locations · Sail Replays · Text to Sail, a rule, then Temperature (°F | °C) · Forecast model (HRRR | RRFS) · About. About becomes reading only (the model paragraph, the Beaufort legend, data sources, version, a link to the web `/compare`). Nothing above the chart changes; the header still shows the location name and the trust line.

**Already on main.** `HeaderView` has a gear that pushes `LocationSettingsView`; `AboutView` holds the two settings cards plus the reading; `SegmentedPicker` draws both controls; `WW_SCREEN=location|about`. No sheet, no menu.

**Simplest version.** `MenuSheet` (SwiftUI `.sheet` with `.presentationDetents([.medium, .large])`), rows as a `List` with two sections; the two pickers move into the sheet unchanged; About loses them. Sail Replays and Text to Sail rows push placeholders (`ComingSoonView` with the web link) until #8 and #7 land — the row is there on day one so the sheet's shape is final.

**Neighbours.** `replays-ios` 1 replaces the Sail Replays placeholder; `text-to-sail-subscribe` 1 replaces the Text to Sail placeholder; `replays-share` 5 adds the `Sails account` row under About; `run-label` adds the popover to the trust line (header, not menu).

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| iOS | belongs | Menu, About, header button. |
| watchOS | no | Settings page already has unit + model; unchanged. |
| Web | no | Already has the shared header. |

## 3. Design

Canvas row **iOS catch-up with the web**; renders `docs/design/nav-and-menu/reference/renders/Phone-Menu.png`, `Phone-Main-Catchup.png`, `Phone-About-Simplified.png` (already exported; slice 1 adds a `HANDOFF.md` copying this section).

- **Header button**: `⋯` (SF `ellipsis.circle`, 22 pt, `ink.secondary`), same hit area as the gear had; accessibility label `Menu`.
- **Menu sheet** (`Phone-Menu`): grabber; section 1 rows 52 pt with SF glyph 20 pt in `ink.secondary`, title 17 Regular, chevron: `Locations` (`mappin.and.ellipse`, subtitle = selected location name), `Sail Replays` (`point.topleft.down.to.point.bottomright.curvepath`, subtitle `7 sails` or `Nothing recorded yet`), `Text to Sail` (`message`, subtitle `Next sail Thu 3 pm` when known, else `Hear about sails by text`). Hairline. Section 2: `Temperature` with the `°F | °C` control inline right, `Forecast model` with `HRRR | RRFS` inline right (same `SegmentedPicker`, 30 pt), `About` (`info.circle`, chevron). Footer caption `Wind Watch 1.4 (87) · wind.watch` 12 pt secondary.
- **About simplified** (`Phone-About-Simplified`): title `About`, the model paragraph (unchanged text), `What's a model run? →` link to `https://wind.watch/compare.html#reading` (opens Safari), Beaufort legend, `Data` card (Open-Meteo, NOAA HRRR/RRFS/NBM, one line each), `Privacy` card (`No account. No analytics. Forecasts are fetched from wind.watch.` + link to `/privacy.html`), version line. Settings cards removed.
- Dark only; Dynamic Type to AX3 (controls wrap under titles at AX sizes); VoiceOver: rows read title + subtitle, pickers read as segmented controls.

## 4. Engineer · technical design — done 2026-12-12

- `apple/WindWatch/Menu/MenuSheet.swift` — `List` in a `NavigationStack` of its own; rows call `onSelect(MenuRoute)` and dismiss; the parent `MainView` pushes the route onto its stack after dismissal (`Task { try await Task.sleep(0.25 s); path.append(route) }` — avoid pushing inside a dismissing sheet). `enum MenuRoute: Hashable { case locations, replays, textToSail, about }`.
- `HeaderView`: gear → `⋯`, `isMenuPresented` binding. `MainView`: `.sheet(isPresented:)`, `.navigationDestination(for: MenuRoute.self)` mapping to `LocationSettingsView`, `ComingSoonView(kind:)` ×2 (replaced later), `AboutView`.
- `AboutView`: remove the two settings cards; add the `What's a model run?` link (`Link` with `openURL`), `Data`, `Privacy` cards; keep text verbatim.
- `MenuSheet` subtitles from `ForecastSession` (`selectedLocation.name`), `SailLibrary` (optional — `nil` until #8: show `Nothing recorded yet`), and a `NextSailProvider` protocol (`nil` until #6: show `Hear about sails by text`). Keep the dependencies optional so this slice has no external needs.
- Env: `WW_SCREEN=menu` presents the sheet on launch; `WW_SCREEN=about` still works; `WW_SHEET=menu-large` for the `.large` detent screenshot. `CLAUDE.md` commands block updated.
- Watch: nothing. The watch `SettingsView` already mirrors unit and model through `ForecastSession.preferences` (App Group); verify with the existing `ForecastSessionTests`.
- Tests: `MenuRouteTests` (every route maps to a destination; placeholder kinds carry the right web URL), `AboutView` text unchanged (snapshot of the paragraph string constant — move it to `WindCore/Copy.swift` as `Copy.modelParagraph` so `run-label` can reuse the last two sentences).

### Slice plan (branches `cap/nav-and-menu/<n>`)

1. Menu sheet + header button + About simplified + placeholders.

## 5. Security & privacy — done 2026-12-12

| # | Finding | Severity | PM response |
|---|---|---|---|
| 1 | Outbound links (`/compare`, `/privacy`) open Safari. | info | Plain `https://wind.watch/...`; no query parameters, no identifiers. Accept. |
| 2 | Version footer reveals build number. | info | Already in About; accept. |

## 6. Hand-off — status: ready

Common: read repo `CLAUDE.md` "Capability loop", this dossier, canvas renders. Branch from `main`, one commit, `swift test` and `./build.sh all` green, PR body with acceptance items, tests, screenshots, dossier link; progress row → `pr-open <url>`.

**Slice 1 — `cap/nav-and-menu/1`**
What: everything in §4. Exact copy: rows `Locations`, `Sail Replays`, `Text to Sail`, `Temperature`, `Forecast model`, `About`; placeholder screen title = row title, body `Coming to the app soon. For now it lives on the web.` + button `Open wind.watch/replays` / `Open wind.watch/text2sail`; About link `What's a model run? →`; Privacy card text in §3. The canvas boards are already exported in `docs/design/nav-and-menu/reference/renders/` (artboards beside them) and write `docs/design/nav-and-menu/HANDOFF.md` (§3 of this dossier). Screenshots (iPhone 18 Pro, `WW_FIXTURE=1`): `docs/screenshots/nav-and-menu/main-ellipsis.png`, `menu-medium.png` (`WW_SCREEN=menu`), `menu-large.png` (`WW_SHEET=menu-large`), `menu-ax3.png` (`WW_TYPE_SIZE=ax3`), `about.png` (`WW_SCREEN=about`), `placeholder-replays.png`. Verify: `swift test`; `./build.sh all`; on the watch simulator flip the model in the phone menu and confirm the watch Settings page follows (existing sync). PR title: `nav-and-menu 1/1: ⋯ menu sheet (Locations · Sail Replays · Text to Sail · Temperature · Forecast model · About), About reading-only`.

### Slice 1 notes (Claude Code, 2026-12-12)

- `MenuRoute`, `MenuSubtitle` and `Copy` live in WindCore (`Menu.swift`), not the app, because only the package has tests. `MenuRouteTests` covers order, destinations, placeholder URLs, `WW_SCREEN` parsing, subtitles, and the unchanged model paragraph.
- `Screen` is gone; `MainView`'s stack is `[MenuRoute]`. `WW_SCREEN=location` still works (as do `locations`, `replays`, `text2sail`, `about`); `WW_SCREEN=menu` presents the sheet and `WW_SHEET=menu-large` opens it at the large detent.
- Sheet inputs are plain optionals (`sailCount: Int?`, `nextSail: String?`) rather than a `SailLibrary` / `NextSailProvider` protocol: the later slices pass a value in, and nothing has to be stubbed now. There is no inner `NavigationStack`, since every row dismisses and the parent pushes (after 250 ms, as §4 says).
- The sheet uses text styles of the specified sizes (`body` 17, `footnote` 13, `title3` 20, `caption` 12) so that rows grow at AX sizes; the pickers wrap under their titles at AX sizes. Sheets don't inherit the root's `transformEnvironment`, so `MainView` repeats the `WW_TYPE_SIZE` override on the sheet.
- The settings rows keep their old captions (`Wind is always knots.`, the model's `detail`) so nothing that was on About is lost.
- About: title `About` (it was the brand lockup), model card + link, legend, Data (Open-Meteo line, `Forecast models: NOAA HRRR, RRFS and NBM.`, the on-device sunrise caption), Privacy, then `Wind Watch 1.2 (14) · <contact address>`. The contact address stays because it was the only support contact in the app.
- The footer `About` link on the main screen stays; it now pushes `MenuRoute.about`.
- Canvas renders not exported: the claude.ai canvas is private and wasn't reachable from this session. `docs/design/ios-catchup/HANDOFF.md` copies §3 and points at the screenshots; exporting the three boards is left to Cowork.
- Watch follow-through not checked live: the simulator pairs on this Mac are 18 Pro Max + Series 12, and the flip needs taps inside the sheet. The menu uses the same `session.setModel` binding that About used, so the sync path is unchanged; `ForecastSessionTests` pass.

- **Update after merge (2026-12-12):** the boards were exported by hand to `docs/design/nav-and-menu/reference/` (commit "docs: export canvas renders per capability"), so the handoff moved from `docs/design/ios-catchup/` to `docs/design/nav-and-menu/HANDOFF.md`. Comparing `Phone-Menu.png` with what shipped in #10 (which follows the §3 text), the board differs:
  - no glyphs on the rows;
  - a `Wind Watch` lockup at the top of the sheet;
  - the `⋯` in a filled `card` circle;
  - no captions under Temperature and Forecast model;
  - richer subtitles: `Port Townsend Bay · 5 of 12`, `3 sails · last Sat 5 Dec`, `Join sails by text · Port Townsend`, and About `Models, Beaufort colours, privacy · 1.2`.
  These need a decision (board or §3). If the board wins, it's a small follow-up slice in `MenuSheet` / `MenuSubtitle`. Not changed here.

## 7. Engineer · verify

Slice 1: `swift test` (+6 `MenuRouteTests`); `./build.sh all`; screenshots in `docs/screenshots/nav-and-menu/` (main-ellipsis, menu-medium, menu-large, menu-ax3, about, placeholder-replays) checked on the iPhone 18 Pro simulator.

## 8. Engineer · regression

Slice 1: server and web suites green; watch target builds.

## 9. Open the PR

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/10

## Local test day

- `WW_FIXTURE=1`: tap ⋯ → sheet at medium; drag to large; every row lands somewhere; pickers change °F/°C and HRRR/RRFS and the chart follows; About has no controls and the compare link opens Safari.
- Watch simulator paired: model flip on the phone shows on the watch Settings page within a few seconds.
- AX3 type: rows wrap, nothing clips.
