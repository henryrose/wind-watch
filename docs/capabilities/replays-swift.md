# Capability: replays-swift

Queue #3 · repo: wind-watch (`apple/WindCore`) · matrix rows: Sail card still + 14 s replay on iOS (parity with `web/lib/sailcard.js`) · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 written in one sitting from `SIGNOFF-2026-12-12.md` §3 (all defaults accepted: port the card into WindCore as a Canvas, replay drawn frame-by-frame from the same `frameAt` model, MP4 via AVAssetWriter, reference-tested against the web's SVG). Stage 6 is the hand-off for unattended Claude Code. Nothing in this capability needs the network or an account.

Sources: sign-off §3, `docs/design/sail-replays/HANDOFF.md` §1–2 (card anatomy, replay timing), `reference/sail-card-still-1080.svg`, `reference/sail-replay-1080.mp4`, `web/lib/sailcard.js` (`cardSVG`, `frameAt`, `trimEnds`, `speedColor`, `wrap`), `web/tools/build-sails.mjs` (`estimateTurns`, stitching), `web/sails/7Q2K/sail.json`; the uncompiled Swift already on main: `apple/WindCore/Sources/WindCore/Sails/SailTrack.swift`, `SailReplayExporter.swift`, `UI/SailCard.swift`, `Tests/WindCoreTests/SailCardTests.swift`, `Resources/sail-7Q2K.json`.

## 1. PM · coherence — done 2026-12-12

**What it is.** The Sail card (1080 × 1080 still) and its 14 s replay drawn natively in Swift from the same `sail.json` shape the web serves, so the iOS list, detail screen, share sheet and (later) the watch all show the one card. No new product surface: this is the engine `replays-ios` renders and `replays-share` uploads from.

**Already on main.** `SailTrack` (Codable for the detail shape incl. `Shore`), `SailCard` (Canvas, shore port done, `text`/`put` helpers), `SailReplayExporter` (`stillPNG()`, `export(to:)` H.264 1080²), nine tests in `SailCardTests` incl. `replayMatchesReference` and a snapshot gated by `WW_SAIL_SNAPSHOT`. **None of it has been compiled.** The first slice is therefore "make it build and make the tests pass", not "write it".

**Simplest version.** One pure `SailCardModel` (geometry, ramp, tiles, counters at time *t*) that both `SailCard` (Canvas) and the exporter draw from; the exporter renders the same view at 1080 pt via `ImageRenderer` for each frame. Reference parity is checked numerically against the web's `frameAt` output exported to JSON, not pixel-by-pixel.

