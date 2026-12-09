# Sail Replays — design handoff

*8 Dec 2026.* The first Sails feature to build, per `docs/sails/SAILS-CONTEXT.md` §3 and ADR 0001: **one shareable card per recorded sail, with a replay**, plus the three web pages that let people reach it. Comments, race splitting, video over imagery stay parked.

Everything here was designed on the real 5 Dec 2026 track (`docs/sails/data/track-2026-12-05.js`, 1593 fixes at 2 s, 16 tacks, 1 gybe) and the two PSSC tracks from the wilder-roses post for the list.

**Where to look**

| File | What |
|---|---|
| `reference/renders/Sail-Card.png` | The still card, 1080×1080 at 2×. Match this. |
| `reference/sail-replay-1080.mp4` | The replay, 14 s, 30 fps, 1080×1080. Match it frame for frame. |
| `reference/sail-card-still-1080.svg` | The still as SVG (the replay's last frame). |
| `reference/renders/Sail-Card-Anatomy.png` | Sizes, tokens, rules, thumbnail test. |
| `reference/renders/Sail-Card-Replay-Spec.png` | Replay timing and how it ships. |
| `reference/renders/Web-*.png` | Share page (desktop + phone), list, home page. |
| `reference/renders/Web-Sails-Spec.png` | Load state, URLs, data source, privacy. |
| `reference/artboards/*.dc.html` | Sources; every value inline. `Sail-Card-Replay.dc.html` runs the replay in a browser (`window.seek(t)`). |
| `reference/generators/` | Python that produced all of it; `README.md` inside. |

Canvas: https://claude.ai/artifact/8v6ZfX1Qtzq3tZQybJ4x8d, rows "Sail Replays — the shareable card" and "Sail Replays on the web".

---

## 0. Names and URLs

- **Sail Replays** is the feature: nav item, list page, section in the app, footer link. One of them is **a replay**; its page is titled "Sail Replay". Title case as a name, lower case as a noun, never abbreviated, never its own wordmark — it borrows the Wind Watch lockup.
- URLs: `wind.watch/replays` (list), `wind.watch/r/<id>` (one replay; 4-char opaque id, "private by link"). App universal links cover both.
- "Watch me sail" survives only as a share caption, never as a name.
- **Text to Sail** is the public spelling of text2sail on the site (nav, footer, cards). `text2sail` stays the internal name and API.
- Domain is **wind.watch** everywhere (the old `windwatch.app` in earlier handoffs is wrong).

## 1. The card (still)

1080×1080 px, ground `#0B0E12`, 56 px margin, no corner radius (platforms crop). Everything below in px at export size. Drawn by the phone from the watch track; shared through the share sheet. No account, no server for the image itself.

**Header (y 56–82).** `Sat 5 Dec 2026 · 11:04 am · Port Townsend Bay` 26 px Semibold `ink.secondary` — venue at bay level only. Lockup right: 44 px app icon + "Wind Watch" wordmark 32 px (Rounded Heavy / Medium). The only branding on the image.

**Identity row (y 118–170).** `henry` Rounded Heavy 48, tracking −3 %, white · `ILCA 7` 30 px Semibold `ink.secondary`, 18 px gap · `· 212946` 30 px Medium `ink.disabled`, 10 px gap, **only when a sail number is set**. No avatar. Username = the text2sail handle; boat class and sail number = a per-boat setting in the app. Not signed in → boat alone, or nothing; the card still works. Never the real name unless the username is the real name. During the replay the right end of this row is the live readout (§2).

**Track band (y 230–820).** Equirectangular projection (x = lon·111320·cos lat, y = −lat·111320), fitted inside the band with a 20 px inset, aspect kept, centred. Segments between consecutive fixes: **13 px ground halo** pass, then **7 px round-capped** pass coloured by the mean speed of the segment. Tacks: 8 px white dots with a 3 px ground ring; gybe: same in `#EC5A2A`. Top speed: 9 px ring (ground fill, 3 px white stroke) at the max fix, a 2 px leader at 70 % up-left to `8.7` Rounded Heavy 30 + ` kt top` 20 px secondary, text anchored end at (x−120, y−96). Furniture, all secondary: N arrow top-right (`TRACK_TOP+16`), wind TO-arrow (white, `dirFrom+180`, 36 px) with `wind ESE 14–23 kt` 22 px Semibold `ink.body` at `TRACK_TOP+96`, 500 m scale bar bottom-left with end ticks and an 18 px label.

**Speed trace (y 846–906).** x = time across the trimmed track, y = speed 0–9 kt (clipped), 3 px round-capped segments in the ramp. Hairline baseline. `SPEED` 16 px Bold tracked left; `0–9 kt · 11:04 → 11:57` 16 px `ink.disabled` right. Tack ticks 2 px white, gybe tick `#EC5A2A`, 10 px tall on the top edge.

**Stats (y 928 hairline, labels y 968, values y 1022).** Five equal tiles across the content width: `DISTANCE 5.0 nm · TOP SPEED 8.7 kt · TIME 53 min · TACKS 16 · GYBES 1`. Label 18 px Bold, tracking 8 %, secondary; value Rounded Heavy 52, tracking −2 %; unit 22 px Semibold secondary with a 6 px gap. One decimal for nm and kt, integers otherwise, no unit on counts. No average (dropped 8 Dec).

**Speed ramp.** `#4FA3D8 → #3FC2A0 → #8DD44A → #F2D13D → #F59A2B` over 0 → 9 kt, linear interpolation in RGB between stops, per segment. Warm is fast; no red on the track (red is gybes, and Beaufort 7+ in the forecast). Above 9 kt stays amber.

**Hide ends (default on).** Drop fixes within **100 m** of the first fix at the start and of the last fix at the end (`trim_ends`, radius 100). 150 m cut Henry's first tack 131 m off the dock; 100 m keeps it and still hides the marina. Stats are computed on the whole recording; only the drawing is trimmed. Off = whole track, same drawing.

**Honesty.** Recorded numbers, nothing smoothed. Wind is the nearest station's observed range over the sail (`windObs` min speed – max gust), labelled by 16-point compass; no station within 10 km → no wind line, never a forecast value.

**Shoreline (added 9 Dec).** Land behind the track, framing unchanged (whatever the band shows). Land fill `card` `#171C23`, no stroke on the fill (chart cells meet at seams); coastline, breakwaters and piers as a 2 px `#323A45` line, round joins. Drawn across the full card width from y 210 to 840 and faded out over the top and bottom 14 % of that, so it never meets the header or the trace with a hard edge. Under furniture and track; in the replay it fades in with the furniture (0–0.5 s). Source: NOAA ENC (public domain, so it is ours with no credit on the image), harbour-scale charts, approach-scale where those have nothing; simplified to ~2 px at card scale and baked per sail (`shore` in the sail shape, 1–5 KB). Outside US chart coverage the card has no shore. Thumbnails stay track-only. Note: the shore shows where the hidden start was (the marina mouth), which hide-ends alone did not.

**Never on the card.** Map tiles (OSM terms), photos, a URL, emoji, a promoted number, light mode.

**Thumbnail test.** At 160 and 96 px the track must still read as a sail and the name must be legible; nothing else needs to survive.

## 2. The replay

14 s, same drawing, the still is the last frame. `reference/sail-replay-1080.mp4` is the target; `reference/artboards/Sail-Card-Replay.dc.html` runs it and exposes `window.seek(seconds)`.

| Time | What |
|---|---|
| 0.0–0.6 s | Header, lockup, identity row, empty track band, stats at zero, furniture fade in over 0.5 s. Live readout shows `11:04 am · 0.3 kt`. |
| 0.6–11.6 s | **Replay at constant time scale** (53 min → 11 s, linear). Track segments appear in order; the speed trace draws in step; the boat marker (11 px white dot, 3 px ground ring, heading triangle from GPS heading) leads the line; the trace has a 2 px white playhead. Live readout: `11:21 am · 7.4 kt` (30 px Semibold `ink.body`, tabular). **Stats run live:** distance and time accumulate from the recording's first fix, top speed is the running max, tacks and gybes step up the same frame their dot pops. Top-speed ring + leader appear when reached and stay. |
| 11.6–12.2 s | Boat, playhead and readout fade; stats snap to the recorded totals. This frame = the still. |
| 12.2–14 s | Hold. |

No easing on the replay, 0.5 s ease-out on fades. Counters step, never tween digits. No camera moves. Tap replays.

**Ship it from the phone:** step the SwiftUI drawing through `seek(t)` and write frames with `AVAssetWriter`, 30 fps, H.264, 1080×1080, no audio, target < 4 MB. The still PNG is the poster frame. Square first; 9:16 later by stretching the track band. A 480 px GIF only as the iMessage fallback.

## 3. The web

Three pages on wind.watch. Data per ADR 0001 comes from text2sail (`GET /api/sails?limit=20&since=…` for rows, `GET /api/sails/<id>` for one replay: trimmed track, maneuvers, stats, wind, still PNG URL, MP4 URL). text2sail renders stills and MP4s once on upload and applies hide-ends before anything leaves the server. Until that API exists the same shapes can come from a static `sails.json` exported from the phone.

**`/` (forecast home).** Nav after the lockup: `Forecast · Sail Replays · Text to Sail` (14 px Semibold; active white with a 2 px underline, others `ink.secondary`); this replaces production's "Find people to sail with" header link and keeps "iPhone & Watch app →" at the right. Footer row gains `Sail Replays` (Compare models · Sail Replays · Text to Sail · Privacy). **No replays strip on the home page for now** — one sailor's replays would merchandise one person; the Text to Sail card stays under the app card as in production. Revisit a strip between the table and the cards when several sailors are sharing.

**`/replays` (list).** H1 `Sail Replays`, subtitle `Sails recorded on Apple Watch, shared by their sailors · last 30 days, newest first · N sails`, filter `Everyone | Port Townsend` (venue within 25 km of the bay). Rows (one link each, `card` surface, radius 12, padding 14/16): 120 px thumbnail · `henry` Rounded Heavy 22 + `ILCA 7` 15 Semibold secondary + `· 212946` 15 Medium disabled · `Sat 5 Dec · 11:04 am · Port Townsend Bay` 15 `ink.body` · `16 tacks · 1 gybe · wind ESE 14–23 kt` 14 secondary · right: DISTANCE / TOP / TIME (11 px tracked labels, Rounded Heavy 26 values) · chevron. Up to 10, then "Earlier replays" paging (10 more per click). Footer note: only shared replays; ends hidden; `≈` marks counts estimated from the track where the watch recorded no maneuvers (older recordings; those replays also show no tacks/gybes tiles).

**`/r/<id>` (one replay).** Loads as the **still** (`<img>`, also the `og:image`) with a `▶ Replay` pill on the track band; the replay SVG + JS swap in behind it when ready, and if JS never arrives the image is the page. Nothing plays on load; tap the card or `Replay · 14 s` runs it once and lands on the still; reduced-motion gets the same. Controls: `Replay · 14 s` (primary), `Share` (copies `wind.watch/r/7Q2K`; share sheet with PNG + MP4 where supported), `Open in app →` (universal link). Then the provenance line `Sail Replay · recorded on Apple Watch with Wind Watch · wind from station KWAPORTT71 · start and finish hidden`, `More replays from henry →`, and the **Sail with the Port Townsend fleet** card (Text to Sail copy and button, retitled). `<title>` = `henry · ILCA 7 · Sat 5 Dec — Wind Watch`; `og:video` = the MP4. Phone width: card full-width, controls stacked under.

**Thumbnails.** Speed-coloured track on `card`, 2–2.5 px, no dots, ends hidden, downsampled to ≤ 400 segments, served as inline SVG (~3 KB).

**Privacy.** A sail is on the web only after its sailor tapped Share in the app. Unshare removes the page and row within a minute; still URLs are versioned so scrapers drop them.

## 4. Decisions made 8 Dec (so nobody reopens them)

No hero number; tacks and gybes are stats. Username + boat class in the identity row, no avatar, sail number when set. Five stats, average dropped. Speed trace on the still as well as the replay. Hide ends at 100 m. No autoplay on the web. (9 Dec: shoreline added behind the track, option A of the four mocked; see §1.) Nav item is "Sail Replays"; text2sail's nav label is "Text to Sail". No replays strip on the home page yet.

## 5. Still open

9:16 layout · what the identity row shows with no username · autoplay once when arriving from a shared link, or always wait · list filter by followed sailors (needs accounts).

## 6. Acceptance

- [ ] Still card matches `renders/Sail-Card.png` for the 5 Dec track: bands, sizes, ramp, halo, dots, callout, furniture, five tiles.
- [ ] Hide ends trims at 100 m from first/last fix; stats use the whole recording; first tack still visible on the 5 Dec track.
- [ ] Replay matches `sail-replay-1080.mp4`: 0.6 s in, 11 s linear replay, stats live, counters step on the dot frame, lands on the still, holds to 14 s; MP4 < 4 MB, no audio.
- [ ] Identity row: username · class · number; number omitted when unset; no avatar.
- [ ] `/replays` and `/r/<id>` exist on wind.watch; `/r/<id>` loads as the still with the pill, never autoplays, `og:image` is the still.
- [ ] Nav `Forecast · Sail Replays · Text to Sail` on all three pages; footer has Sail Replays; home page has no replays strip and keeps the Text to Sail card.
- [ ] Share page carries the fleet card with the live Text SAIL number and `/text2sail/` link.
- [ ] Rows/cards without maneuver data show `≈` counts on the list and no tacks/gybes tiles on the card.

## Suggested prompt for Claude Code

> Read `docs/design/sail-replays/HANDOFF.md`. Build in this order: (1) `SailCard` in WindCore by porting `reference/generators/sailcard2.py` — `geometry` + `skeleton` as one Canvas drawing with a `progress` parameter so the still is `progress = 1`; verify against `reference/renders/Sail-Card.png` and the 5 Dec track in `docs/sails/data/`. (2) The replay as `seek(t)` over that drawing and an `AVAssetWriter` export; compare frames with `reference/sail-replay-1080.mp4`. (3) The web: `/replays`, `/r/<id>`, nav + footer changes on `/`, reading a static `sails.json` with the shapes in §3 until text2sail's API exists. Finish with §6.
