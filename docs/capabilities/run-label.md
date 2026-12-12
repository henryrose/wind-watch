# Capability: run-label

Queue #5 · repo: wind-watch (`apple/WindCore`, `apple/WindWatch`, `web/`) · matrix rows: Run label explained (web tooltip + tap popover — shipped; iOS popover — missing); About and `/compare` carry the same two sentences · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 written in one sitting from `SIGNOFF-2026-12-12.md` §5 (default wording accepted). Stage 6 is the hand-off for unattended Claude Code. No dependencies; small.

Sources: sign-off §5, `web/app.js` (`runLabelHtml`, `runHint`, `setRunPop`, `#run-pop`), `web/compare.html#reading`, `apple/WindWatch/HeaderView.swift` (trust line), `apple/Shared/*TrustLineView*` / `WindCore/UI/TrustLineView.swift`, `WindCore/Trust.swift` (`TrustLine` strings), `AboutView.swift` model paragraph, canvas board `Phone-Main-Catchup` (run-label popover). Renders of the canvas boards: `docs/design/run-label/reference/renders/` (artboards beside them).

## 1. PM · coherence — done 2026-12-12

**What it is.** "HRRR 17Z" in the trust line gets a dotted underline on iOS and a tap popover with the same two sentences the web already shows, in the forecast's local time: *HRRR is NOAA's 3 km hourly wind model. 17Z is the model run that started at 17:00 UTC (10 am PST). "as of" is when this device last got new data.* The sentence is generated from the run, so RRFS and NBM read correctly too. The web keeps what it has; the one web change is making `runHint` the single source of the text (exported from `lib/derive.js`) so the web tests pin the wording and the Swift `Copy.runHint` is tested against the same fixture strings.

**Already on main.** Web: `<abbr class="run-label">` with `title`, tap/Enter popover with the sentence and a `What's a model run? →` link; `/compare.html#reading`. iOS: nothing; About has a longer paragraph whose last two sentences say the same thing.

**Simplest version.** `Copy.runHint(run:tz:)` in WindCore (pure), a `RunLabelPopover` (`.popover` with `.presentationCompactAdaptation(.popover)`) anchored to the run text inside the trust line, the trust line split into pre-run / run / post-run `Text`s so only the run is tappable.

**Neighbours.** `nav-and-menu` moves the paragraph to `Copy.modelParagraph`; this capability's last two sentences must equal `runHint` for the current run (test). Watch: the trust line on the Now page is not tappable; unchanged (rule: no explanatory UI on the watch).

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| iOS | belongs | Underline + popover. |
| Web | belongs (tiny) | Move `runHint` to `lib/derive.js`, add fixture strings test. |
| watchOS | no | By rule. |

## 3. Design

`Phone-Main-Catchup` board: run text in the trust line gets a 1 px dotted underline in the trust colour at 60 %; tap → popover 280 pt wide, 12 pt padding, 15 pt body in `ink.body`, link `What's a model run? →` 15 pt `accent`, arrow up to the label. One popover at a time; tap outside dismisses. VoiceOver: the run is a button `HRRR 17Z, what this means`; the popover text is read on open. Reduce Transparency: solid `card` background.

## 4. Engineer · technical design — done 2026-12-12

- **Web** `lib/derive.js`: `export function runHint(forecast, tz)` moved from `app.js` (same output); `app.js` imports it. Test `lib/derive.test.js`: for the reference payload the hint equals the fixed string with `17Z`/`17:00 UTC`/`10 am PST`; an RRFS run says `RRFS is NOAA's 3 km hourly wind model.`; an NBM-only slot still names the live run (the label never says NBM); DST case (`now` in July) prints `PDT`. Write `fixtures/run-hints.json` (`[{run, model, tz, now, text}]`, 4 cases) from the web test so Swift reads the same file.
- **WindCore** `Copy.swift`: `static func runHint(model: ForecastModel, runUTCHour: Int, tz: TimeZone, at: Date) -> String` (format the local time with `h a` lowercase and the zone abbreviation `tz.abbreviation(for:)`). Test `CopyTests.runHintMatchesWebFixtures` reads `fixtures/run-hints.json` (add to package resources).
- **iOS** `RunLabelPopover.swift` in `apple/WindWatch/`; `TrustLineView` (shared) gains an optional `runTapTarget: (String, () -> Void)?` — on iOS the header passes it, on watch it stays `nil` and nothing changes. The underline is drawn with `.underline(pattern: .dot, color:)`. `@State isRunPopoverShown`. Popover content: `Text(Copy.runHint(...))` + `Link("What's a model run? →", destination: https://wind.watch/compare.html#reading)`.
- Env: `WW_POPOVER=run` opens it on launch for the screenshot.
- About: after `nav-and-menu`, assert `Copy.modelParagraph.hasSuffix(Copy.runHintGeneric)` where the generic form uses `"HRRR 15Z"`; if `nav-and-menu` has not merged yet, the test reads the literal in `AboutView` — order the slices so it has (see row deps).

