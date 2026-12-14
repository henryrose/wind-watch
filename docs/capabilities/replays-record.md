# Capability: replays-record

Queue #12 · repo: wind-watch (`apple/WindWatchWatch`, `apple/Shared`, `apple/WindCore`, `apple/WindWatch`) · matrix rows: record a sail on the watch (GPS 1 s), stop/auto-pause, sync to the iPhone, Sailing workout in Health · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 written in one sitting from `SIGNOFF-2026-12-12.md` §12 with Henry's override **12a yes — HealthKit** (`HKWorkoutSession(.sailing)` so GPS runs with the wrist down and the sail lands in Health as a workout). Defaults accepted: **12b** manual Stop (hold to confirm) plus an auto-pause *prompt* after 10 min under 0.5 kt, never an auto-stop; **12c** raw fixes stay on the watch and phone, only the trimmed `SailTrack` ever leaves the device (via #9); **12d** sync by `WCSession.transferFile`, no iCloud. Stage 6 is the hand-off for unattended Claude Code. Depends on `replays-ios` (the `SailStore` it syncs into) and `replays-swift` (the `SailBuilder` that turns fixes into a sail).

Sources: sign-off §12, canvas row **replays-record** (y = 22400: `Watch-Record-Spec`, `Watch-Record-Idle`, `-Recording`, `-Paused`, `-Stopped`, `-Synced`, `Phone-Sync-Rows`), `apple/WindWatchWatch/RootView.swift` (TabView pages strip/now/settings, `WW_PAGE`), `StripView.swift`, `SettingsView.swift`, `apple/Shared/LocationSync.swift` (existing `WCSession` use), `apple/project.yml` (entitlements, usage strings; no HealthKit yet), `WindCore/AppGroupStore.swift`, `web/tools/build-sails.mjs` (session window, trims), `docs/design/DESIGN-HANDOFF.md` (watch tokens).

## 1. PM · coherence — done 2026-12-12

**What it is.** A fourth page on the watch, left of the strip: Start, a live readout (speed, heading, elapsed, distance, top, tacks), hold-to-stop, a gentle "still sailing?" prompt when the boat has sat still for ten minutes, a Saved screen, and a sail that appears on the iPhone's Sail Replays list without anyone touching the phone. Recording is a HealthKit Sailing workout, so the watch keeps GPS alive with the wrist down and the sail shows in Health and Fitness like any other workout.

**Already on main.** Watch app with three pages and App Group cache; `LocationSync` already activates `WCSession` for the location list (reuse its delegate, do not create a second session). Nothing for workouts, recording, or file transfer. No HealthKit entitlement.

**Simplest version.** One `SailRecorder` actor on the watch (workout session + `CLLocationManager` 1 Hz → append-only fixes file), one page with four states, one transfer on stop, one receiver on the phone that runs `SailBuilder` and inserts into `SailStore`. No live complication, no race timer, no watch-side list.

**Neighbours.** After `replays-ios` 1 (store) and `replays-swift` 3 (builder). `replays-share` then uploads the synced sail from the phone like any other. Not in scope: a Recording complication / Live Activity, sharing from the watch, voice notes, start-line timer, auto-start.

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| watchOS app | belongs | The Record page, the recorder, the transfer. |
| iOS app | belongs (small) | Receiver, sync rows in the list, "waiting on your watch" state. |
| WindCore | belongs | `SailRecording` file format, `RecordingStats` (live tacks/distance), fixtures. |
| Complications | no | Unchanged this round. |
| Web / Worker / text2sail / SMS | no | — |

## 3. Design

Canvas row **replays-record** is the contract; renders already committed in `docs/design/replays-record/reference/renders/*.png` (artboards beside them). Key values, 46 mm (416 × 496 px at 2×):

