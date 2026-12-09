# Wind Watch × Text to Sail — capability matrix (9 Dec 2026)

✓ live · design = designed, not shipped · code = written, not shipped · – missing · · n/a


## Forecast (Wind Watch)

| Capability | Web | iOS | watchOS | SMS | Notes |
|---|:-:|:-:|:-:|:-:|---|
| Hourly HRRR forecast, next ~45 h | ✓ | ✓ | ✓ | design | Watch shows the next 12 h strip + Now; SMS gets it only inside the outing card (designed) |
| 7-day view, NBM after the HRRR horizon | ✓ | ✓ | · | – | Watch is HRRR-only by rule |
| Scrub / hover an hour (readout, direction, gusts) | ✓ | ✓ | – | · | Watch: Now page only |
| Hourly table | ✓ | ✓ | · | · |  |
| Trust line: as of · run · ends; stale / old / offline states | ✓ | ✓ | ✓ | design | Card trust line designed for the SMS outing card |
| Run label explained (HRRR 17Z) | design | design | – | · | Follow-up B on web; popover on iOS (parity row) |
| Sky band (cloud / rain) + temperature in readout | ✓ | ✓ | · | – |  |
| Sun markers (rise filled, set ring), day/night shading | ✓ | ✓ | ✓ | design |  |
| Beaufort colour ramp, knots only, arrows point TO | ✓ | ✓ | ✓ | design |  |
| Model switch HRRR | RRFS | – | ✓ | ✓ | · | Web has the compare page instead |
| Model comparison (HRRR · RRFS · NBM on one clock) | ✓ | design | · | · | iOS: link from About (parity row) |
| Watch complications (rectangular 12-h strip, circular, inline, corner) | · | · | ✓ | · |  |
| Saved locations (up to 12, naming, reorder, delete) | design | ✓ | ✓ | – | Web: designed Oct 28, not built; watch: synced list |
| Current Location | – | ✓ | ✓ | · |  |
| Temperature unit °F | °C | ✓ | ✓ | · | · |  |
| Landscape chart | · | ✓ | · | · |  |
| Light scheme | ✓ | – | – | · | Apps are dark by design |
| Offline with cached data, labelled | ✓ | ✓ | ✓ | · |  |
| Welcome / first-launch chooser | · | ✓ | ✓ | · |  |

## Sail Replays

| Capability | Web | iOS | watchOS | SMS | Notes |
|---|:-:|:-:|:-:|:-:|---|
| Record a sail (GPS track) on the wrist | · | – | design | · | Record page designed in words only; today tracks come from GPX exports via a build tool |
| Import a track (GPX → sail) | code | – | · | · | web/tools/build-sails.mjs, run by hand |
| Sail card (still) — identity, track, trace, five stats | ✓ | code | · | design | Swift SailCard written, not compiled; SMS: could ride the outing-card pipe |
| Replay (14 s animation) | ✓ | code | · | · |  |
| Shoreline under the track | ✓ | – | · | · | NOAA ENC bake, web only |
| Hide start & finish (100 m) | ✓ | code | · | · |  |
| Export still PNG + MP4, share sheet | ✓ | code | · | · |  |
| Replays list (recent, venue filter, ≈ counts) | ✓ | design | · | – |  |
| Replay page with link preview (og:image / og:video) | ✓ | · | · | ✓ | The /r/<id> link unfurls in Messages |
| My sails: list, detail, unshare, delete | – | design | · | · |  |
| Sync recordings watch → phone | · | design | design | · |  |
| Identity on cards (username · boat · sail number) | ✓ | design | · | ✓ | SMS already asks for a display name; username = text2sail handle (planned) |
| Sails published through text2sail (API, unshare) | – | – | · | – | Static sails.json stands in; ADR 0001 puts this in text2sail |

## Text to Sail

| Capability | Web | iOS | watchOS | SMS | Notes |
|---|:-:|:-:|:-:|:-:|---|
| Subscribe (text SAIL) | ✓ | design | – | ✓ | Web: sms: link + landing page; iOS screen designed |
| Learn how it works | ✓ | design | · | ✓ | SMS: HELP |
| Hear about new sails | – | design | – | ✓ | iOS: Next sail card designed (needs a nameless endpoint) |
| Join / leave a sail (J1 / L1) | – | – | – | ✓ |  |
| List upcoming sails (LIST) | – | design | – | ✓ | iOS: same endpoint as Next sail |
| Propose a sail (organiser texts when heading out) | – | – | – | ✓ |  |
| Updates for sails you joined (time, cancel, attendees) | – | – | – | ✓ | Push via the app channel reserved in ADR 0001, not built |
| Pause / resume, stop / start | – | – | – | ✓ |  |
| Outing forecast card (proposal, T−24, T−2) | design | · | · | design | Designed Oct 26: MMS card + /o/<id> page |
| Outing page /o/<id> with the window highlighted | design | · | · | · |  |
| Sailable-wind nudge → Text to Sail | design | design | – | · | Follow-up C7; parity row |
| Fleet card on replay pages | ✓ | · | · | · |  |
| Sign in to the app with an SMS code (app channel) | · | – | · | – | Reserved in text2sail SPEC §17 |
| Privacy policy, SMS terms | ✓ | ✓ | · | ✓ | iOS links to the web pages; SMS: HELP points at them |

## Reaching the other surfaces

| Capability | Web | iOS | watchOS | SMS | Notes |
|---|:-:|:-:|:-:|:-:|---|
| Smart App Banner / header link / app card | ✓ | · | · | · |  |
| Open in app (universal links) | – | – | · | – | Goes to the App Store today |
| Shared nav Forecast · Sail Replays · Text to Sail | ✓ | design | · | · | iOS: the menu sheet |
| QR to the app from desktop | ✓ | · | · | · |  |
