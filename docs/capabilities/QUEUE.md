# Capability queue

*Built 9 Dec 2026 from `docs/capability-matrix.md` (50 rows). Ordered by what unblocks the most cells, then by rows live on one surface but missing on another. One dossier per line at `docs/capabilities/<slug>.md`; one PR per slice, in the repo the slice changes.*

Status: `todo` · `stage N` (dossier in progress) · `ready` (dossier §6 `status: ready`, W rows in `progress.md`) · `prs` (slices open) · `done` · `skipped` · `deferred`.

_12 Dec 2026: every capability below except 10 and 13 is `ready` in one pass from `SIGNOFF-2026-12-12.md`; run `/loop` in Claude Code to implement. Dependency order is encoded in the `Depends on` column of the W rows._

| # | Slug | Covers (matrix rows) | Repos | Blocked by | Status |
|---|---|---|---|---|---|
| 1 | `web-followup` | Remaining web-cleanup fixes (banner gated to non-Safari iOS, replay-page heading, row spacing, sample-image alt text); Text to Sail ahead of the app on the home page (card order, header action, nav order, one-row app card) | wind-watch | — | done |
| 2 | `t2s-endpoints` | Hear about new sails (web, iOS); List upcoming sails (iOS); Sails published through text2sail (web, iOS) — the two nameless endpoints: next sail / upcoming, and sails + sail-by-id for replays; decide proxy-via-Worker vs direct | text2sail, wind-watch (Worker proxy) | — | ready |
| 3 | `replays-swift` | Sail card still (iOS); Replay (iOS); Hide start & finish (iOS); Export PNG + MP4 (iOS) — compile and test the written `SailCard`, `SailTrack`, `SailReplayExporter`; shoreline parity | wind-watch | — | ready |
| 4 | `nav-and-menu` | Shared nav (iOS: the menu sheet); Model comparison link (iOS); About simplified; Temperature and Forecast model move to the menu | wind-watch | — | ready |
| 5 | `run-label` | Run label explained (web tooltip + tap popover; iOS popover); About and compare page carry the same two sentences | wind-watch | — | ready |
| 6 | `text-to-sail-upcoming` | Hear about new sails (web home line, iOS Next sail card); List upcoming (iOS); Sailable-wind nudge → Text to Sail (web, iOS) | wind-watch, text2sail | 2 | ready |
| 7 | `text-to-sail-subscribe` | Subscribe (iOS screen, Messages hand-off); Learn how it works (iOS) | wind-watch | 4 | ready |
| 8 | `replays-ios` | Replays list, detail, empty (iOS); My sails: list, detail, unshare, delete; Sail Replays row on Main; share sheet | wind-watch | 3, 4 | ready |
| 9 | `replays-share` | Sails published through text2sail (upload, unshare, still/MP4 render on upload); Identity on cards from the text2sail profile (username · boat · sail number); replays list reads the API instead of `sails.json` | text2sail, wind-watch | 2, 8 | ready |
| 10 | `outing-card` | Outing forecast card (proposal, T−24, T−2); `/outing-card` render in the Worker; `/o/<id>` page; the quiet rule; YES-only targeting | wind-watch, text2sail | 2 | skipped (sign-off 10) |
| 11 | `app-awareness` | Open in app via universal links (`/`, `/l/*`, `/r/*`, `/o/*`); AASA; the Smart Banner `app-argument` | wind-watch | 9 (for `/r/*`) | ready |
| 12 | `replays-record` | Record a sail on the wrist (Record page, workout session, 1 s fixes); Sync recordings watch → phone | wind-watch | 8 | ready |
| 13 | `web-locations` | Saved locations on the web (switcher, add/edit dialog, `/l/<lat>,<lon>` URLs); Current Location on web (decide) | wind-watch | — | deferred (sign-off 13a) |

## Why this order

- 1 is small, fully specified (`docs/design/web-cleanup/FOLLOWUP-2026-12-09.md`) and ships the Text to Sail priority you asked for; a good first pass through the loop.
- 2 and 3 are the two unblocking moves: six later capabilities wait on the text2sail endpoints, three on the compiled Swift.
- 4 and 5 are iOS parity with the web that need nothing else; 4 also creates the place 7 and 8 hang off.
- 6–10 are the product work, each gated only by the rows above it.
- 11–13 are real but last: universal links want the replay links to be stable first; recording wants somewhere to show up; web locations is the one gap running web-ward and nothing depends on it.

## Folded or dropped

- `model-compare` as its own capability → folded into 4 (a link from About) and 5 (the shared sentences). The iOS HRRR | RRFS switch stays as is.
- `7-day`, `sky`, `sun markers`, `temperature`: already even across web and iOS; watch rows are "not applicable by rule". Nothing to do.
- `discord` as a surface: text2sail serves it already; it rides along with 6 and 10 (same core, different adapter) rather than being its own line.