**Neighbours.** Feeds `replays-ios` (#8, the screens), `replays-share` (#9, upload uses `SailTrack`; the phone's own PNG/MP4 for the share sheet comes from here), `replays-record` (#12, the watch writes raw fixes; this package turns them into a `SailTrack` via `SailBuilder`). No dependency on anything else; this is the first Apple slice `/loop` should pick.

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| WindCore (Swift package) | belongs | Everything: model, Canvas, exporter, builder, tests. |
| iOS app | no changes here | Screens are `replays-ios`. |
| watchOS | no | The watch never draws the card in this round. |
| Web / Worker / text2sail / SMS | no | The web already has the card; parity is tested, not shared. |

## 3. Design

`docs/design/sail-replays/HANDOFF.md` §1 (anatomy: username + boat class, track hero, six stat tiles, Beaufort ramp on the track, trimmed ends, shore wash) and §2 (replay: 14 s, ease-in-out progress, boat dot with 0.45 opacity trail, counters step with the dots, tiles fill in order). Reference renders `reference/renders/Sail-Card.png`, `Sail-Card-Replay.png`. The Swift card must be indistinguishable from the SVG still at 1080² apart from font hinting; Inter is bundled in the app (`replays-ios` slice 1 adds the font files; until then tests run with the system font and compare geometry, not glyphs).

## 4. Engineer · technical design — done 2026-12-12

### 4.1 Package layout (`apple/WindCore/Sources/WindCore/Sails/`)

- `SailTrack.swift` — as on main. Add `SailTrack.Point` helpers (`kt`, `heading`, `lat`, `lon`) and `static func load(fixture:)` for tests/previews.
- `SailCardModel.swift` — **new, pure.** `init(track:, size: 1080)` → `bounds` (lat/lon → pt projection with the 0.08 inset the web uses), `polyline: [CGPoint]`, `segmentColors: [Color]` (ramp per point speed, same thresholds as `speedColor`), `tiles: [Tile]` (title, value, unit, order), `header` (user, boat, sailNo, date line), `shorePaths: [Path]`. `func frame(at t: Double) -> Frame` ports `frameAt`: `t ∈ 0…14`, eased progress, `visibleSegments`, `boat: CGPoint`, `trail`, `counters` (distance, elapsed, tacks, gybes, top so far — step function on the dots), `tileVisibility`. Deterministic; no Date().
- `SailCard.swift` (move from `UI/` into `Sails/`) — Canvas that draws a `Frame`; `SailCard(track:, t: Double? = nil, style: .still | .replay)`; `nil` t = the still (everything visible, no boat).
- `SailReplayPlayer.swift` — `TimelineView(.animation)` wrapper that drives `t` over 14 s, loops on tap-to-replay, exposes `isPlaying`; honours Reduce Motion by showing the still with a Play button that steps in 2 s jumps.
- `SailReplayExporter.swift` — `stillPNG(track) -> Data` and `exportMP4(track, to: URL) async throws` through `ImageRenderer` at scale 1 on a 1080 pt view, 30 fps × 14 s = 420 frames into `AVAssetWriter` H.264, `AVVideoProfileLevelKey` high, target < 2.5 MB. Runs off the main actor; progress callback for the share sheet.
- `SailBuilder.swift` — **new, pure.** `build(fixes: [Fix], start: Date, tz: TimeZone, venue:, boat:, sailNo:, user:) -> SailTrack`: port of `build-sails.mjs` — `sessionWindow(lo: 2, hi: 15, span: 120)`, drop the first 10 s, `trimEnds(100 m)`, `estimateTurns` (tacks/gybes), stats (nm, elapsed, top, avg moving, max gust placeholder `nil`), `man` list, `pts` at 1 Hz downsampled to ≤ 20 000. Used by GPX import (#8c) and watch sync (#12). `Fix = (t: TimeInterval, lat, lon, kt: Double?, heading: Double?)`.
- `GPXParser.swift` — **new.** `XMLParser` over `<trkpt lat lon><time><ele>`; speed derived from consecutive fixes when the file has none; multiple `<trkseg>` and multiple files stitch through `SailBuilder` (same rule as the web tool: drop each file's first 10 s, then one session window).

### 4.2 Parity tests (`Tests/WindCoreTests/`)

- `Resources/sail-7Q2K.json` stays the fixture. Add `Resources/sail-7Q2K-frames.json`: web `frameAt` at t = 0, 3.5, 7, 10.5, 14 exported once by a new `web/tools/export-frames.mjs` (visible segment count, boat x/y in 1080 space, counters, tile visibility). Test: Swift `frame(at:)` matches each within 0.5 pt / exact counters.
- `Resources/sail-7Q2K.gpx` + `Resources/sail-7Q2K-raw.json` (the raw fixes the web build used, exported by `export-frames.mjs --raw`): `SailBuilder` reproduces the fixture's `stats` within 0.01 and the same `man` count; `GPXParser` + `SailBuilder` end to end produce the same.
- Existing tests kept: ramp, compass, trimEnds, words, countersStepWithDots, geometryFitsTheBand, shore decode/project, noShoreIsFine, snapshot (`WW_SAIL_SNAPSHOT=1` writes `docs/screenshots/replays-swift/still-1080.png` on macOS via `ImageRenderer`).
- `SailReplayExporter` test on macOS: exports an MP4 to a temp URL, asserts `AVAsset` duration 14 ± 0.1 s, 1080 × 1080, size < 2.5 MB. Skipped when `ProcessInfo.environment["CI"]` is set.

### 4.3 Compatibility

`SailTrack` decoding tolerates the web's optional fields (`shore`, `wind`, `est`, `still`, `video`, `user`) and the upload shape from `replays-share` §4.3 (no `id`). Nothing in `WindCore` imports UIKit; `ImageRenderer`/AVFoundation code is `#if canImport(AVFoundation)` so `swift test` on macOS and the watch target both build.

### 4.4 Slice plan (branches `cap/replays-swift/<n>`)

1. Compile what exists, extract `SailCardModel`, pass the current tests (`swift test`, `./build.sh all`).
2. `SailReplayPlayer` + exporter via `ImageRenderer`, frame-parity fixtures and tests, `export-frames.mjs`.
3. `SailBuilder` + `GPXParser` with the raw/GPX fixtures.

## 5. Security & privacy — done 2026-12-12

| # | Finding | Severity | PM response |
|---|---|---|---|
| 1 | GPX files are untrusted XML: external entities / billion-laughs. | medium | `XMLParser.shouldResolveExternalEntities = false`; cap input at 20 MB and 200 000 trkpts before parsing; test with a 1 MB entity-expansion GPX that must fail fast. |
| 2 | `SailBuilder` keeps raw fixes in memory; the card must not leak the dock position. | low | `trimEnds(100 m)` is applied inside `build` and is not optional; `SailTrack` never carries the untrimmed array (test asserts first point ≥ 100 m from the raw start, same as the server test in `replays-share`). |
| 3 | Exported MP4/PNG go to the share sheet; metadata could carry location. | low | `ImageRenderer` output has no EXIF; the `AVAssetWriter` gets no `AVMetadataItem`s. Test checks the PNG has no `eXIf` chunk. |

## 6. Hand-off — status: ready

Common: read repo `CLAUDE.md` "Capability loop", this dossier, `docs/design/sail-replays/HANDOFF.md` §1–2. Branch from `main`, one commit, `cd apple/WindCore && swift test` and `cd apple && ./build.sh all` green, PR body with acceptance items, tests, screenshots, dossier link; progress row → `pr-open <url>`.

**Slice 1 — `cap/replays-swift/1`**
What: get the Sails code compiling in all three targets. Move `UI/SailCard.swift` to `Sails/SailCard.swift`; extract `SailCardModel` (§4.1) so `SailCard` only draws a `Frame`; fix whatever the compiler finds in `SailTrack`, `SailReplayExporter` (wrap AVFoundation in `#if canImport`), `SailCardTests`; add `SailTrack.load(fixture:)`; a `#Preview` for the still at 1080 and at 360 pt. Keep every existing test name green; add `modelIsDeterministic` (two inits → equal polylines) and `stillHasNoBoat`. Verify: `swift test`; `./build.sh all` (the watch target must still link WindCore). Screenshot: run the snapshot test with `WW_SAIL_SNAPSHOT=1` and commit `docs/screenshots/replays-swift/still-1080.png`; compare by eye with `docs/design/sail-replays/reference/renders/Sail-Card.png` in the PR. PR title: `replays-swift 1/3: SailCardModel + compiling Sails package`.

**Slice 2 — `cap/replays-swift/2`**
What: `SailReplayPlayer` (§4.1, Reduce Motion path), exporter through `ImageRenderer` (`stillPNG`, `exportMP4` with progress), `web/tools/export-frames.mjs` (writes `apple/WindCore/Tests/WindCoreTests/Resources/sail-7Q2K-frames.json` and `sail-7Q2K-raw.json` from `web/sails/7Q2K`; document in `web/README.md`), tests `frameMatchesWebAtFiveTimes`, `exporterProducesFourteenSeconds` (skip on CI), `pngHasNoExif`. Verify: `swift test`; `./build.sh ios`. Attach the exported MP4 as `docs/screenshots/replays-swift/replay-1080.mp4` (< 2.5 MB). PR title: `replays-swift 2/3: replay player, PNG/MP4 export, frame parity with the web`.

**Slice 3 — `cap/replays-swift/3`**
What: `SailBuilder` and `GPXParser` (§4.1), fixtures `sail-7Q2K.gpx` (generate from the raw fixes with `export-frames.mjs --gpx`), tests `builderReproducesFixtureStats`, `gpxEndToEnd`, `gpxRejectsEntityExpansion`, `builderNeverKeepsTheDock`, `twoFilesStitchIntoOneSession`. Verify: `swift test`. No screenshots. PR title: `replays-swift 3/3: SailBuilder + GPX parser (port of build-sails.mjs)`.

### Slice 1 notes (Claude Code, 2026-12-12)

- Stage 1's "none of it has been compiled" was out of date: on `main` the Sails code already built in the package and its nine tests passed (197 in all). The slice became the restructure and the new items.
- `SailCardModel` already existed (inside `SailTrack.swift`, as `SailCardModel(_ track)` with `frame(at:) -> SailFrame`). It moved to `Sails/SailCardModel.swift` with `SailCardLayout`; `SailTrack.swift` keeps the track, `SailProjection` and `SailMath` (which `SailBuilder` will reuse in slice 3). The model is now `Equatable` and precomputes `segmentKt` (mean speed per segment), so `SailCard` does no maths beyond drawing a `SailFrame`.
- Kept the existing API `SailCard(model:, time: = 14)` rather than §4.1's `SailCard(track:, t:, style:)`: the still is `time == 14` (the last frame), which already has no boat, so a `style` would just repeat that. `replays-ios` builds a model once and reuses it across frames, which `init(track:)` would hide.
- `SailTrack.load(fixture:)` reads from WindCore's own bundle, so `sail-7Q2K.json` (66 KB) is now in `Sources/WindCore/Resources` too (same precedent as `payload-reference.json`); `fixtureCopiesMatch` keeps the two copies equal.
- `WW_SAIL_SNAPSHOT=1` writes `docs/screenshots/replays-swift/still-1080.png`; any other value is still treated as a directory. Against `reference/renders/Sail-Card.png`: same layout, words, track colours, dots, trace and five tiles; the Swift still also draws the baked NOAA shore, which the render predates (HANDOFF §1 "Shoreline"). Glyphs are the system font until `replays-ios` 1 bundles Inter.

### Slice 2 notes (Claude Code, 2026-12-12)

- Parity follows the web's real `frameAt`, which is linear (no easing) with no trail. §2 of the design and §4.1 here mention ease-in-out and a 0.45-opacity trail, but neither the web nor the reference MP4 has them, and the 6 s frame of `replay-1080.mp4` matches `reference/sail-replay-1080.mp4` (same track drawn, boat, live line, playhead, counters, dots). Adding them would break parity; not done.
- `export-frames.mjs` writes `sail-7Q2K-frames.json` (boat index **and** its 1080-px position, heading, live line, top, dots, counters, furniture) and `sail-7Q2K-raw.json`. The raw file is the parsed `docs/sails/data/track-2026-12-05.js` (already in the repo), i.e. what `build-sails.mjs` trims, as `{start, dur, pts[lat, lon, kt, hdg, t, nm], man, max, dist, wind}`. `fromSailJS` is now exported from `build-sails.mjs`. A web test fails when either fixture is stale.
- PNG metadata: Apple's encoders (`NSBitmapImageRep`, and `UIImage.pngData()`) add an `eXIf` chunk (colour space and pixel size only). `SailPNG.strippingMetadata` drops `eXIf`/`tEXt`/`iTXt`/`zTXt`/`tIME` from every PNG the exporter returns, and from the snapshot too. `pngHasNoExif` caught it.
- The exporter stays on the main actor (`ImageRenderer` requires it) and yields after each frame; `exportMP4(to:progress:)` reports 0…1 and `export(to:)` remains as the no-progress form. The bitrate dropped from 1.6 to 1.2 Mbit/s for the < 2.5 MB target (7Q2K: 1.2 MB). `endSession` at 420/30 makes the file exactly 14.0 s. The writer gets no metadata items; the test checks `asset.metadata` is empty and there's no audio track.
- `SailReplayPlayer(model:autoplay:onPlayingChange:)`: tap plays 14 s on a `TimelineView(.animation)`, then back to the still; tap again replays. Reduce Motion: a Play / Next button steps 0, 2 … 14 s, then back to the still.

### Slice 3 notes (Claude Code, 2026-12-12)

- **Two entry points, as on the web**, not one `build(fixes:)`.
  - `build(recording:meta:)` = `fromSailJS` + `publish`, for the watch. No session window and no settle: a recording's start and stop are deliberate.
  - `build(gpx:meta:window:)` = `fromGPX` + `publish`: settle each file, then one session window, ±3 s derived speed and course, 2 s thinning, held top.
  - A `Recording` carries the watch's own `dur` / `max` / `dist` when it has them. They win, as `fromSailJS` uses `S.dist`: the stored 2 s fixes sum to 5.027 nm against the watch's 5.04, which is outside the 0.01 tolerance. When absent they're computed. A missing `kt`/`heading` is derived.
- **Parity is exact, not within 0.01.** The recording path reproduces `sail-7Q2K.json` (stats, `pts` byte for byte, `topBefore`, `lat0`). The GPX path reproduces `sail-7Q2K-gpx.json`, which is the web's own publish of the GPX: ≈ 20 tacks, start 19:04:19 after settle. Rounding uses JS `Math.round` (half up).
- **Dock never kept:** a track that never gets 100 m from its first fix throws `neverLeftTheDock`. The web's `trimEnds` draws it whole; the Swift builder refuses, so a card can never show only where the boat lives. Above 20 000 points (the upload cap) `pts` are thinned evenly.
- **GPX security:** any `<!DOCTYPE` / `<!ENTITY` is refused before parsing, case-insensitively. A GPX never needs a DTD, so internal entity expansion never starts either. `shouldResolveExternalEntities = false` is set too. Inputs are capped at 20 MB and 200 000 `trkpt` (abort while parsing). The 1 MB billion-laughs file fails in a few ms. Namespaced tags, fractional-second times, several segments and untimed points are handled.
- `export-frames.mjs` now also writes `sail-7Q2K.gpx` and `sail-7Q2K-gpx.json` on every run (no separate `--gpx` flag), so `--check` and `test/export-frames.test.js` cover them. `build-sails.mjs` exports `fromGPX`.

## 7. Engineer · verify

Slice 1: `swift test` 200 green (new: `modelIsDeterministic`, `stillHasNoBoat`, `fixtureCopiesMatch`); snapshot written and compared by eye. `./build.sh all` green (iOS app and watch app both link WindCore with the Sails files).

Slice 2: `swift test` (new: `frameMatchesWebAtFiveTimes`, `pngHasNoExif`, `pngStripKeepsImageChunks`, `playerStepsAndTiming`, `exporterProducesFourteenSeconds` — 420 frames in ~5 s); `./build.sh all`; `replay-1080.mp4` 14.0 s, 1080², 1.2 MB; 6 s frame compared with the reference MP4.

Slice 3: `swift test` 232 green (new `SailBuilderTests`: `builderReproducesFixtureStats`, `gpxEndToEnd`, `gpxRejectsEntityExpansion`, `gpxLimitsAndShapes`, `gpxCapsTrackPoints`, `builderNeverKeepsTheDock`, `twoFilesStitchIntoOneSession`, `recordingWithoutSummaryComputesIt`); `./build.sh all` green.

## 8. Engineer · regression

Slice 1: server 133 + typecheck, web 95 green.

Slice 2: server 133 + typecheck, web 97 green (+2 `export-frames.test.js`), `build-site.mjs --check` clean.

Slice 3: server 147 + typecheck, web 101 green (`export-frames.test.js` covers the two new fixtures), `build-site.mjs --check` clean.

## 9. Open the PR

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/9

Slice 2 PR: https://github.com/henryrose/wind-watch/pull/11

Slice 3 PR: https://github.com/henryrose/wind-watch/pull/16

## Local test day

- `cd apple/WindCore && swift test` — all Sails tests green; `WW_SAIL_SNAPSHOT=1 swift test --filter SailCardTests` regenerates the still.
- Open `docs/screenshots/replays-swift/still-1080.png` next to `docs/design/sail-replays/reference/renders/Sail-Card.png`: same layout, same colours on the track, same six tiles.
- QuickTime: `replay-1080.mp4` plays 14 s, boat follows the track, counters step, matches `reference/sail-replay-1080.mp4`.
- Nothing visible in the apps yet; the screens arrive with `replays-ios`.
