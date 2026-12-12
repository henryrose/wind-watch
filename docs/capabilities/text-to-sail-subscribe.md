# Capability: text-to-sail-subscribe

Queue #7 · repo: wind-watch (`apple/WindWatch`, `apple/WindCore`) · matrix rows: Subscribe (iOS screen, Messages hand-off); Learn how it works (iOS) · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 written in one sitting from `SIGNOFF-2026-12-12.md` §7 (**7a** ship as designed) and §4b (the menu row opens this screen, not Messages). Stage 6 is the hand-off for unattended Claude Code. Depends on `nav-and-menu` (the menu row and placeholder it replaces). `text-to-sail-upcoming` later adds the next-sail block at the top of this screen. No account, no network: the screen is static copy plus one `sms:` URL.

Sources: sign-off §7, canvas board `Phone-Text2Sail` (row y = 19200), `web/text2sail/index.html` (the copy this screen must match: number `(877) 360-6751`, `sms:+18773606751?&body=SAIL`, the fine print, the three steps, the example thread), `web/text2sail/terms.html#commands`, `apple/WindWatch/AboutView.swift` (card styling), `docs/design/web-cleanup/HANDOFF.md` (disclosure rules). Renders of the canvas boards: `docs/design/text-to-sail-subscribe/reference/renders/` (artboards beside them).

## 1. PM · coherence — done 2026-12-12

**What it is.** One screen in the app that does what `/text2sail/` does on the web: the pitch, the white *Text SAIL* button that opens Messages with `SAIL` filled in to the right number, the carrier disclosure, the three steps, and links to the web page, terms and privacy. Subscribing still happens entirely over SMS (text2sail asks for the display name and confirms); the app never knows whether you subscribed.

**Already on main.** Web page with final copy; nothing on iOS; the menu placeholder from `nav-and-menu`.

**Simplest version.** `TextToSailView` with a `ScrollView` of four cards; `Link` to `sms:` for the button (falls back to copying the number when `UIApplication.canOpenURL` is false — iPad / no SIM); copy constants in `WindCore/Copy.swift` so the web and iOS strings are diffed by a test against `web/text2sail/index.html` (the fine print and step texts must be byte-identical).

**Neighbours.** Replaces the `nav-and-menu` placeholder; `text-to-sail-upcoming` 2 inserts `NextSailBlock` at the top and switches the button body to `SAIL J7` when a next sail is known (here the body is always `SAIL`).

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| iOS | belongs | The screen. |
| WindCore | belongs (copy) | Shared strings + the `sms:` URL builder. |
| Web / text2sail / SMS / watchOS | no | Web is the source of the copy; SMS flow unchanged; no joining from the wrist. |

## 3. Design

`Phone-Text2Sail` board. Title `Text to Sail` (large title collapses on scroll). Card 1 — hero: brand tile 36 pt + wordmark `Text to Sail`, `Get on the water together.` 22 Semibold, lead `Sailors in Port Townsend text when they're heading out. You reply to join.` 15 secondary; the button: full-width 52 pt, **white** fill, `ink.inverse` text 17 Semibold `Text SAIL to (877) 360-6751`, glyph `message.fill`; fine print 12 secondary = the web's `.fine` paragraph verbatim: *We'll ask what name other sailors should see, then confirm your subscription. Message frequency varies. Message and data rates may apply. Reply STOP to unsubscribe or HELP for help at any time.* Card 2 — `How it works`: three numbered steps (text verbatim from the web `ol.steps`), `All commands →` link to `https://wind.watch/text2sail/terms.html#commands`. Card 3 — `What you'll receive`: the web's bullets. Card 4 — links: `wind.watch/text2sail`, `Terms`, `Privacy` (Safari). Reserved slot above card 1 for `NextSailBlock` (#6). Dark; Dynamic Type to AX3; the button never truncates (number wraps to a second line at AX sizes).

## 4. Engineer · technical design — done 2026-12-12

