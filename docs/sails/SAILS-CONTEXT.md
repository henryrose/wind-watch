# Sails in Wind Watch: context and decisions so far

A summary of a design discussion (Dec 5–8, 2026) about bringing text2sail into the Wind Watch
apps. Read this before picking up any Sails work on another machine. The binding decision is
[ADR 0001](../adr/0001-sails-system-boundaries.md); this file is the background and the
current state.

**Where we landed:** keep it simple. The current focus is **only the shareable sail card**.
Comments, race splitting, coaching and video are parked (§6) until the card ships.

---

## 1. The idea

Add text2sail's capabilities to Wind Watch:

- see and join upcoming sails from the app;
- record your sail track on the watch;
- share a visualization and recap like the wilder-roses.com sailing posts
  ("Sixteen Tacks off the Waterfront", the PSSC 2026 post);
- later: voice or written notes about conditions, technique and the fleet.

## 2. Architecture (decided, ADR 0001)

> text2sail is the backend for anything social or recorded. The Wind Watch Worker serves the
> forecast only. Sails are an opt-in section of the existing Wind Watch apps. The watch records,
> the phone curates and shares, the web publishes.

- **One owner per kind of data.** Forecast: the Wind Watch Worker. People, outings, tracks,
  notes, recaps, share links: text2sail. No copying between them.
- **The forecast never needs an account.** The payload contract (`DESIGN.md` §4.2) is unchanged.
- **The app is another text2sail channel** (the `app` channel already reserved in text2sail
  `SPEC.md` §17). Sign-in by SMS one-time code; push notifications are a `ChannelAdapter`.
- **Each surface does what suits it:**

  | Surface | Does |
  |---|---|
  | Watch | Record the track (workout session + GPS), quick notes, glance at and join the next sail |
  | iPhone | Sail list, posting, syncing from the watch, editing, **sharing** |
  | Web (text2sail) | Public recap pages and share images |

- **Derivations run once, on the server** (maneuvers, stats, card images), ported from the
  wilder-roses.com replay code. Clients may show rough live values.
- **Recording works offline;** the watch syncs later.
- **Private by default.** Hide-start/finish on by default for public shares, to avoid revealing
  where people keep boats.

Pointers to the ADR were added to this repo's `CLAUDE.md` (item 11) and to text2sail's
`DECISIONS.md` and `SPEC.md` §17.

## 3. Current focus: the share card

The card is the likely growth vector: every share puts Wind Watch in front of other sailors.

> **Status, 8 Dec 2026: designed and handed off.** The feature is named **Sail Replays**; the
> card (username · boat class · sail number, track as hero, speed trace, five stats), the 14 s
> replay, and the web pages (`/replays`, `/r/<id>`, nav `Forecast · Sail Replays · Text to Sail`)
> are specified in [`docs/design/sail-replays/HANDOFF.md`](../design/sail-replays/HANDOFF.md).
> The decisions below it supersede the directions A/B/C and the recommendation in this section.
> The 5 Dec track used throughout is checked in at `docs/sails/data/`.

### Design canvas

