# Capability: text-to-sail-upcoming

Queue #6 · repos: wind-watch (`server/`, `web/`, `apple/WindCore`, `apple/WindWatch`) · matrix rows: Hear about new sails (web home line, iOS Next sail card); List upcoming (iOS); Sailable-wind nudge → Text to Sail (web — shipped; iOS — missing) · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 written in one sitting from `SIGNOFF-2026-12-12.md` §6 (defaults accepted: **6a** nudge = sustained 7–20 kn for ≥ 2 daylight hours in the next 48 h, one nudge, earliest window; **6b** nudge goes to `/text2sail/` on web and the Text to Sail screen on iOS; **6c** next sail shown up to 7 days out). Stage 6 is the hand-off for unattended Claude Code. Depends on `t2s-endpoints` (`GET /v1/sails/next` through the Worker) and `text-to-sail-subscribe` (the iOS screen the card lives on) — see row deps. text2sail itself needs no change here.

Sources: sign-off §6, `docs/capabilities/t2s-endpoints.md` §4.1 (`next-sail` shape: `{startsAt, place, spotsOpen, windSummary, code}` or 204) and §4.2 (Worker route `/v1/sails/next`, KV `t2s:next`), `web/app.js` (§C7 nudge block, `sailableWindow` from `lib/derive.js` with `minHours = 3`), `web/text2sail/index.html` (the card), `web/lib/pages.js` (home T2S card from `web-followup`), canvas boards `Phone-Main-Catchup` (sailable nudge), `Phone-Text2Sail` (next-sail block), `Web-Home-T2S-First`. Renders of the canvas boards: `docs/design/text-to-sail-upcoming/reference/renders/` (artboards beside them).

## 1. PM · coherence — done 2026-12-12

**What it is.** Two small things that put the next sail where people already look. (1) The next sail, from the nameless endpoint, on the web home Text to Sail card (`Next sail Thu 3 pm · Point Hudson · 2 spots`) and at the top of the iOS Text to Sail screen, up to 7 days out; nothing when there is none. (2) The sailable-wind nudge the web already shows (`Looks sailable Thu afternoon · 12–15 kn W · see who's going →`) on iOS too, under the forecast summary, pointing at the Text to Sail screen; and the web's threshold aligned to the sign-off (2 h, not 3).

**Already on main.** Web nudge (`sailableWindow`, Port Townsend only, hidden for horizon/old states); home T2S card static copy; `web/text2sail/` page. Worker: `/v1/sails/next` arrives with `t2s-endpoints` 2. iOS: nothing.

**Simplest version.** `NextSail` Codable + `WindClient.nextSail()` (ETag, 204 → nil, cached 10 min in the App Group with the forecast), `SailableWindow` port of `sailableWindow` to WindCore, one `NudgeRow` under `NowBlock`, one `NextSailBlock` on the Text to Sail screen; web `app.js` fetches `/v1/sails/next` once per load and fills a `<p class="next-sail">` in the card.

**Neighbours.** `text-to-sail-subscribe` builds the screen; this adds the block at its top and the nudge that leads to it. `nav-and-menu`'s Text to Sail subtitle uses the same `NextSailProvider`. Not here: outing cards (#10 skipped), joining from the app (SMS composer does it, #7).

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| Web | belongs | Next-sail line on the home card and on `/text2sail/`; nudge threshold to 2 h. |
| iOS | belongs | Nudge row + next-sail block + client. |
| Worker | no change | Route from #2. |
| watchOS | no | Rule: nothing explanatory, no joining from the wrist. |
| text2sail / SMS | no | Endpoint from #2. |

## 3. Design