- `WindCore/Copy.swift`: `enum TextToSail { static let number = "+18773606751"; static let numberDisplay = "(877) 360-6751"; static func smsURL(body: String = "SAIL") -> URL` (`sms:+18773606751&body=SAIL` — iOS accepts `&body=` after the number; keep the web's `?&body=` form out of the app), `fine`, `steps: [(title, body)]`, `receive: [String]`, `lead`. Test `TextToSailCopyTests` loads `web/text2sail/index.html` via a package resource copy (`Tests/Resources/text2sail-index.html`, refreshed by a `tools/sync-t2s-copy.sh` script that the slice adds and runs; CI fails if the copy drifts: the test strips tags and compares the fine print and the three step bodies).
- `apple/WindWatch/TextToSail/TextToSailView.swift`, `StepRow.swift`; opens via `MenuRoute.textToSail` and the `NudgeRow` (#6). `Link(destination: Copy.TextToSail.smsURL())`; `.onAppear` checks `UIApplication.shared.canOpenURL(URL(string: "sms:")!)` — when false, the button becomes `Copy number` (writes to `UIPasteboard.general`, toast `Number copied`).
- Env: `WW_SCREEN=text2sail`; `WW_NO_SMS=1` forces the copy-number variant.
- `nav-and-menu`'s `ComingSoonView(kind: .textToSail)` deleted.

### Slice plan (branches `cap/text-to-sail-subscribe/<n>`)

1. The screen + shared copy + drift test.

## 5. Security & privacy — done 2026-12-12

| # | Finding | Severity | PM response |
|---|---|---|---|
| 1 | The app hands the user to Messages with a prefilled body; the carrier disclosure must be visible before the tap. | medium | Fine print sits directly under the button, verbatim from the web (same text the CTIA review accepted). Test pins it. |
| 2 | Number hardcoded in the binary. | info | It is public on the web page; not a secret. Accept (no xcconfig needed). |
| 3 | Pasteboard write on the no-SMS path. | low | Only on explicit tap; `UIPasteboard.general.setItems(..., options: [.expirationDate: 60 s])`. |

## 6. Hand-off — status: ready

Common: read repo `CLAUDE.md` "Capability loop", this dossier, `web/text2sail/index.html`. Branch from `main`, one commit, `swift test` and `./build.sh all` green, PR body with acceptance items, tests, screenshots, dossier link; progress row → `pr-open <url>`.

**Slice 1 — `cap/text-to-sail-subscribe/1`** (after `W-nav-and-menu-1` merged)
What: §4 in full, copy per §3 (verbatim from the web page; do not rephrase). `tools/sync-t2s-copy.sh` copies `web/text2sail/index.html` into the test resources; run it and commit the copy. Screenshots (iPhone 18 Pro, `WW_FIXTURE=1 WW_SCREEN=text2sail`): `docs/screenshots/text-to-sail-subscribe/ios-t2s.png`, `ios-t2s-scrolled.png`, `ios-t2s-ax3.png`, `ios-t2s-no-sms.png` (`WW_NO_SMS=1`). Verify by hand on the simulator: tapping the button opens Messages with `SAIL` in the body to `(877) 360-6751` (simulator shows the composer). PR title: `text-to-sail-subscribe 1/1: Text to Sail screen — Text SAIL to Messages, disclosure, three steps, links`.

### Slice 1 notes (Claude Code, 2026-12-12)

- **Lead line:** §3 quotes a lead (`Sailors in Port Townsend text when they're heading out. You reply to join.`) that is not on the web page. §6 says copy must be verbatim from the web, so the screen uses the web's `.lede` ("A text-message list for Port Townsend small-boat sailors. …"). The board's other rewordings ("Opens Messages with SAIL filled in…", the short step bodies) also lose to the web text. The drift test covers the headline, lede, fine print, step titles and bodies, receive bullets, the note, the number and `All commands →`, not only the fine print and step bodies.
- **Drift:** `TextToSailCopyTests` reads the test resource `text2sail-index.html` as §4 asks. `pageCopyIsCurrent` also compares that copy with `web/text2sail/index.html` in the repo, so editing the web page without running `tools/sync-t2s-copy.sh` fails `swift test` (§ local test day). `tools/sync-t2s-copy.sh --check` does the same from the shell.
- **Copy home:** `Copy.TextToSail` lives in `WindCore/TextToSail.swift` (an extension of `Copy`, which is in `Menu.swift`; there is no `Copy.swift`). Steps are `[Step]` structs instead of tuples, so they're `Equatable`. Receive bullets are `{lead, rest}` so the lead can be bold.
- **`canOpenURL(sms:)`** needs the scheme declared: `LSApplicationQueriesSchemes: [sms]` was added to the iOS Info (project.yml). Copy number puts `(877) 360-6751` on the pasteboard, expiring after 60 s, then shows the `Number copied` toast and posts a VoiceOver announcement.
- **Menu:** `MenuRoute.textToSail.destination` is now `.native`. `ComingSoonView` stays for Sail Replays (only its Text to Sail use is gone).
- **Button at AX sizes:** the number is joined with a non-breaking space, and from AX1 the glyph sits above the label, so the number moves to its own line whole.
- **Brand tile:** the web's `text2sail/icons/apple-touch-icon.png` as the asset `TextToSailTile`.
- **Messages check:** `simctl` can't tap, so `xcrun simctl openurl … "sms:+18773606751&body=SAIL"` (the exact `smsURL()` string) was used. It opened the composer with `SAIL` in the body (`ios-t2s-messages.png`). The simulator never resolves the To: chip (no messaging account), so confirming the recipient is left for the device test.
- The board's next-sail block and the four-card layout: the next-sail block is `text-to-sail-upcoming` 2 (its slot is marked in the view). The cards follow §3.

## 9. Ship

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/13

## Local test day

- Simulator: menu → Text to Sail → button opens Messages with the body filled; fine print visible without scrolling at default type; AX3 wraps cleanly.
- Device: send the text; text2sail replies asking for a name (the real flow); nothing in the app changes (by design).
- `swift test` fails if someone edits the web fine print without running `tools/sync-t2s-copy.sh` — try it once.
