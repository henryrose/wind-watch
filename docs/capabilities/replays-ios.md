# Capability: replays-ios

Queue #8 · repo: wind-watch (`apple/WindWatch`, `apple/Shared`, `apple/WindCore`) · matrix rows: Sail Replays list / detail / replay on iOS; share from the phone without an account (8a); per-sail boat + sail number (8b); GPX import (8c) · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 written in one sitting from `SIGNOFF-2026-12-12.md` §8 (defaults accepted: **8a** share sheet works signed-out with the phone's own PNG/MP4; **8b** boat and sail number per sail, profile defaults later via `replays-share`; **8c** GPX import through the Files picker; a row under the Hourly table, not a tab). Stage 6 is the hand-off for unattended Claude Code. Depends on `replays-swift` (engine) and `nav-and-menu` (the menu entry); `replays-share` slice 5 later adds the link row to the detail screen built here.

Sources: sign-off §8, canvas row **Sail Replays in the iOS app** (y = 17900: `Phone-Replays-Spec`, `Phone-Main-Replays`, `Phone-Replays-List`, `Phone-Replay-Detail`, `Phone-Replays-Empty`) and the new row **replays-record** (`Phone-Sync-Rows`), `docs/design/sail-replays/HANDOFF.md` §4 (iOS), `apple/WindWatch/MainView.swift`, `HourTable.swift`, `AboutView.swift`, `WindWatchApp.swift` (env handling), `apple/Shared/LocationSync.swift`, `WindCore/AppGroupStore.swift`, `docs/capabilities/replays-share.md` §4.6 (client shapes this screen must leave room for), `web/tools/build-sails.mjs`.

## 1. PM · coherence — done 2026-12-12