- **Web home card** (`Web-Home-T2S-First`): under the card title, one 15 px line `Next sail Thu 3 pm · Point Hudson · 2 spots open` (`· open sail` when `spotsOpen` is null, `· full` when 0), secondary colour; absent (no reserved height) when 204. On `/text2sail/` the same line sits above the `Text SAIL` button, 17 px. Times in the viewer's local zone, day name within 6 days else `Sat 20 Dec`.
- **iOS nudge** (`Phone-Main-Catchup`): 44 pt row under `NowBlock`, above the chart's section header? **No** — the rule is nothing above the chart; the nudge sits under the forecast summary line *below* the chart, where the web has it (§C7). Text 15 Regular `Looks sailable Thu afternoon · 12–15 kn W` + `see who's going →` in `accent`; glyph `sailboat` 16 pt. Tap → Text to Sail screen. Hidden when: not the default location, state horizon or old, no window.
- **iOS next-sail block** (`Phone-Text2Sail`): card at the top of the screen, `NEXT SAIL` 12 Semibold caps secondary, `Thu 3 pm · Point Hudson` 20 Semibold, `2 spots open · 12–15 kn W expected` 15 secondary (wind line omitted when null), button `Text SAIL to join` which opens Messages with body `SAIL J7` (code from the endpoint) — the body rule is `text-to-sail-subscribe`'s. No next sail → the block is absent and the pitch leads.

## 4. Engineer · technical design — done 2026-12-12

- **Web** `lib/derive.js`: `sailableWindow` default `minHours = 2` (update the existing tests' expectations; add one that a 2 h window now qualifies and a 1 h one does not). `lib/next-sail.js`: `formatNextSail(next, now, tz) -> string | null`; `app.js`: `fetch(API_BASE + '/v1/sails/next')` with `If-None-Match`, 204/404/network error → remove the line; fills `#next-sail` on the home card (`lib/pages.js` template gets the empty `<p id="next-sail" class="next-sail" hidden>`) and on `/text2sail/` (same id). Fixture: `?fixture=1` reads `fixtures/t2s/next-sail.json` (from #2 slice 4); `?next=none` forces 204. Tests: `formatNextSail` cases (open/full/null spots, today/tomorrow/day/date, local zone), the template contains the slot.
- **WindCore**: `NextSail.swift` (Codable, `startsAt: Date`, `place`, `spotsOpen: Int?`, `windSummary: String?`, `code`), `WindClient.nextSail() async throws -> NextSail?` (`204 → nil`, ETag in `AppGroupStore` key `t2s.next`, 10 min TTL, failures return the cached value or nil — never block the forecast), `SailableWindow.swift` (port of `sailableWindow`; `lo 7, hi 20, minHours 2, within 48`, daylight from `Twilight`), `Copy.nudge(window:)` → `Looks sailable Thu afternoon · 12–15 kn W`, `Copy.nextSailLine(next, now, tz)`. `NextSailProvider` protocol from `nav-and-menu` gets its real implementation (`ForecastSession.nextSail`).
- **iOS**: `NudgeRow.swift` under the summary in `MainView`; `NextSailBlock.swift` inserted at the top of `TextToSailView` (from #7); tap → `MenuRoute.textToSail`. Env: `WW_NEXT_SAIL=none|thu|full|open|far` (fixture variants), `WW_NUDGE=1|0` (force / suppress).
- Tests: `SailableWindowTests` against the same payload cases the web tests use (write `fixtures/sailable-cases.json` from the web test: 5 cases with `now` and expected `from/to/lo/hi/text`), `NextSailTests` (decode, 204, cache fallback via URLProtocol stub), `Copy.nextSailLine` cases mirroring the web's `formatNextSail` (shared `fixtures/next-sail-lines.json`).
- Compatibility: `WindClient` change is additive; the watch never calls `nextSail()`.

### Slice plan (branches `cap/text-to-sail-upcoming/<n>`)

1. Web: `minHours 2`, `formatNextSail`, the line on home + `/text2sail/`, fixtures.
2. iOS: `NextSail`, `SailableWindow`, nudge row, next-sail block, menu subtitle.

## 5. Security & privacy — done 2026-12-12

| # | Finding | Severity | PM response |
|---|---|---|---|
| 1 | The next-sail line tells any visitor when and where a small group meets. | medium | Accepted in `t2s-endpoints` §5 S1 (nameless, place as typed, no organiser). Same data, no new exposure. |
| 2 | iOS fetch adds a second request to the Worker per launch. | low | Cached 10 min with ETag; failures silent. Accept. |
| 3 | `code` in the app composer body. | info | Not a secret (#2 S1); joining still needs a known number. Accept. |

## 6. Hand-off — status: ready

Common: read repo `CLAUDE.md` "Capability loop", this dossier, `t2s-endpoints.md` §4.1–4.2. Branch from `main`, one commit, suites green, PR body with acceptance items, tests, screenshots, dossier link; progress row → `pr-open <url>`.

**Slice 1 — wind-watch web — `cap/text-to-sail-upcoming/1`** (after `W-t2s-endpoints-4` merged, for the fixtures)
What: §4 Web. Exact line formats: `Next sail Thu 3 pm · Point Hudson · 2 spots open` / `· 1 spot open` / `· open sail` / `· full`; same day → `Next sail today 3 pm · …`; tomorrow → `tomorrow 3 pm`; ≥ 7 days → not shown (endpoint already caps at 14; the client caps at 7 per 6c). Write `fixtures/next-sail-lines.json` and `fixtures/sailable-cases.json` from the tests. Regenerate static pages (`node tools/build-site.mjs`). Screenshots: `docs/screenshots/text-to-sail-upcoming/web-home-next-sail-1280.png`, `web-t2s-next-sail-390.png` (iframe), `web-home-nudge-2h.png` (`?fixture=1&now=<a 2 h window case>`). Verify: `cd web && node --test`. PR title: `text-to-sail-upcoming 1/2: next-sail line on the home card and /text2sail/; nudge threshold 2 h; shared fixtures`.

**Slice 2 — wind-watch iOS — `cap/text-to-sail-upcoming/2`** (after slice 1, `W-text-to-sail-subscribe-1` and `W-nav-and-menu-1` merged)
What: §4 WindCore + iOS. Copy exactly as §3. Tests listed in §4 against the shared fixtures. Screenshots (iPhone 18 Pro, `WW_FIXTURE=1`): `ios-nudge.png` (`WW_NUDGE=1`), `ios-main-no-nudge.png` (`WW_NUDGE=0`), `ios-t2s-next-sail.png` (`WW_SCREEN=text2sail WW_NEXT_SAIL=thu`), `ios-t2s-full.png` (`WW_NEXT_SAIL=full`), `ios-t2s-none.png` (`WW_NEXT_SAIL=none`), `ios-menu-subtitle.png` (`WW_SCREEN=menu WW_NEXT_SAIL=thu`). `CLAUDE.md` commands block: add the env hooks. Verify: `swift test`; `./build.sh all`. PR title: `text-to-sail-upcoming 2/2: iOS sailable nudge, next-sail block, menu subtitle (shared thresholds and copy)`.

### Slice 1 notes (Claude Code, 2026-12-13)

- **The shipped `/v1/sails/next` body is `{when, tz, place, spotsOpen, windSummary, code}`** (`t2s-endpoints` §4.1,
  `fixtures/t2s/next-sail.json`), not `startsAt` as §4 here says. The web reads `when`; slice 2's `NextSail` should
  decode `when` too. `code` is a number (`7` → `SAIL J7`).
- **The line uses the viewer's zone** (§3), not the body's `tz`. `fixtures/next-sail-lines.json` has a London case
  next to the same sail in LA to pin it.
- **The nudge text moves to the §1/§3 form,** `Looks sailable Thu afternoon · 12–15 kn W · see who's going →`.
  The web said `(12–15 kn W) — see who's going →` before. One form, so `fixtures/sailable-cases.json` can hold the
  text for both clients.
- **The home slot is in `web/index.html`,** next to the card title. The home Text to Sail card isn't built from
  `lib/pages.js` (that `t2sCard` is the `/replays/` card), so no template change. `/text2sail/` gets the slot above the
  SAIL number block, a `next-sail.js` module and `../config.js`. `tools/sync-t2s-copy.sh` re-copied the page into the
  WindCore test resource, and `TextToSailCopyTests` still pass.
- **Fixture mode** (`?fixture=1`, or no `apiBase`) reads `fixtures/t2s/next-sail.json` and, unless `?now=` is given,
  formats it two days before its own time (→ `Next sail Sun 2:30 pm · Boat Haven · 2 spots open`). `?next=none` is
  the 204 path.
- **`?state=fresh` now keeps the fresh tier when `?now=` is also given.** On the reference payload, every 2 h-only
  window is on day 2, where the data would read `old`, so the `web-home-nudge-2h` screenshot needs it
  (`?fixture=1&state=fresh&now=2026-10-22T17:30:00Z`). It's a verification aid only, and README says so.
- **ETag** is stored in `localStorage` `ww.nextSail`. A 204 clears it; 404, 5xx, bad JSON and network errors hide the line.
- **Screenshots** (Playwright, dark): `docs/screenshots/text-to-sail-upcoming/web-home-next-sail-1280.png`,
  `web-t2s-next-sail-390.png` (390 px iframe), `web-home-nudge-2h.png`
  (`Looks sailable this afternoon · 8–9 kn N`, a window the 3 h rule skipped).

### Slice 2 notes (Claude Code, 2026-12-13)

- WindCore: `NextSail` (decodes `when`, with or without fractional seconds), `NextSailCopy` (clock, spots, `when`, `line`, block `title`), `NextSailStore` (one file `t2s-next.json` in the App Group directory holding ETag + body + fetchedAt; 10 min TTL; 304 keeps, 204/404 clears, any failure returns the cache). A file beside the forecast cache rather than an `AppGroupStore` key, so the forecast store's format is untouched.
- `SailableWindow.find` ports web `sailableWindow` with its own `dayFraction` and future-only `relativeTimePhrase` (web semantics: nights belong to the day before; `this`/`tomorrow`/`Thu`). All 8 `sailable-cases.json` and 12 `next-sail-lines.json` cases pass.
- `ForecastSession.nextSail` (refreshed on foreground, iPhone only; the watch never asks) and `ForecastSession.sailableWindow` (default location, numbers shown, not old). `WW_NUDGE=1` uses the window from now, else from the fixture start.
- Next-sail block: the sail's `windSummary` is a full sentence from text2sail (`Wind SW 9 g14 kt, flood til 6:40, sunset 7:02.`), so it sits on its own 15 pt secondary line under `2 spots open` rather than joined as `· 12–15 kn W expected`; omitted when null. Title capitalises the day word (`Tomorrow 3 pm · Point Hudson`). The join button is hidden with `WW_NO_SMS`/no Messages, like the hero's.
- Menu subtitle passes `NextSailCopy.when` → `Next sail tomorrow 3 pm` / `Next sail Thu 3 pm`.

## Local test day

- text2sail `/sim`: seed an active outing 2 days out with 2 spots; `curl -s localhost:8787/v1/sails/next` shows it (after #2); web home shows the line; `/text2sail/` shows it above the button; cancel the outing → line disappears within 10 min (or `?next=none`).
- Web `?fixture=1&now=…` with a 2 h sailable window shows the nudge; 1 h does not.
- iOS `WW_FIXTURE=1 WW_NUDGE=1`: nudge under the summary → Text to Sail screen → next-sail block → `Text SAIL to join` opens Messages with `SAIL J7`.

## 9. Ship

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/22
Slice 2 PR: https://github.com/henryrose/wind-watch/pull/25