### Slice plan (branches `cap/run-label/<n>`)

1. Web `runHint` export + fixtures; WindCore `Copy.runHint` + test; iOS popover.

## 5. Security & privacy — done 2026-12-12

| # | Finding | Severity | PM response |
|---|---|---|---|
| 1 | None beyond an outbound link to `wind.watch/compare.html`. | info | Accept. |

## 6. Hand-off — status: ready

Common: read repo `CLAUDE.md` "Capability loop", this dossier. Branch from `main`, one commit, `cd web && node --test`, `swift test`, `./build.sh all` green, PR body with acceptance items, tests, screenshots, dossier link; progress row → `pr-open <url>`.

**Slice 1 — `cap/run-label/1`** (after `W-nav-and-menu-1` merged, for `Copy.modelParagraph`)
What: §4 in full. Fixture strings exactly: HRRR 17Z PST → `HRRR is NOAA's 3 km hourly wind model. 17Z is the model run that started at 17:00 UTC (10 am PST). "as of" is when this device last got new data.` Screenshots: `docs/screenshots/run-label/ios-popover.png` (`WW_FIXTURE=1 WW_POPOVER=run`), `ios-underline.png`, `ios-popover-ax3.png`. Web: no visual change; `node --test` count goes up by ≥ 4. PR title: `run-label 1/1: iOS run-label popover; runHint shared through fixtures/run-hints.json`.

### Slice 1 notes (Claude Code, 2026-12-12)

- **The example's local time is wrong.** 17:00 UTC in December is **9 am PST**, not 10 am. The fixture keeps the dossier's sentence but with the correct time (`2026-12-12T17:00Z` → `9 am PST`). The other three cases: HRRR 15Z PDT (the reference payload's run), RRFS 12Z PDT, and HRRR 00Z, where the local time is 4 pm the previous day.
- **Fixture shape:** `{about, cases: [{model, runAt, tz, run, text}]}`. It uses the run's ISO time instead of `now`, because the hint depends only on the run (PST/PDT follows the run's date). `model` is the payload's model string. Both tests also check that `runLabel` gives `run`.
- **Device vs page:** the web keeps "this page" (§1: "The web keeps what it has"). `runHint(forecast, tz, {subject: 'device'})` gives the iPhone wording the fixture pins, so one function produces both. A test pins the web default.
- **NBM:** the dossier asks that an NBM-only slot still name the live run. The hint has no per-slot input; the label is `forecast.run`, so a web test checks that the 7-day reference payload (with `extended`) says HRRR and never NBM. `ForecastModel` has no NBM case in Swift, so the Swift hint can't say NBM either.
- **Swift signature:** `Copy.runHint(model:runAt:tz:)` instead of `runUTCHour:at:`. The run's `Date` gives the UTC hour and the PST/PDT abbreviation for the run itself. About: `Copy.asOfSentence` is the last sentence of both `modelParagraph` and the hint (`modelParagraphEndsLikeTheHint`). That replaces a `runHintGeneric` constant, because the paragraph doesn't name a run hour.
- **Trust line:** `TrustLineView(runLabel: (Text) -> AnyView)`. When it's set and the line names the run, the line is split into before / run / after. The after part keeps the NBM run's amber and the suffix. The run gets `.underline(pattern: .dot)` in the line colour at 60 %. The watch and the widgets pass nothing and keep one `Text` (`TrustRunSplitTests`).
- **Popover:** `.popover` + `.presentationCompactAdaptation(.popover)`, solid `card` background (no material, so Reduce Transparency changes nothing). It is 280 pt at the default size, and the 15 pt text grows with Dynamic Type via `@ScaledMetric`, widening up to 360 pt. Popovers don't inherit the trust line's `lineLimit(1)` reset or the root's type-size override, so both are set explicitly. The link uses the About link colour `#9BB7D4` (Tokens has no `accent`), with the §3 wording `What's a model run? →`. The board's "About the models" and "this phone" lose to §3 and §1.
- VoiceOver: the run is a button labelled `HRRR 15Z, what this means`. The rest of the line stays readable as one label. Not walked with VoiceOver in the simulator.

## 9. Ship

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/12

## Local test day

- Simulator: tap `HRRR 17Z` in the header → popover with the two sentences and a working link; tap outside closes; VoiceOver reads it as a button.
- Web `localhost:8080/web/?fixture=1`: hover and tap still work, same text as iOS.
