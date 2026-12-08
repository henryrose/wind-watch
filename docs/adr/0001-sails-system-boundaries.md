# ADR 0001: Sails in Wind Watch — who owns what

- **Status:** Accepted, 2026-12-08
- **Applies to:** `wind-watch` (Worker, Apple apps, web) and `text2sail` (server, API, web pages)
- **Context docs:** text2sail `SPEC.md` §17 (future native app), this repo's `docs/DESIGN.md` §4.2 (payload contract)

## Context

We want sailors to see and join upcoming sails, record tracks on the watch, add voice or written
notes, and share a recap like the wilder-roses.com sailing posts. Two systems already exist:

- **Wind Watch:** a Cloudflare Worker that bakes one forecast payload, plus iPhone, watch,
  complication and web clients. No accounts; it works for anyone, anywhere.
- **text2sail:** a Node/Postgres service on Fly that holds people, outings and joins, and talks to
  them over SMS and Discord. Its spec already reserves an `app` channel and a JSON API for an app.

Without a rule, sail features could leak into the forecast Worker, the forecast could start to
need an account, or each client could grow its own copy of the recap logic.

## Decision

**text2sail is the backend for anything social or recorded. The Wind Watch Worker serves the
forecast only. Sails are an opt-in section of the existing Wind Watch apps. The watch records,
the phone curates and shares, the web publishes.**

### Principles

1. **One owner per kind of data.**
   - Forecast (HRRR/NBM, twilight, trust state): the Wind Watch Worker. Nothing else.
   - People, outings, joins, tracks, notes, recaps, share links: text2sail. Nothing else.
   No data is copied between the two backends, and neither calls the other at request time.
   A recap that needs "the forecast at the time" fetches or stores it inside text2sail.

2. **The forecast never needs an account.** The Wind Watch payload contract (`DESIGN.md` §4.2)
   does not change for sails. Signing out of Sails, or never signing in, leaves every forecast
   surface working exactly as it does today.

3. **The app is just another text2sail channel.** It uses the same people, outings, policy
   (cap, quiet hours, who may be messaged) and intent parser as SMS and Discord. Sign-in is an
   SMS one-time code, so an app user and their SMS identity are the same person. Push
   notifications are a `ChannelAdapter`, not a separate system.

4. **Each surface does what suits it.**
   | Surface | Owns | Does not do |
   |---|---|---|
   | Watch | Recording (workout session + GPS), quick voice notes, glance at and join the next sail, live counts | Editing, sharing, long forms |
   | iPhone | Sail list and detail, posting, syncing from the watch, notes, editing recaps, sharing | Authoritative derivations (it shows the server's) |
   | Web (text2sail) | Public recap pages and share images | Being an app |
   | Web (Wind Watch) | Forecast; may show sail markers | Sail data storage |

5. **Derivations happen once, on the server.** Maneuver detection, wind lookups, stats, recap
   building, share images and summaries live in text2sail (TypeScript), ported from the
   wilder-roses.com replay code. Clients may compute rough live values (a tack counter on the
   watch) but display the server's numbers once a track is uploaded.

6. **Recording works with no network or phone.** The watch keeps tracks and notes locally and
   syncs whenever it can. Nothing on the water waits for a server.

7. **Private by default.** Tracks, notes and recaps start private. Sharing to the fleet or
   publicly is an explicit choice per recap. Generated summaries do not name other people in
   shared recaps unless the author allows it.

## Consequences

- Wind Watch stays usable as a standalone App Store app; Sails can ship later or be turned off
  without touching the forecast.
- The Apple apps talk to two backends with different availability; Sails screens must handle
  text2sail being down without affecting the forecast UI.
- text2sail grows from a messaging service into the system of record for recordings: new tables
  (`track`, `note`, `recap`), object storage for audio and point data, and public pages.
- App Store: in-app sign-up means in-app account deletion; HealthKit and background location
  need review-ready explanations.
- `CLAUDE.md` rule 1 ("one user") now describes the forecast only; Sails are multi-user.

## Checking a change against this ADR

Ask: does it make the forecast need sign-in? Does it put people, sails or recordings in the
Worker? Does it compute a recap stat in a client that the server should own? Does it share
anything by default? A "yes" needs a new ADR that supersedes this one.