- **Page order** Record · Strip · Now · Settings; the strip remains the launch page (`RootView` default selection unchanged). Page dot count becomes four.
- **Idle**: status `Record` 22 px Semibold; 176 px green (`bft.3`, `#3FC2A0`) disc, `Start` Rounded Heavy 40, halo 10 px at 18 % alpha; under it `Last sail Sat 5 Dec` / `53 min · 5.0 nm · 8.7 kt` 24 px (secondary / body). No last sail → `No sails yet` / `Start when you leave the dock`.
- **Recording**: status `● Recording` green; speed Rounded Heavy 92 + `kn` 30 secondary; `hdg 214°  up 11:21` 28 Semibold; `1.3 nm · top 7.9 · 4 tacks` 24 secondary; bottom pill 300 × 64 `Hold to stop` — hold 1.5 s, red (`#FF453A` at 28 %) fills left → right, release early cancels and the fill snaps back. Always-on dims to speed + elapsed only. Crown does nothing here.
- **Paused?** (amber status): `Under 0.5 kn for 10 minutes.` 28 Semibold, `Still sailing, or back at the dock?` 24 secondary, `Keep recording` (green pill), `Stop and save` (card pill). Shown once per still period; haptic `.notification`. Recording continues underneath while it is up.
- **Saved**: `Sat 5 Dec · 11:04`, three tiles TIME / DIST / TOP (Rounded Heavy 36 + unit 18), `16 tacks · 1 gybe`, sync line — `Saved on watch · syncing when iPhone is near` (dashed ring) or `✓ On your iPhone` (green) — `Done` → idle. Haptic `.success` on save.
- **Permission denied** (HealthKit or Location): idle page with the Start disc greyed and `Allow Health and Location in Settings to record` 22 px.
- **iPhone list sync rows** (`Phone-Sync-Rows`): `Syncing from your watch…` + `Sat 5 Dec · 53 min · 1.2 MB · about 20 s` (spinner); `Synced 2 min ago` / `Tap to sync now`; `1 sail waiting on your watch` / `Open Wind Watch on the watch with your iPhone nearby` (amber); GPX rows unchanged.

## 4. Engineer · technical design — done 2026-12-12

### 4.1 WindCore (`Sources/WindCore/Sails/`)

