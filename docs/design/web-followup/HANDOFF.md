# web-followup — design handoff

*9 Dec 2026 · capability `web-followup` (queue #1) · dossier `docs/capabilities/web-followup.md` · web only.*

Eight small changes on wind.watch: the four items left over from the clean-up, and Text to Sail ahead of the iPhone app on the home page. No new pages, no new data. Everything a visitor can do today stays; the Next-sail line and the sailable nudge are **not** in this capability (they are `text-to-sail-upcoming`, which waits on a text2sail endpoint).

Renders in `reference/renders/`: `Web-Home-T2S-First.png` (desktop), `Web-Phone-T2S-First.png` (390 px, the Chrome-iOS case with the strip), `Web-Replay-NoHeading.png` (`/r/7Q2K/`). Canvas row: "web-followup — Text to Sail first, last clean-up fixes".

## The eight changes

### 1. Banner above the chart: iOS non-Safari only
The "Also on iPhone and Apple Watch — Get it" strip renders **only** on iOS browsers that don't draw Apple's Smart App Banner (Chrome, Firefox, Edge, in-app browsers). Desktop and Safari iOS: nothing above the chart. Rule from `docs/design/web-app-awareness/HANDOFF.md` §1.4, restated: iOS user agent **and not** Safari **and** `localStorage.appStripDismissed` absent or older than 30 days; shown once per page load under the header row and above the H1; ✕ stores the timestamp and collapses the row (200 ms) without reflowing the chart. Markup, as drawn: `card` surface, radius 10, inset 1 px hairline, icon 28, text 14/18 (`Also on iPhone and Apple Watch` Semibold + ` — the 12-hour strip as a complication.` Medium secondary), `Get it` pill, ✕ 32×32 `aria-label="Dismiss for 30 days"`.

### 2. `/r/<id>/`: no "Replay" heading
Remove the heading above the `Replay · 14 s` / `Share` row; the buttons sit directly under the card (16 px gap), then `Open in app →` on the same row at the right, then the provenance line. See `Web-Replay-NoHeading.png`.

### 3. Replays row spacing
`ILCA 7 · sail 212946` — a space on both sides of the middle dot (today it renders `ILCA 7· sail 212946`). Same string in the row's accessible name.

### 4. Sample-conversation image: real alt text
On `/text2sail/`, the sample thread image gets the conversation as its alt text, one line per message, prefixed by speaker (`You: going out 5:30 tomorrow, room for 1` / `Text to Sail: …`). If the thread is longer than ~8 lines, use `alt=""` plus a visually hidden `<ol>` transcript immediately after the image with the same lines. Never empty alt.

### 5. Home page: Text to Sail card first
Under the hourly table, in this order: **Text to Sail card**, then the app card. The Text to Sail card keeps production's body and buttons; its title becomes `Going sailing this week?` (17 px Bold desktop, 16 phone). Body 14/1.45 secondary: *A text-message list for Port Townsend small-boat sailors. When someone's heading out, you get one short text with the time, place, wind and tide, and reply to join. Free.* Buttons: `Text SAIL to (877) 360-6751` (white pill, `sms:+18773606751?&body=SAIL`) · `How it works →` (`/text2sail/`).

### 6. Header action: Text to Sail; app link to the footer
The header's right-hand link becomes `Text SAIL to join a sail →` (12 px Semibold, link colour). `href`: `sms:+18773606751?&body=SAIL` on phones (iOS/Android user agents), `/text2sail/` elsewhere. `iPhone & Watch app →` leaves the header and joins the footer's first line: `Wind Watch · weather data by Open-Meteo.com · iPhone & Watch app` (link to the App Store page). The `HRRR wind · Port Townsend Bay, WA` tagline stays where it is on desktop.

### 7. Nav order
`Forecast · Text to Sail · Sail Replays` on every page (home, `/replays/`, `/r/<id>/`, `/compare.html`, `/privacy.html`, `/text2sail/*`); same styles as today. The footer link row keeps `Sail Replays · Text to Sail · Privacy · Contact`.

### 8. App card to one row (desktop)
`card` surface, radius 10, padding 14/20, one flex row: icon 40 · one sentence (`**Wind Watch for iPhone and Apple Watch.** The same forecast as a watch-face complication, the now readout a glance away, up to 12 saved spots. Free.`, 14/19 `ink.body`, bold lead in white) · QR 96 · `Get it on the App Store` pill (14 px Bold). Wraps to two rows under ~900 px. Phone: icon 36 · one shorter sentence (`The forecast as a watch-face complication. Free.`) · `Get it` pill. The complication drawing and the `on the watch face` / `scan on your iPhone` captions are removed; `/ios` keeps redirecting.

## Removed
The desktop/Safari banner (1); the "Replay" heading (2); the app card's second row, complication drawing and captions (8); `iPhone & Watch app →` from the header (6). App Store links on the home page after this: the footer link and the card button — two.

## Not changed
The chart, table, 48 h / 7 d, °F/°C, the compare link in the chart title row, every URL, the Text to Sail landing page beyond its image alt text, iOS, watchOS, SMS.

## Acceptance
- [ ] Desktop and Safari iOS: nothing between the header row and the H1; Chrome iOS shows the strip once, ✕ hides it for 30 days without moving the chart.
- [ ] Home page has exactly two App Store links (footer, card button); none in the header.
- [ ] Header action reads `Text SAIL to join a sail →`; `sms:` on phones, `/text2sail/` on desktop.
- [ ] Nav is `Forecast · Text to Sail · Sail Replays` on all six page types.
- [ ] Text to Sail card (titled `Going sailing this week?`) is the first card under the table; app card second and one row tall at ≥ 900 px.
- [ ] `/r/<id>/`: no heading above the Replay/Share row.
- [ ] `/replays/` row: `ILCA 7 · sail 212946`.
- [ ] `/text2sail/` sample image has the transcript as alt text (or hidden `<ol>`), never empty.
- [ ] `cd web && node --test` green; `test/site.test.js` updated for the new order and labels.

## Suggested prompt for Claude Code
> Read `docs/design/web-followup/HANDOFF.md` and `docs/capabilities/web-followup.md`. On branch `cap/web-followup/1`, implement the eight changes in `web/` (shared chrome lives in `lib/pages.js`, `site.css`, `tools/build-site.mjs`; the strip logic in `app.js`). Update `test/site.test.js` for the acceptance list, run `cd web && node --test`, screenshot `/`, `/replays/`, `/r/7Q2K/`, `/text2sail/` at 1280 and 390 (Chrome-iOS UA for the strip) into `docs/screenshots/web-followup/`, compare with `reference/renders/`, add a `progress.md` entry, commit with the attribution lines, and open the PR titled `web-followup 1/1: Text to Sail first, last clean-up fixes`.