[Sail card and moment comments: design options](https://claude.ai/artifact/BmYxvvogbHyfprySppfRw7)
(claude.ai design canvas, private to Henry; open it signed in). The "Share card" page has:

- **Three directions** as iPhone Share screens (390×844), all built from the real 5 Dec track:
  - **A, track first:** the speed-coloured track fills the card; four stats underneath.
  - **B, headline number:** one huge number (16 tacks / 8.7 kt / 5.0 nm), track and speed trace in support.
  - **C, story:** name, title, a quote from your notes, small track and stats.
- **Card B at export size:** link preview 1200×630, square 1080×1080, story 1080×1920 (with the
  Instagram top and bottom areas kept clear). Each has a Tweaks switch for the headline.
- The Share screen around the card: format picker (Link, Square, Story, Video, Forum),
  "Hide start and finish" switch (on), Share and Copy link buttons.

The comment screens are on a separate "Parked" page of the same canvas.

### Recommendation (not yet confirmed by Henry)

- **B as the default** (a big number still reads at thumbnail size in a feed), switching to **C**
  automatically when the sailor has written a title or note. A's layout becomes the last frame
  of a replay video later.
- The headline number should be picked automatically from what is notable about the sail.

### Visual language

Wind Watch tokens from `docs/design/DESIGN-HANDOFF.md`: ground `#0B0E12`, card `#171C23`,
hairline `#2A2F36`, ink `#FFFFFF` / `#C7CED8` / `#9AA4B1`, accent `bft.3` `#3FC2A0`. Track colour
ramp by speed: `#4FA3D8` → `#3FC2A0` → `#8DD44A` → `#F2D13D` → `#F59A2B` (0 → ~9 kt). Tacks
are white dots, gybes orange. Numerals in SF Pro Rounded, heavy. Wordmark: "**Wind** Watch".

### Simplest first version (proposed)

The phone draws the card image itself from the watch track and shares it through the iOS
share sheet. **No server, no accounts, no link.** Square and story images work this way;
the link preview and recap page wait until text2sail has tracks.

### Open questions

1. Which direction goes to export size: B (current), A or C?
2. Show the shoreline behind the track? Biggest remaining visual gain; needs coastline data
   for the venue (a pre-baked stylized coastline, not map tiles: OSM's tile rules forbid this use).

## 4. Getting shares to travel (for when there is a link)

One canonical page per recap (`<short-domain>/r/<slug>`) with Open Graph tags, plus a set of
ready-made versions, because each site accepts different things:

| Version | Size | Where |
|---|---|---|
| Link-preview image | 1200×630 | Facebook, Reddit link posts, iMessage, Discord, Slack, modern forums |
| Square / 4:5 | 1080×1080, 1080×1350 | Reddit and Facebook image posts, Instagram feed |
| Story | 1080×1920 | Instagram / Facebook stories, link as a sticker |
| Replay video, 15–30 s | MP4, square and 9:16 | Probably the most shareable piece |
| Forum snippet | BBCode / Markdown | Older forums (Sailing Anarchy, Cruisers Forum) that don't unfurl links |
| Embed | iframe + oEmbed | Blogs, club sites |
| GPX download | file | Credibility on forums; Strava import |

- Render images on the server with Satori + resvg (no browser); version the URLs (`card.png?v=3`)
  because scrapers cache hard.
- Tag every share target (`?s=fb`, `?s=rd`, …) and the App Store link, to measure which sites
  bring visits and installs.
- Each recap page offers a next step: "Record your own sail with Wind Watch" for sailors
  anywhere, "Sail with the Port Townsend fleet: text to join" for locals. Keep branding small;
  posts that look like ads get removed.

## 5. Data notes

- The 5 Dec track used in the designs is already public in the wilder-roses.com post
  (`public/sailing/boat-haven-reaches/track.js`: `[lat, lon, kt, heading]` every 2 s, plus
  maneuvers and measured wind from station KWAPORTT71).
- Henry's GPX exports come from **Open GPX Tracker for watchOS**: ~1–3 s fixes, with
  multi-minute gaps where the watch stops logging, recordings sometimes split into several files
  back to back, and tracks that continue on land after the sail. Any importer must stitch files
  less than 10 min apart, drop gap-dominated stretches and trim at car speeds.
- The raw GPX files are **not** in this repo (it is public). They are on Henry's machine.

## 6. Parked ideas, with what we learned

### Comment on a moment (coaching)

Comments pinned to a time in the sail, shown on the track, speed trace and video. Three
directions are on the canvas's Parked page: pins on the track, a timeline under the speed
trace, and one maneuver at a time (close-up, speed in, lowest speed, seconds to recover).
Recommended combination: pins as the main recap, maneuver view as the coach's detail. An
automatic first comment with the measured numbers gives people something to reply to. Stages
later: share with one person, fleet Q&A, AI first pass, paid coaches (payments, SafeSport for
minors, App Store rules on person-to-person services: each needs its own ADR).

### Race or practice, and splitting races

Prototype: [`race_detect_prototype.py`](race_detect_prototype.py) (Python + numpy; takes GPX
paths). Method:

1. Estimate the wind from the track: find turns, split them into two opposite groups, and the
   group with the larger median speed loss is the tacks; the wind is the direction they turn
   through. (5 Dec: estimated 132°, measured 110°.)
2. Plot distance upwind over time; windward/leeward sailing becomes a sawtooth. Split into legs
   at turning points more than 60 m apart.
3. Race: alternating legs of similar length (≥ 200 m) starting with a beat, after 3 min milling
   within 250 m; a shorter final beat counts as an upwind finish. Drill: 4+ back-to-back legs
   under 200 m. A drill running into a race is the pre-start.

On Henry's ten tracks it found races on Thu 30 Jul (22 min, 5 legs of ~320 m) and Sat 26 Sep
(PSSC, one race, matching the blog) and practice/drills on the other days. **Unconfirmed:**
whether 30 Jul was a race starting ~17:23, whether the Monday laps were drills or short races,
and what 27 Sep was. Weak spots: several races a day, non-windward/leeward courses, light
air. A start timer on the watch would give exact starts and make detection a fallback.

### Action-cam footage

Line up by camera GPS where present (some GoPros), else timestamps plus a one-tap manual match.
Never upload raw footage: the phone cuts highlights chosen from the track and overlays speed,
heading and wind, then uploads only the clip.

### Replay video over aerial imagery

NAIP aerial imagery (public domain, ~0.6–1 m, covers US venues) or a commercial provider
elsewhere (check video terms). Render frame by frame with MapLibre in headless Chromium, then
ffmpeg, as a queued server job. A 30 s cut: intro card, fast replay, slow-downs on highlights,
outro with the card and link.

## 7. Related artefacts

- ADR: [`docs/adr/0001-sails-system-boundaries.md`](../adr/0001-sails-system-boundaries.md)
- text2sail: `DECISIONS.md` ("Native app and recordings"), `SPEC.md` §17
- Blog posts the recap style comes from: wilder-roses.com `public/sailing/boat-haven-reaches/`
  (replay, tack detection) and `public/sailing/pssc-2026/` (multiple tracks)