- `SailRecording.swift` — the on-disk raw format, append-only NDJSON so a crash loses at most one second: header line `{"v":1,"id":"<uuid>","start":"<ISO>","tz":"America/Los_Angeles"}` then one line per fix `[t_offset_s, lat, lon, kt|null, heading|null, hacc_m]`. `SailRecording.Writer` (buffered, `fsync` every 10 s and on pause/stop), `.Reader` → `[SailBuilder.Fix]`. Lives in the watch's App Group `recordings/<id>.ndjson` until acked by the phone, then deleted.
- `RecordingStats.swift` — pure, incremental: distance (haversine, fixes with `hacc ≤ 30 m` only), top speed (3-fix median to drop GPS spikes), elapsed, tacks/gybes so far (same heading-change rule as `estimateTurns`, evaluated on a 20 s window), `stillSince: Date?` (speed < 0.5 kt). Tested against the 7Q2K raw fixture: final stats within 2 % of `SailBuilder`'s.
- `SailStore` (from #8) gains `insert(fromRecording:)` = `Reader` → `SailBuilder.build` → `insert(track, source: .watch)`; `pendingFromWatch: Int` and `lastSync: Date?` persisted in `index.json` for the sync rows.
- Fixtures: `WW_PAGE=record WW_STATE=idle|recording|paused|stopped|synced|denied` on the watch (recorder replaced by `FakeRecorder` playing the 7Q2K fixes at 60×); on the phone `WW_SYNC=syncing|synced|waiting`.

### 4.2 Watch (`apple/WindWatchWatch/Record/`)

- `SailRecorder.swift` — `@Observable` on the main actor, owns `HKHealthStore`, `HKWorkoutSession` (`activityType: .sailing`, `locationType: .outdoor`), `HKLiveWorkoutBuilder` (for the Health entry; we do not read heart rate), `CLLocationManager` (`desiredAccuracy: kCLLocationAccuracyBestForNavigation`, `activityType: .otherNavigation`, `allowsBackgroundLocationUpdates` is implied by the workout session on watchOS), `SailRecording.Writer`, `RecordingStats`. States `.idle(last: SailSummary?) / .requesting / .recording / .pausedPrompt / .saving / .saved(summary, synced: Bool) / .denied(reason)`. `start()` requests `HKHealthStore.requestAuthorization(toShare: [.workoutType()], read: [])` and location when-in-use (watch uses the phone's grant when paired; ask anyway), then begins the session. `stop()` ends the session, `builder.finishWorkout` with `HKWorkoutActivityType.sailing`, total distance as `HKQuantity(.meter)`, then hands off to `SyncSender`.
- Hold-to-stop: a `DragGesture(minimumDistance: 0)` + 1.5 s `Task.sleep`; progress drives the red fill; `WKInterfaceDevice.current().play(.click)` at commit.
- Auto-pause prompt: when `stats.stillSince` passes 600 s, present `.pausedPrompt` once; `Keep recording` resets `stillSince`; `Stop and save` = `stop()`. `.notification` haptic.
- Crash recovery: on launch, any `recordings/*.ndjson` without a `.done` marker and without a live session is offered on the Saved screen (`Recovered sail · Sat 5 Dec`) with `Save` / `Discard`.
- `RecordPageView.swift`, `RecordIdleView`, `RecordingView`, `PausedPromptView`, `SavedView`, `DeniedView`; `RootView` adds the page at index 0 with the strip still selected by default; `WW_PAGE=record`.
- `SyncSender.swift` — on `.saved`: `WCSession.default.transferFile(url, metadata: ["id", "start", "bytes"])`; `didFinish fileTransfer` with no error → write `.done` marker, delete the ndjson, flip the Saved screen to `✓ On your iPhone`. Retry remaining files on `activationDidComplete`, `sessionReachabilityDidChange` and app foreground. Shares the delegate in `apple/Shared/LocationSync.swift` (rename to `PhoneWatchSession` and route by message kind).

### 4.3 iPhone (`apple/WindWatch/Sails/`)

- `SyncReceiver` in `PhoneWatchSession`: `session(_:didReceive file:)` → copy to `tmp`, `SailStore.insert(fromRecording:)` (off-main, `SailBuilder`), post `.sailsDidChange`, `lastSync = now`; a malformed file is logged and discarded (no crash, counted as a failed sync shown as `Couldn't read a sail from your watch`). `pendingFromWatch` comes from the watch via `updateApplicationContext(["pending": n])`.
- Sync rows in `SailsListView` per §3; `Tap to sync now` sends `sendMessage(["sync": true])` so the watch retries.

### 4.4 Project (`apple/project.yml`, run `./build.sh gen`)

- Watch app target: capability `com.apple.developer.healthkit` (+ `healthkit.access: []`), `WKBackgroundModes: [workout-processing]`, `NSHealthShareUsageDescription: "Wind Watch saves each recorded sail as a Sailing workout."`, `NSHealthUpdateUsageDescription` same text, `NSLocationWhenInUseUsageDescription` (exists) + `NSLocationAlwaysAndWhenInUseUsageDescription: "Recording a sail needs your position while the workout runs."`. iOS app target: HealthKit entitlement too (required for a watch extension that uses it), same strings. Entitlements files per target under `apple/Config/`; nothing machine-specific.
- `docs/HANDOFF-OTHER-MACHINE.md`: enable HealthKit on both App IDs in the developer portal before the next TestFlight; App Review note text: *"Recording uses HealthKit only to run a Sailing workout session so GPS stays active with the wrist down; the app writes that workout and reads nothing."*

### 4.5 Tests

- `WindCoreTests/SailRecordingTests`: writer/reader round trip; a truncated last line is dropped, not fatal; `RecordingStats` vs `SailBuilder` on the 7Q2K raw fixes (distance ±2 %, same tack count ±1, top within 0.3 kt); `stillSince` fires after 600 s of < 0.5 kt and resets.
- `SailStoreTests`: `insert(fromRecording:)` produces a trimmed track (first point ≥ 100 m from raw start), sets `source: .watch`, increments nothing when the same recording id arrives twice.
- Watch/phone sync is manual (device) — see Local test day; the simulator pair test is documented but not asserted.

### 4.6 Slice plan (branches `cap/replays-record/<n>`)

1. WindCore: `SailRecording`, `RecordingStats`, store import, fixtures, tests. Project: entitlements, usage strings, background mode.
2. Watch: Record page (all states, fixtures, hold-to-stop, prompt, recovery) on `FakeRecorder` + real `SailRecorder`.
3. Sync: `PhoneWatchSession` refactor, `SyncSender`, `SyncReceiver`, phone sync rows, handoff doc.

## 5. Security & privacy — done 2026-12-12

| # | Finding | Severity | PM response |
|---|---|---|---|
| 1 | HealthKit access scope creep. | medium | Share `workoutType` only, read set empty; entitlement `healthkit.access` empty (no clinical). Test asserts the authorization request's read set is empty. |
| 2 | Raw 1 Hz fixes include the dock and home mooring. | high | Raw files never leave the watch/phone pair (`transferFile` is device-to-device, encrypted by the system); phone deletes the ndjson after `SailBuilder` runs; only the trimmed `SailTrack` is stored (12c). Test in §4.5. |
| 3 | Workout saved to Health carries the route? | low | We do not add an `HKWorkoutRoute` (no `HKWorkoutRouteBuilder`), so Health holds duration/distance only. Documented in DESIGN.md §Sails. |
| 4 | Background location prompt wording. | low | Strings in §4.4 say exactly what happens; the watch asks only when Start is tapped. |
| 5 | Recovered recordings could be stale personal data. | low | Recovery offers `Discard`; files older than 7 days are discarded automatically on launch. |

## 6. Hand-off — status: ready

Common: read repo `CLAUDE.md` "Capability loop", this dossier, the renders in `docs/design/replays-record/reference/renders/`, `replays-ios.md` §4.1 (store), `replays-swift.md` §4.1 (`SailBuilder.Fix`). Branch from `main`, one commit, `swift test` and `./build.sh all` green, PR body with acceptance items, tests, screenshots, dossier link; progress row → `pr-open <url>`.

**Slice 1 — `cap/replays-record/1`** (after `W-replays-ios-1` and `W-replays-swift-3` merged)
What: `SailRecording` writer/reader, `RecordingStats`, `SailStore.insert(fromRecording:)` + `pendingFromWatch`/`lastSync`, `SailFixtures.rawFixes7Q2K`; tests §4.5; `project.yml` entitlements/usage strings/background mode for both targets (§4.4), `./build.sh gen`, commit the regenerated project; `docs/design/replays-record/HANDOFF.md` (copy §3 of this dossier); `docs/HANDOFF-OTHER-MACHINE.md` HealthKit paragraph + App Review note. Verify: `swift test`; `./build.sh all` (simulator builds need no HealthKit provisioning). PR title: `replays-record 1/3: raw recording format, live stats, store import, HealthKit entitlements`.

**Slice 2 — `cap/replays-record/2`** (after slice 1)
What: `SailRecorder` (real) and `FakeRecorder` (fixture) behind one protocol; `RecordPageView` and the five state views per §3 with exact copy; `RootView` page at index 0, four dots, default selection still the strip; hold-to-stop gesture; auto-pause prompt; crash recovery on launch; `WW_PAGE=record WW_STATE=…`. Tests: `holdToStopCancelsOnEarlyRelease` and `promptFiresOnceAtTenMinutes` on the view model with a fake clock. Screenshots (Series 12 46 mm, `WW_FIXTURE=1 WW_PAGE=record`): `docs/screenshots/replays-record/watch-idle.png`, `watch-recording.png`, `watch-paused.png`, `watch-saved.png`, `watch-synced.png`, `watch-denied.png`; compare with `docs/design/replays-record/reference/renders/` in the PR. PR title: `replays-record 2/3: the Record page — start, live readout, hold to stop, auto-pause prompt, saved`.

**Slice 3 — `cap/replays-record/3`** (after slice 2)
What: rename `LocationSync` → `PhoneWatchSession` (one `WCSessionDelegate`, routes location list, `pending` context, file transfers); `SyncSender` on the watch (transfer, retry triggers, `.done` marker, delete after ack); `SyncReceiver` on the phone (`insert(fromRecording:)`, errors); sync rows in `SailsListView` per §3 with `WW_SYNC=syncing|synced|waiting`; `Tap to sync now`. Tests: `PhoneWatchSession` message routing with a fake session; receiver discards a malformed file without throwing. Screenshots: `phone-sync-syncing.png`, `phone-sync-waiting.png`. `docs/DESIGN.md` §Sails: one paragraph on the recording → sync → store path and what Health receives. PR title: `replays-record 3/3: watch → iPhone sync over WatchConnectivity, sync rows`.

### Slice 1 notes (Claude Code, 2026-12-13)

- **Sync state lives in `sails/sync.json`, not `index.json`.** §4.1 says to persist `pendingFromWatch` / `lastSync` "in
  `index.json`", but the index is a plain JSON array of rows and the watch extension may read it. A sidecar keeps that shape
  (tested). API: `SailStore.syncState()`, `setPendingFromWatch(_:)`; `insert(fromRecording:)` stamps `lastSync`.
- **Duplicates are caught by recording id.** `SailSummary.recordingId` (optional, so older indexes still decode) holds the
  header id. A second file with the same id returns the first row and changes nothing (same bytes, same count). The
  existing clientId dedupe still applies underneath.
- **The raw file is deleted whether or not the build succeeds** (§5 #2). A file that doesn't parse throws `badHeader`;
  a recording that never left the dock throws `neverLeftTheDock`, like any other source.
- **Tacks need the wind.** Heading alone can't tell a tack from a gybe. `RecordingStats` counts turns with
  `estimateTurns`' rule, streamed: each turn is evaluated once the 10 s after it have arrived, and the total equals the
  batch count exactly (tested). With `windFrom` (slice 2: the forecast's direction at the start) it splits them: bow
  through the wind = tack, stern = gybe, neither = other. On 7Q2K with 110° that gives **16 tacks, 1 gybe, 3 other**,
  the watch's own 16 + 1. Without wind, `tacks`/`gybes` are nil and the screens should show `≈ <turns> tacks`. Without
  wind, `insert(fromRecording:)` stores no maneuvers, and the card shows ≈ 20.
- **7Q2K live vs builder:** 5.027 nm vs 5.03, top 8.7 vs 8.7, 20 turns vs ≈ 20, elapsed within 1 s.
- **`SailFixtures.rawRecording7Q2K` / `rawFixes7Q2K`**: the untrimmed recording now ships in WindCore's resources
  (`sail-7Q2K-raw.json`, 84 KB) for `FakeRecorder`, with accuracy set to 5 m.
- **Writer:** each line reaches the file at once (an app crash loses nothing); `fsync` every 10 s of recording and on
  `sync()` / `close()`. Numbers are fixed-precision (lat/lon 6, kt 2, heading 1, t 1, hacc 1).
- **Project:** the entitlements are added to the existing per-target files (`WindWatch/WindWatch.entitlements`,
  `WindWatchWatch/WindWatchWatch.entitlements`), not new files under `apple/Config/`. The complications extension gets
  nothing. The regenerated `project.pbxproj` is unchanged (entitlements and Info keys live in their own files).
  Simulator builds sign nothing, so `./build.sh all` passes without HealthKit provisioning.
- **Left for slice 2:** the `DESIGN.md` line that no `HKWorkoutRoute` is written (§5 #3), together with the recorder that
  doesn't write one.
- **Conflict to settle with replays-share 5 (Henry):** 12c says only the trimmed `SailTrack` leaves the device.
  replays-share 2's server hides the ends itself and expects the full recording (its slice-2 notes). Under 12c the
  phone uploads the trimmed track, and the server trims it again: about 100 m shorter at each end, never less private.
  Following 12c unless told otherwise.

### Slice 2 notes (Claude Code, 2026-12-13)

- **The state machine is in WindCore** (`Sails/RecordModel.swift`, `@Observable`, clock-injected), so the two named tests
  and recovery run under `swift test`. The watch draws `phase` and supplies the engine. Behind `RecordEngine`:
  - `SailRecorder` (watch target): the HealthKit workout and CoreLocation;
  - `FixtureRecordEngine` (WindCore): plays the 7Q2K fixes at 60×.
  The model, not the engine, writes the NDJSON, so both engines produce the same file.
- **Saved marker:** on save the model writes `<id>.saved` (the summary) and `last.json` (the idle page's Last sail line).
  Recovery offers an `.ndjson` that has neither `.saved` nor slice 3's `.done` beside it. Recovery is therefore
  exact: a saved-but-unsynced sail is never offered again.
- **No distance in Health.** §4.2 says to finish the workout "with total distance as `HKQuantity(.meter)`". HealthKit has no
  sailing distance type, and adding one (paddle sports, rowing) would widen the share set beyond `workoutType` (§5 #1).
  The deprecated `HKWorkout(…totalDistance:)` initialiser would duplicate the builder's workout. So the workout carries
  time only. `RecordEngine.stop(distanceMeters:end:)` keeps the distance in the signature in case HealthKit adds a type.
  `docs/DESIGN.md` §14 says so. **Effect on the device test:** Health shows the duration, not the distance.
- **Fixes over 30 m horizontal accuracy are dropped in the engine**, as Watch-Record-Spec "Session" says. `RecordingStats` keeps its own filter.
- **The wind for tack/gybe** is the forecast's `hero.dirFrom` at Start, so Saved reads `16 tacks · 1 gybe` with a
  forecast and `≈ 20 tacks` without one. The fixture uses 110°.
- **Prompt rule:** it fires the first time `isStill()` holds while recording, then not again until the boat moves
  (`stillSince` cleared) or Keep recording resets the period. Recording continues under the prompt, and Stop and save works from it.
- **Fixture states** beyond §4.1's list:
  - `recovered` (the crash offer);
  - `empty` (No sails yet);
  - `playing` (60× playback from the start, for poking at the flow);
  - `WW_HOLD=0.4` draws the stop pill 40 % filled, as in the render.
  The recording screenshot is frozen at 11:20 elapsed (fix t ≤ 681 s).
- **Sizes** are artboard px ÷ 2, as on the other watch pages. Paused lead 14 / body 12, Saved turns and sync line 12.
  The single-line body fits on 46 mm where the render wraps it.
- Not done here (slice 3): the transfer, `.done`, and `markSynced` being called.

### Slice 3 notes (Claude Code, 2026-12-13)

- **Decisions in WindCore** (`Sails/WatchSync.swift`, tested). The app's `PhoneWatchSession` only moves values
  between WatchConnectivity and these pieces:
  - `route(context:/message:/fileMetadata:)`;
  - `SyncSender` over a `RecordingTransport` protocol (the session on the watch, a fake in tests);
  - `SyncReceiver`;
  - `Row` (the list's sync row text).
- **Keys:**
  - watch → phone context `sailsPending` (Int) + `sailsSending` (JSON `Sending`: id, start, tz, seconds, bytes);
  - phone → watch message `sailsSyncNow`;
  - file metadata `kind: recording`, `id`, `start`, `bytes`, `windFrom`.
  The location list keeps its own context key (`locations`). The two directions' contexts never mix.
- **Wind for tacks on the phone:** `RecordedSail` gains `windFrom` (optional, so older `.saved` files still decode). It
  travels in the file's metadata, so the phone's `SailBuilder` splits tacks from gybes the way the watch's Saved
  screen did.
- **After the ack** the watch deletes the `.ndjson` and the `.saved`, and keeps an empty `<id>.done`. `last.json` keeps
  the idle page's "Last sail". A failed transfer stays queued for the next retry trigger.
- **Venue on the phone:** the nearest saved location within 5 nm of the first fix (`SailImport.nearestVenue`, as for
  GPX), else the selected location's name. Boat and sail number are empty; they can be edited on the detail.
- **Syncing row:** WatchConnectivity hands the phone only a finished file, so `Syncing from your watch…` comes from the
  watch's context (`sailsSending`), not from progress. `about 20 s` assumes about 60 KB/s, rounded up to 10 s.
  A failure row `Couldn't read a sail from your watch` / `Tap to sync now` shows when the last failure is newer than the
  last arrival. Syncing and waiting rows take no tap; synced and failed rows send `sailsSyncNow` when the watch is
  reachable.
- `WW_SYNC=syncing|synced|waiting|failed` (with `WW_SAILS`) holds the row state in memory. Screenshots:
  `phone-sync-syncing.png`, `phone-sync-waiting.png`, plus `phone-sync-synced.png`.
- **Not verifiable here:** a real transfer. That needs the device pair (Local test day). The simulator pair can also
  run it, but it is not asserted.

## Local test day

- Simulator pair (iPhone 18 Pro + Series 12 paired): watch `WW_FIXTURE=1 WW_PAGE=record WW_STATE=recording` shows the readout; `WW_STATE=paused` the prompt; phone `WW_SAILS=3 WW_SYNC=syncing` the sync row.
- Device (the real test): start on the watch at the dock; allow Health and Location; walk/sail; wrist down for a minute — speed keeps updating when you look again; sit still 10 min → prompt; hold to stop → Saved; open Wind Watch on the iPhone nearby → the sail appears in Sail Replays within a minute, card looks right, dock trimmed; Health app shows a Sailing workout with the right duration and distance and no route map.
- Force-quit the watch app mid-recording, relaunch → recovery offer; `Discard` removes it.
- Battery: note %/hour in `progress.md` after the first real sail.

## 9. Ship

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/21

Slice 2 PR: https://github.com/henryrose/wind-watch/pull/24
Slice 3 PR: https://github.com/henryrose/wind-watch/pull/27