**What it is.** Sail Replays inside the iPhone app: a row under the Hourly table showing the last sail's thumbnail and one line, a list by month, a detail screen that is the card with tap-to-replay, Share (PNG or MP4 from the share sheet, no account needed), per-sail boat and sail number editing, and GPX import so the seven existing sails (and anyone's Garmin export) can come in today. Sails live on the phone in the App Group; the watch (#12) and text2sail (#9) plug into this store later.

**Already on main.** Nothing in the app. The engine arrives with `replays-swift`; the card's shape is fixed by the web. `AppGroupStore` holds the forecast cache and location list and has the codable-file pattern to copy.

**Simplest version.** A `SailStore` (App Group directory, one `sail-<uuid>.json` per sail + `index.json`), three screens, one importer, one row on Main, one menu entry. No account, no network, no sync UI beyond the import sheet; the sync rows in the list are stubs that `replays-record` fills.

**Neighbours.** After `replays-swift` 1–3 and `nav-and-menu` 1 (the menu sheet hosts "Sail Replays"). Before `replays-share` 5 (link row, sign-in) and `replays-record` 2–3 (watch sync into `SailStore`). `app-awareness` deep-links `windwatch://replays/<id>` into the detail screen built here.

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| iOS | belongs | All screens. |
| WindCore | belongs (store + fixtures) | `SailStore`, sample sails for `WW_SAILS`. |
| watchOS | no | #12. |
| Web | no | Already has `/replays`. |
| text2sail / SMS | no | #9. |

## 3. Design

Canvas row **Sail Replays in the iOS app** is the contract; renders in `docs/design/replays-ios/reference/renders/Phone-*.png` (artboards beside them). Specifics:

- **Main row** (`Phone-Main-Replays`): directly under the Hourly table, above the footer. 56 pt row, 44 pt thumbnail (card still cropped to the track square), title `Sail Replays`, line `Sat 5 Dec · 53 min · 8.7 kt top`, chevron. Empty: `Sail Replays` / `Record on your watch or import a GPX` with the same chevron. Never above the chart.
- **List** (`Phone-Replays-List`): grouped by month (`December 2026`), rows 72 pt: 56 pt thumbnail, `Sat 5 Dec · Port Townsend Bay`, `53 min · 5.0 nm · 8.7 kt · 16 tacks`, boat/sail no in the secondary line when set. Top sync row per `Phone-Sync-Rows` (stub `Import GPX…` here; the watch states come with #12). Toolbar: `+` → Import GPX. Identity footer (display name) arrives with #9; until then the footer is the storage line `7 sails · 1.1 MB on this iPhone`.
- **Detail** (`Phone-Replay-Detail`): the card edge to edge at screen width (square), tap → replay (player from `replays-swift`), `Share` (system share sheet, items: PNG still and MP4; MP4 rendered on demand with a progress ring over the card, cancellable), a `Boat & sail number` row (sheet: two fields, boat ≤ 24 chars, sail no ≤ 8), `Delete sail…` in the ⋯ menu (confirm). Space reserved under Share for the link row (#9): nothing rendered until then.
- **Empty** (`Phone-Replays-Empty`): card-sized placeholder with the track glyph, `Nothing recorded yet`, `Start a sail from the Record page on your watch, or import a GPX file.`, button `Import GPX…`.
- **Import** (8c): Files picker (`.gpx`, multiple), then a sheet `Import 3 files as one sail?` with the stitched preview (thumbnail + stats), venue field prefilled from the nearest saved location, boat/sail no fields, `Import`. Errors: `No positions in this file`, `Too short to be a sail (under 2 minutes moving)`.
- Dark only, Dynamic Type to AX3 (thumbnails fixed, text wraps), VoiceOver labels on rows (`Sail, Saturday 5 December, 53 minutes, top 8.7 knots`).

## 4. Engineer · technical design — done 2026-12-12

### 4.1 Store (`WindCore/Sails/SailStore.swift`)

- Directory `AppGroupStore.containerURL/sails/`; `index.json` (`[SailSummary]`: id, start, dur, nm, top, tacks, venue, boat, sailNo, source `watch|gpx|other`, thumbPNG name, sharedId `String?` reserved for #9, bytes) + `sail-<id>.json` (`SailTrack`) + `thumb-<id>.png` (120 px, written on insert via `SailReplayExporter.stillPNG` scaled).
- `actor SailStore`: `all() -> [SailSummary]`, `track(id)`, `insert(track, source) -> SailSummary` (dedupe by `clientId` = sha of start+pts count), `update(id, boat:, sailNo:)`, `delete(id)`, `bytesUsed`. `@Observable final class SailLibrary` on the main actor mirrors the index for SwiftUI and posts `.sailsDidChange`. Watch extension can read the index (App Group) but never writes here except through `replays-record`'s import path.
- Fixture: `WW_SAILS=0|1|3|7` seeds an in-memory store from `sail-7Q2K.json` with shifted dates and venues (`SailFixtures.sample(n)`); `WW_SCREEN=replays|replay|replays-empty|import` opens the screen; `WW_SAIL=<index>` picks the detail.

### 4.2 Screens (`apple/WindWatch/Sails/`)

- `SailsRow.swift` (Main row), `SailsListView.swift`, `SailDetailView.swift`, `SailEditSheet.swift`, `SailsEmptyView.swift`, `GPXImportSheet.swift` (+ `fileImporter(allowedContentTypes: [.init(filenameExtension: "gpx")!], allowsMultipleSelection: true)`), `ShareItems.swift` (`UIActivityItemSource` for PNG + lazily rendered MP4 via `SailReplayExporter.exportMP4`, temp file in `FileManager.temporaryDirectory`, removed after the sheet dismisses).
- Navigation: `MainView` gets `.navigationDestination(for: SailRoute.self)`; menu entry from `nav-and-menu` pushes `.list`; deep link `windwatch://replays/<id>` (handled in `WindWatchApp.onOpenURL`, route registered now so `app-awareness` only maps the URL).
- Main row placement: in `MainView` after `HourTable`, inside the same scroll; hidden when `WW_SAILS=0` and the store is empty? **No** — the empty row is shown (design): it is the discovery point for recording and import.

### 4.3 Tests

- `WindCoreTests/SailStoreTests`: insert/list/update/delete round trip in a temp container; dedupe by clientId; thumbnail written; `bytesUsed` sums files; index survives a corrupt `sail-<id>.json` (row dropped, others kept).
- `SailFixturesTests`: `sample(7)` has seven distinct months-or-days and valid tracks.
- UI: screenshots only (below). No XCUITest in this repo.

### 4.4 Compatibility

`SailSummary.sharedId` and `SailTrack.user` are optional now and filled by #9. `source` matches the server enum. Deleting a sail locally never touches the server (that is Unshare, #9). App Group path is read by the watch extension in #12 — keep `sails/` layout stable.

### 4.5 Slice plan (branches `cap/replays-ios/<n>`)

1. `SailStore` + fixtures + Main row + list (with empty state).
2. Detail screen: card, replay, Share (PNG + MP4), boat & sail number sheet, delete.
3. GPX import sheet (multi-file stitch) + storage footer + deep-link route.

## 5. Security & privacy — done 2026-12-12

| # | Finding | Severity | PM response |
|---|---|---|---|
| 1 | Sails (precise tracks) in the App Group are readable by the watch extension and backed up to iCloud. | low | Intended: same user, same device set. `sails/` is marked `isExcludedFromBackup = false` on purpose (sails are the user's data). No analytics, no network in this capability. |
| 2 | Share sheet items could include the raw track. | medium | Only PNG and MP4 are offered; the `SailTrack` JSON is never an activity item. Test asserts `ShareItems.items` types. |
| 3 | GPX from Files is untrusted input. | medium | Covered by `replays-swift` §5.1 (entities off, size caps); the import sheet shows the error strings above and never crashes on malformed XML (test with a truncated file). |
| 4 | Temp MP4s linger. | low | Removed on sheet dismissal and on launch (`cleanTemp()` deletes `*.mp4` older than 1 h in the temp directory). |

## 6. Hand-off — status: ready

Common: read repo `CLAUDE.md` "Capability loop", this dossier, canvas renders in `docs/design/replays-ios/reference/renders/` (and `replays-record/reference/renders/Phone-Sync-Rows.png`), `replays-swift.md` §4.1 for the engine API. Branch from `main`, one commit, `swift test` and `./build.sh all` green, PR body with acceptance items, tests, screenshots, dossier link; progress row → `pr-open <url>`.

**Slice 1 — `cap/replays-ios/1`** (after `W-replays-swift-1` and `W-nav-and-menu-1` merged)
What: `SailStore`, `SailLibrary`, `SailFixtures` (§4.1); `SailsRow` under the Hourly table in `MainView`; `SailsListView` grouped by month with the stub sync row (`Import GPX…`, disabled until slice 3 — show it, grey) and `SailsEmptyView`; menu entry "Sail Replays" wired to `.list`; env `WW_SAILS`, `WW_SCREEN=replays|replays-empty`; bundle Inter (`Inter-{Regular,Medium,SemiBold,Bold,ExtraBold}.ttf` + OFL in `apple/Shared/Fonts/`, `UIAppFonts` in `project.yml`, `./build.sh gen`). Tests §4.3 store + fixtures. Screenshots (iPhone 18 Pro, `WW_FIXTURE=1`): `docs/screenshots/replays-ios/main-row.png` (`WW_SAILS=3`), `main-row-empty.png` (`WW_SAILS=0`), `list.png` (`WW_SAILS=7 WW_SCREEN=replays`), `list-ax3.png` (`+ WW_TYPE_SIZE=ax3`), `empty.png` (`WW_SAILS=0 WW_SCREEN=replays`). PR title: `replays-ios 1/3: SailStore, Main row, Sail Replays list and empty state`.

**Slice 2 — `cap/replays-ios/2`** (after slice 1)
What: `SailDetailView` — card at screen width, tap → `SailReplayPlayer`, `Share` with `ShareItems` (PNG now, MP4 rendered with a cancellable progress ring; copy while rendering `Making the replay…`), `Boat & sail number` row → `SailEditSheet` (fields `Boat` ≤ 24, `Sail number` ≤ 8, `Save`), ⋯ menu → `Delete sail…` (dialog `Delete this sail?` / `It is removed from this iPhone. Nothing is shared yet.` / `Delete` / `Cancel`), reserved slot for the link row (an empty `VStack` with a `// replays-share slice 5` comment). Env `WW_SCREEN=replay WW_SAIL=0`, `WW_SHEET=edit`, `WW_REPLAY=playing` (player at t = 7 frozen for the screenshot). Tests: `shareItemsAreOnlyPngAndMp4`, `cleanTempRemovesOldMp4`. Screenshots: `detail.png`, `detail-replaying.png`, `edit-sheet.png`, `delete-dialog.png`. PR title: `replays-ios 2/3: replay detail — card, replay, Share (PNG/MP4), boat & sail number, delete`.

**Slice 3 — `cap/replays-ios/3`** (after slice 2 and `W-replays-swift-3`)
What: `GPXImportSheet` — Files picker (multi), `GPXParser` + `SailBuilder` off-main with a spinner, preview (thumbnail + stats line), `Venue` prefilled from the nearest `SavedLocation` within 5 nm else empty, `Boat`/`Sail number`, `Import`; error strings §3; list `+` and the empty-state button both open it; storage footer `N sails · X MB on this iPhone`; `windwatch://replays/<id>` route in `WindWatchApp.onOpenURL` → detail (unknown id → list). Env `WW_SCREEN=import` with the bundled `sail-7Q2K.gpx` preloaded. Tests: `importDedupesSameFile`, `importRejectsShortTrack`, `deepLinkRoutesToDetail`. Screenshots: `import-preview.png`, `import-error.png`, `list-footer.png`. `docs/HANDOFF-OTHER-MACHINE.md`: how to AirDrop the seven GPX files from `docs/sails/data/` to the phone. PR title: `replays-ios 3/3: GPX import (multi-file stitch), storage footer, replays deep link`.

### Slice 1 notes (Claude Code, 2026-12-12)

- **Copy follows §3, not the boards.** The Main row line is `Sat 5 Dec · 53 min · 8.7 kt top` (the board has `3 sails · last Sat 5 Dec`). The empty state is `Nothing recorded yet` with the §3 sentence and a greyed `Import GPX…` (the board's watch-instructions text and "On your cards" footer arrive with replays-record / replays-share). Month headers are `December 2026`, and the list footer is the storage line. The boards' `Shared` / `On this phone` row badges wait for replays-share.
- **Store:** an actor over `<App Group>/WindWatch/sails/` (`SailStore(groupStore:)`). Summary ids are lowercase UUIDs; the track keeps its own `id` (the card's icon seed). `clientId` = SHA-256 of ISO start + fix count (first 16 hex). Corrupt or missing track files are dropped from the index when it loads (`reload()` forces this). `update` trims boat ≤ 24 and sail no ≤ 8, with empty → nil, and rewrites the track so the card shows them. `SailTrack.id/user/boat/no/start/venue` became `var` for that and for the fixtures.
- **Thumbnail:** `SailThumbnail`, the track alone, speed-coloured on the card ground, fitted with 12 % inset into 120 px (the web's list-thumbnail look). It doesn't scale the full card still: at 120 px the card's text would be noise. PNG metadata is stripped like the still.
- **`WW_SAILS=n`** seeds a fresh temporary directory (not the App Group), so screenshots never touch real sails. `WW_SCREEN=replays-empty` is an alias for `replays` with 0 sails. The samples are 7Q2K moved to seven days across Jul–Dec with three venues; boat and sail no are cleared on every third.
- **Navigation:** the Main row and the menu push `MenuRoute.replays` (now native; `ComingSoonView` and `MenuRoute.Destination` are gone, since both placeholders have landed). `SailRoute` / detail and the `windwatch://replays/<id>` route come with slice 2, which needs the detail screen; rows aren't tappable yet.
- **AX sizes:** list rows put the (fixed 56 pt) thumbnail above the text, so titles don't wrap one word per line.
- **Inter:** five static weights from the official v4.1 release (rsms/inter, OFL; license as `apple/Shared/Fonts/OFL.txt`), bundled and registered through `UIAppFonts`. Nothing switches to it yet. The web card's stack puts SF Pro first (Inter is its fallback), so the iPhone card already matches the web in the system font, and the app UI stays SF. This corrects replays-swift 2's PR note that "Inter arrives" for the card.

### Slice 2 notes (Claude Code, 2026-12-12)

- **The detail follows §3 / the hand-off, not every row of `Phone-Replay-Detail`.** That render already shows replays-share's state (Hide start & finish, Headline caption, Shared · Copy, Unshare beside Delete). This slice has the card, `Share`, the `Boat & sail number` row, and `Delete sail…` in the ⋯ menu as §3 says. An empty slot under Share is marked for the link row.
- **Share flow:** tap → the still PNG is written, then the MP4 is made behind a ring over the card (`Making the replay…`, %, `Cancel`), then the system sheet with both files. `SailShare.items` passes only PNG and MP4. Cancel stops the export: `SailReplayExporter` now checks `Task.isCancelled` each frame, cancels the writer and deletes the partial file. Files are `tmp/sail-<id>.{png,mp4}`, removed when the sheet closes; `SailShare.cleanTemp()` sweeps ours older than 1 h at launch. On the simulator: 420 frames in about 15 s, MP4 1.5 MB.
- **`NSPhotoLibraryAddUsageDescription` added**, otherwise iOS hides Save Image / Save Video in the sheet. With it the sheet offers "Save 2 Items". The string says it saves only when you choose Save. Each file is given to the sheet as a `UIActivityItemSource` declaring its UTType. The sheet's header still reads "1 Image and 1 Document"; that's the system's wording for a file URL.
- **Navigation:** `MainView`'s path is a `NavigationPath`. `SailRoute.detail(id)` (WindCore) is pushed from list rows, which now carry a chevron. `WW_SCREEN=replay` opens the list, then the detail for `WW_SAIL` (index, newest first) once the sails load. The deep link maps to the same route in slice 3. Delete pops back to the list.
- **Fixed a launch race:** several screens call `SailLibrary.refresh()` at launch, and with `WW_SAILS` only the first waited for the seeding. Every refresh now awaits it (`concurrentRefreshesAllSeeTheSeed`).
- **Edit sheet:** a `Form` with labelled fields, Boat ≤ 24, Sail number ≤ 8 (typing past the cap is truncated), Cancel / Save. The store trims, caps and rewrites the track, and the detail reloads the card.
- Fixtures: `WW_REPLAY=playing` (card frozen at t = 7), `WW_SHEET=edit|delete`, `WW_SHARE=making` (ring at 42 %), `WW_SHARE=start` (taps Share once loaded: the real export and sheet).

### Slice 3 notes (Claude Code, 2026-12-13)

- **`SailImport` (WindCore) does the work and has no UI.** `prepare(files, locations)` parses each file (`GPXParser`),
  stitches them (`SailBuilder.build(gpx:)`, hide-ends included) and picks the venue: the nearest saved location within
  5 nm of the fixes' mean, never the Current Location row. That location's zone names the day; with none nearby it's
  the phone's zone. `finish` applies the sheet's fields with the edit sheet's caps. The card id is a new 4-character
  web-style id; rows stay keyed by UUID.
- **Errors map to the §3 strings:**
  - no `<trkpt>`, unreadable or truncated XML, or a DTD → `No positions in this file` (`No positions in <name>` when
    several files were picked);
  - too few fixes, no 2-minute moving stretch, or never 100 m from the start → `Too short to be a sail (under 2
    minutes moving)`. Never leaving the dock is a third builder error; it reads as "too short" too.
  - New, because §3 has no string for it: over the parser's 20 MB / 200 000-point caps → `This file is too large to
    import`.

  A truncated file is tested and never crashes.
- **Dedupe is the store's** (start + fix count). Importing the same sail again shows `Already on this iPhone` with
  that sail's title instead of a second row (`SailLibrary.importSail` returns `isNew`).
- **Sheet:** after the Files picker, a spinner (`Reading 3 files…`) while the build runs off the main actor. Then a
  `Form`: thumbnail + `Import 3 files as one sail?` (one file: `Import this sail?`) + `Sat 5 Dec · 53 min · 5.0 nm ·
  8.8 kt`, then Venue / Boat / Sail number and `Import`, which is disabled while Venue is empty. The footer says the
  ends near the dock are left off. The GPX preview's top reads 8.8 kt, where the watch-built 7Q2K reads 8.7: the
  same build the web's `sail-7Q2K-gpx.json` pins.
- **Entry points:** `+` in the list header (BackHeader's title builder), the sync row (now live, with a chevron) and
  the empty state's `Import GPX…`. The picker accepts `com.topografix.gpx` or the `.gpx` extension.
- **Storage footer:** slice 1 already drew `N sails · X MB on this iPhone` under the list; unchanged, screenshot
  `list-footer.png`.
- **Deep link:** `SailLink.resolve` maps `windwatch://replays[/<id>]` to the list or the detail (unknown id → list,
  any case). `MainView.onOpenURL` refreshes, closes the menu sheet and sets the path. It sits in `MainView` because
  that view owns the `NavigationPath`; `WindWatchApp` has none.
- **`CFBundleURLTypes` (`windwatch`, name `$(WW_BUNDLE_PREFIX).windwatch`) is registered now,** or `onOpenURL` never
  fires. app-awareness 2 planned to add the same entry; it will find it there. Its parser returns nil for `replays`,
  so its router must leave `windwatch://replays/…` to this route, or map it to the same place. `simctl openurl`
  brings up iOS's "Open in Wind Watch?" prompt, so the scheme is live. The tap-through is left to the local test day;
  the routing is unit-tested.
- **The seven GPX files are not in `docs/sails/data/`** (it holds `track-*.js` / `viz-*.js`). The handoff note
  (`HANDOFF-OTHER-MACHINE.md` §6 row 12) points at the `build-sails --src` folder. `sail-7Q2K.gpx` is now also a
  WindCore resource (`SailFixtures.gpx7Q2K`) for `WW_SCREEN=import`.
- Fixtures: `WW_SCREEN=import` (list + importer holding `sail-7Q2K.gpx`), `WW_IMPORT=error` (a 90 s track). Tests
  `SailImportTests` (8), including `importDedupesSameFile`, `importRejectsShortTrack`, `deepLinkRoutesToDetail`.
  Screenshots `docs/screenshots/replays-ios/import-preview.png`, `import-error.png`, `list-footer.png`.

## 9. Ship

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/15

Slice 2 PR: https://github.com/henryrose/wind-watch/pull/18

Slice 3 PR: https://github.com/henryrose/wind-watch/pull/23

## Local test day

- Simulator: `WW_FIXTURE=1 WW_SAILS=7` — Main row under the table; tap → list by month; tap a sail → card; tap the card → 14 s replay; Share → PNG and MP4 appear in the sheet (save to Photos, play).
- `WW_SAILS=0` — empty row and empty screen, both lead to Import.
- Device: AirDrop `docs/sails/data/*.gpx` (or the Garmin export) → Files; in the app `+` → pick all files of one day → preview shows one sail → Import; the seven sails appear with correct dates and venues; stats match `wind.watch/replays` for the same days.
- Boat & sail number edit sticks after relaunch; delete removes the row and the file (storage footer drops).
- Safari on the device: `windwatch://replays/<id>` opens the detail (scheme registered by `app-awareness`; until then test via `xcrun simctl openurl`).
