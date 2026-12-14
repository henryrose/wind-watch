# Capability: replays-share

Queue #9 · repos: text2sail, wind-watch (Worker, web, iOS client) · matrix rows: Sails published through text2sail (upload, unshare, still/MP4 on upload); identity on cards (display name · boat · sail number); the replays list reads the API · opened 12 Dec 2026

> **One-pass dossier.** Stages 1–5 were written in one sitting from `SIGNOFF-2026-12-12.md` §9 with Henry's overrides: **9a text2sail renders the still and MP4 on the server** (uploads will come from places other than an iPhone), **9b SMS one-time code sign-in**, **9c one switch — shared is listed**, **9d Fly volume, 1 MB per sail, 365 days**. Stage 6 is the hand-off for unattended Claude Code.

Sources: sign-off §9, ADR 0001, `docs/design/sail-replays/HANDOFF.md` §2–3, `docs/capabilities/t2s-endpoints.md` (read shapes; this capability fills them), text2sail `SPEC.md` §4 §5a §17, `src/admin/auth.ts` (signed-cookie pattern), `src/core/outbox.ts`, `src/channels/fake/sms.ts`, `src/scheduler/index.ts` (jobs), `Dockerfile`, `fly.toml`; wind-watch `web/lib/sailcard.js` (`cardSVG`, `frameAt`, `trimEnds`, `thumbSVG`, `estimateTurns` in `tools/build-sails.mjs`), `web/tools/render-sails.mjs`, `apple/WindCore/Sources/WindCore/Sails/*`.

## 1. PM · coherence — done 2026-12-12

**What it is.** A sailor signs in once with an SMS code (the number that is, or becomes, their text2sail Person), uploads a trimmed track with its stats, boat and sail number, and gets `wind.watch/r/<id>`. text2sail renders the still PNG and the 14 s MP4 with the web's own card code, stores everything on the Fly volume, lists it on `/replays`, and removes page and listing within a minute of a delete. One switch: shared means listed.

**Who, when.** Henry first (seven sails waiting to be re-uploaded from the phone or the GPX tool); then any fleet sailor with the app or, later, the watch. Readers are strangers with a link and anyone on `/replays`.

**The job nothing else does.** Turns the static `sails.json` export into a real publish flow owned by text2sail (ADR 0001 principle 1 and 5: derivations and share images happen once, on the server). Without it `replays-ios` has nothing to link to and `app-awareness` has no stable `/r/` ids.

**Already on main.** wind-watch: the whole card as pure SVG functions (`cardSVG`, `frameAt` is a pure frame model; `tools/render-sails.mjs` already proves the still + MP4 pipeline, with Playwright); `trimEnds`, `thumbSVG`, `estimateTurns`; Swift `SailTrack` decodes the detail shape, `SailReplayExporter` makes the phone's own PNG/MP4 for the share sheet (8a). text2sail: Persons with SMS identities, `validateName`, the SMS adapters (`send(identity, {text})` uses only `identity.address` for SMS), jobs table + scheduler, admin magic-link codes in `link_codes`. Nothing for tokens, uploads or files.

**Simplest version.** Six endpoints in text2sail (auth start/verify/logout, me, replays create/list/delete), one renderer (resvg + ffmpeg, no browser), one job kind, three tables and two columns; the public reads from `t2s-endpoints` get a real `ReplayStore`; the Worker gets two media proxy routes and a purge hook; the web gets a `source` word in the provenance line; the iOS app gets a client, a keychain token and the "Sign in to get a link" step.

**Neighbours.** Depends on `t2s-endpoints` (read shapes, proxy, dynamic `/r/<id>`) and `replays-ios` (the screens that call the client: list, detail, Share, link row). Feeds `app-awareness` (`/r/*`). Out of scope: watch recording (#12), GPX import (#8c), outing links, notes, fleet-only sharing (ADR mentions it; not now).

## 2. PM · surfaces — done 2026-12-12

| Surface | Verdict | Why |
|---|---|---|
| text2sail API | belongs | Auth, upload, delete, media, render, storage, retention. |
| Worker | belongs | Media proxy routes under `wind.watch/v1/replays/<id>/…` and the purge hook. |
| Web | belongs (small) | Dynamic `/r/<id>` already from #2; here the provenance `source` word and nothing else. |
| iOS | belongs (client only) | `SailsClient`, keychain, sign-in sheet step; the screens are `replays-ios`. |
| watchOS | no | Recording is #12; it never uploads itself. |
| SMS | belongs (one message) | The sign-in code text. No other SMS changes. |
| Discord | no | — |

## 3. Design

Card, still and replay: `docs/design/sail-replays/HANDOFF.md` §1–2, renders `reference/renders/Sail-Card.png`, `Sail-Card-Replay.png`, `reference/sail-card-still-1080.svg`, `sail-replay-1080.mp4` (the server render must match these within font metrics; see §4.2 fonts). Web share page §3 (`Web-Sail-Share.png`). iOS share flow and the sign-in step: canvas row **replays-ios** (8 Dec) — Share → share sheet; link row "Get a link" → sign-in sheet (phone · code · name if new) → link row shows `wind.watch/r/7Q2K` with Copy and Unshare. Exact iOS copy is in §6 slice 5. The server never renders anything the web does not already draw.

## 4. Engineer · technical design — done 2026-12-12

### 4.1 text2sail — schema (`src/db/schema.ts`, then `pnpm db:generate` → `drizzle/0001_replays_auth.sql`)

```
people            + boat text null, sail_no text null            (profile defaults; per-sail values win)
auth_codes        id uuid pk, phone text (E.164), code_hash text, attempts int default 0,
                  expires_at timestamptz, consumed_at timestamptz null, ip text null, created_at
                  index (phone, created_at)
api_tokens        id uuid pk, person_id uuid fk cascade, token_hash text unique, label text null,
                  created_at, last_used_at null, expires_at, revoked_at null       index (person_id)
replays           id text pk (4–8 chars, ^[A-HJ-NP-Z2-9]+$), person_id uuid fk cascade,
                  client_id text null, source text ('watch'|'gpx'|'other'),
                  boat text null, sail_no text null, start timestamptz, dur int, tz text, venue text,
                  lat0 double, at_lat double, at_lon double, stats jsonb, est jsonb null, wind jsonb null,
                  max jsonb, top_before real, man_count int null, thumb text, pts_count int, bytes int,
                  render_status text ('pending'|'done'|'failed'), rendered_at timestamptz null,
                  shared_at timestamptz not null, deleted_at timestamptz null, created_at, updated_at
                  unique (person_id, client_id) where client_id is not null
                  index (shared_at, start desc) where deleted_at is null; index (person_id)
```
Track and shore live on disk, not in PGlite: `${REPLAYS_DIR}/<id>/sail.json` (the full public detail exactly as `GET /public/replays/:id` serves it, minus `still`/`video` which are computed), `still.png`, `replay.mp4`. `REPLAYS_DIR` config, default `./data/replays`, prod `/data/replays` (same volume as PGlite; `fly.toml` unchanged).

### 4.2 text2sail — modules

- `src/api/auth.ts` — `POST /api/v1/auth/start`, `POST /api/v1/auth/verify`, `POST /api/v1/auth/logout`, `GET|PATCH|DELETE /api/v1/me`; `requireBearer(app)` middleware sets `c.var.person`, `c.var.token`.
- `src/core/auth.ts` — `AuthService`: `start(phone, ip)`, `verify(phone, code)`, `issueToken(person)`, `revoke(tokenId)`, `personForToken(raw)`. Phone normalisation: digits only, 10 digits → `+1…`, 11 starting with 1 → `+…`, else must already be `+<8–15 digits>`; reject otherwise. Code: 6 digits from `crypto.randomInt`, stored `sha256(code + ':' + phone)`, TTL 10 min, 5 wrong attempts consume it, one open code per phone (a new start invalidates the previous). Throttles (in-memory sliding windows, one machine): per phone 3 starts / 15 min and 8 / day; per IP 10 starts / 15 min; verify 10 / 15 min / IP. SMS text: `Wind Watch sign-in code: 482913. It expires in 10 minutes. If you didn't request it, ignore this text.` Sent with `outbox.adapterFor('sms').send({ address: phone, channel: 'sms' } as Identity, { text })` — no outbound row, because the number may not be an identity yet; log `auth_code_sent` at info without the code. Token: 32 random bytes base64url, presented as `Bearer t2s_<token>`, stored sha256, 180-day expiry sliding on use (touch `last_used_at` at most once an hour).
- Person reuse (SPEC §17 / sign-off 9b): on verify, `repo.findIdentity('sms', phone)` → that Person (set `verifiedAt` if null). None → `createPersonWithIdentity({ displayName: '', channel: 'sms', address: phone, notify: false, verified: true })`; `needsName = displayName === ''`. **notify false**: an app sign-in never subscribes anyone to broadcasts; the SMS keyword flow stays the only opt-in (carrier compliance). `GET /me` reports `subscribed` so the app can offer Text to Sail.
- `src/core/replays.ts` — `ReplayService`: `create(person, input, ip)`, `listMine(person)`, `remove(person, id)`, `DbReplayStore implements ReplayStore` (from `t2s-endpoints`), `media(id, kind)`. Validation with zod: `pts` 50–20 000 rows of 6 finite numbers (lat ±90, lon ±180, kt 0–60, hdg 0–360, t ascending ≥ 0, nm ascending), `dur` 60–43 200, `start` ISO within [now − 10 y, now + 1 d], `tz` an IANA name `Intl.supportedValuesOf('timeZone')` contains, `venue` 1–40 chars, `boat` ≤ 24, `no` ≤ 12 `[A-Za-z0-9 -]`, `man` null or ≤ 500 `{type: tack|gybe|other, t}`, `source` enum, `clientId` ≤ 64. Then: re-apply `trimEnds` (idempotent), recompute `dist` (sum of `distM`/1852), `mins`, `top` (max of pts and `topBefore`), `lat0`, `at`, `tacks/gybes` from `man` or `est` via `estimateTurns`, `thumb` via `thumbSVG` — the client's `stats` are ignored except as a sanity log when they differ > 5 %. Id: 4 chars from `A-HJ-NP-Z2-9` (`crypto`), 5 on collision. Writes `sail.json`, renders the still synchronously (~60 ms), inserts the row `render_status 'pending'`, enqueues job `render_replay` (key = id) and `shore_replay` (key = id). Idempotent on `(person, clientId)`: returns the existing row with 200.
- `src/render/sailcard/` — `sailcard.js` **vendored verbatim** from wind-watch `web/lib/sailcard.js` (header comment: source path + commit; `pnpm sync:sailcard` = `cp ../wind-watch/web/lib/sailcard.js src/render/sailcard/sailcard.js` when the sibling exists; `tsconfig` `allowJs` for that folder, `sailcard.d.ts` beside it); `estimate.js` = `estimateTurns` + `derive`'s `bearing` copied from `build-sails.mjs`; `frame.ts` — `frameSVG(sail, seconds)`: `cardSVG(sail, {still:false})` then apply `frameAt(sail, a)` textually (visible segments 0…`drawn−1` in `halo`/`ink`/`tr`, dots per `F.dots`, `boat` transform + heading, `live` text, `ph` x, `top` opacity, `v-*` tile texts, `furn`/`shore` opacity) — pure string work, unit-tested against `frameAt` for a = 0, 7, 14. `renderer.ts` — `renderStill(sail) → PNG Buffer` with `@resvg/resvg-js` (`fitTo width 1080`, `font: { fontFiles: [assets/fonts/Inter-*.ttf], defaultFontFamily: 'Inter', loadSystemFonts: false }`), `renderVideo(sail, out)`: 420 frames → raw RGBA piped to `ffmpeg -f rawvideo -pix_fmt rgba -s 1080x1080 -r 30 -i - -an -c:v libx264 -pix_fmt yuv420p -crf 23 -movflags +faststart out.mp4`; if the three files exceed `REPLAY_MAX_BYTES_PER_SAIL` (1 048 576) re-encode at `-crf 28`, then drop the MP4 (`video: null`, `render_status 'done'`).
- **Why resvg, not Playwright.** The Fly machine is `shared-cpu-1x` / 512 MB and already runs PGlite, the Discord gateway and the scheduler in one process. Chromium adds ~400 MB to the image and 250–400 MB RSS while rendering; a 1080² page at 420 screenshots is 20–40 s of wall time holding that memory, and the Playwright base image pins glibc/Debian choices the slim image does not make. `sailcard.js` is already pure SVG and `frameAt` a pure frame model, so a DOM buys nothing; `@resvg/resvg-js` is a 3 MB napi binary with no system deps, deterministic across runs, ~30 ms per frame (≈ 13 s CPU per sail in a background job). Cost of the choice: fonts — SF Pro is not on Linux; Inter (SIL OFL, already the web's second fallback) is bundled in `assets/fonts/`, so server renders differ from the phone's by font metrics only; `thumbSVG` and the card geometry are identical. ffmpeg comes from `apt-get install -y --no-install-recommends ffmpeg` in the runtime stage (~70 MB).
- `src/scheduler/index.ts` — job kinds `render_replay` (one at a time; on failure `render_status 'failed'`, retry twice with 10 min backoff), `shore_replay` (port of `web/tools/build-shore.mjs` query + clip into `src/render/shore.ts`; writes `shore` into `sail.json`; failure leaves no shore), `replays_retention` nightly 03:30 Pacific: `start < now − 365 d` → delete files, `deleted_at = now`; rows with `deleted_at < now − 30 d` are hard-deleted; a disk check logs when `REPLAYS_DIR` > `REPLAYS_MAX_TOTAL_BYTES` (2 GiB) and uploads answer 507 beyond it.
- Config: `REPLAYS_DIR`, `REPLAY_MAX_BYTES_PER_SAIL=1048576`, `REPLAYS_MAX_TOTAL_BYTES=2147483648`, `REPLAYS_PER_PERSON_PER_DAY=20`, `REPLAYS_PER_PERSON_MAX=300`, `PUBLIC_SITE_BASE=https://wind.watch`, `WORKER_PURGE_URL` (optional), `WORKER_PURGE_SECRET` (optional), `FFMPEG_PATH=ffmpeg`.

### 4.3 text2sail — endpoints and payloads

`POST /api/v1/auth/start` `{ "phone": "360-555-0142" }` → 200 `{ "ok": true, "ttlSeconds": 600 }` for any well-formed number, known or not; 400 `{"error":"bad_phone"}`; 429 `{"error":"rate_limited"}` + `Retry-After`.
`POST /api/v1/auth/verify` `{ "phone": "+13605550142", "code": "482913" }` → 200
```json
{ "token": "t2s_…", "expiresAt": "2027-06-10T18:00:00Z",
  "person": { "id": "uuid", "displayName": "henry", "needsName": false, "boat": "ILCA 7", "sailNo": "212946", "subscribed": true } }
```
or 400 `{"error":"invalid_code"}` (same body for wrong, expired, consumed, unknown). `POST /api/v1/auth/logout` (bearer) → 204. `GET /api/v1/me` → the `person` object; `PATCH /api/v1/me` `{ displayName?, boat?, sailNo? }` (name via `validateName`, 2–30 chars) → the person; `DELETE /api/v1/me` → 204: revokes tokens, deletes all the person's replays (files + rows) and, when the person has no identity with `notify = true`, the Person itself; otherwise the Person stays as a subscriber and the body says `{"kept":"subscription","hint":"Text STOP to leave the list"}` with 200. (App Store in-app account deletion; ADR 0001 consequences.)

`POST /api/v1/replays` (bearer, `Content-Type: application/json`, body ≤ 512 KiB):
```json
{ "clientId": "C0FFEE…", "source": "watch", "boat": "ILCA 7", "no": "212946",
  "start": "2026-12-05T19:04:09Z", "dur": 3185, "tz": "America/Los_Angeles", "venue": "Port Townsend Bay",
  "pts": [[48.10683, -122.77391, 2.8, 143, 106, 0.078], …], "man": [{ "type": "tack", "t": 130 }], "max": { "t": 811, "kt": 8.7 },
  "topBefore": 4.5, "wind": { "dir": 110, "lo": 14, "hi": 23, "station": "KWAPORTT71" } }
```
→ 201 (200 when `clientId` already exists)
```json
{ "id": "7Q2K", "url": "https://wind.watch/r/7Q2K", "still": "https://wind.watch/v1/replays/7Q2K/still.png?v=1765570000",
  "video": null, "renderStatus": "pending", "sharedAt": "2026-12-12T20:00:00Z" }
```
`video` becomes a URL once the job finishes (`GET /api/v1/replays` or the public detail shows it). Errors: 400 `{"error":"invalid","issues":[…zod]}`, 413 `payload_too_large`, 429 `rate_limited` (20/day), 507 `insufficient_storage`.
`GET /api/v1/replays` (bearer) → `{ "replays": [ { …row shape…, "url", "still", "video", "renderStatus", "sharedAt" } ] }` (mine, newest first, not deleted).
`DELETE /api/v1/replays/:id` (bearer, owner) → 204: `deleted_at = now`, files unlinked at once, public reads stop immediately, then `POST ${WORKER_PURGE_URL}` `{ "id": "7Q2K" }` with `Authorization: Bearer ${WORKER_PURGE_SECRET}` (best effort, logged). 404 for someone else's id.
Public media: `GET /api/v1/public/replays/:id/still.png`, `/replay.mp4` → file with `Content-Type`, `Cache-Control: public, max-age=31536000, immutable` when `?v` equals `rendered_at` epoch, else `max-age=60`; 404 when missing/deleted. `Accept-Ranges: bytes` for the MP4 (Hono `serveStatic`-style range support).

### 4.4 Worker (wind-watch/server)

- `GET /v1/replays/<id>/still.png` and `/replay.mp4`: `caches.default` keyed by the full URL; miss → fetch upstream with the same query, store with the upstream `Cache-Control` (min 60 s, max 1 y), pass `Range` through for the MP4. 404 cached 60 s.
- `POST /v1/internal/purge` `{ id }` with `Authorization: Bearer ${env.PURGE_SECRET}` (wrangler secret): deletes KV `t2s:replay:<id>`, every key with prefix `t2s:replays:` (`WIND.list({prefix})`), and `caches.default.delete` for both media URLs (all `?v`s cannot be enumerated; the detail is gone so nothing links them). 204; 401 otherwise; `recordUsage` kind `t2s`.

### 4.5 Web (wind-watch/web)

`lib/pages.js` `provenance(s)`: `recorded on Apple Watch with Wind Watch` when `s.source === 'watch'` or absent, `recorded with Wind Watch` for `gpx` / `other`. `sharePage` / `replay-page.js` already accept absolute `still`/`video` (from #2). Add `source` to the fixture detail. The `More replays from henry →` link filters by `user` (display name) — unchanged.

### 4.6 iOS (wind-watch/apple)

- `WindCore/Sails/SailsClient.swift` — `actor SailsClient` with `baseURL` from Info.plist `WWT2SBase` (xcconfig `WW_T2S_BASE`, default **empty** in `Shared.xcconfig`; Local sets `https:/$()/text2sail.fly.dev`); `isAvailable = baseURL != nil`. Methods: `startSignIn(phone)`, `verify(phone, code) → Account`, `me()`, `updateMe(name:boat:sailNo:)`, `upload(SailUpload) → SharedReplay`, `myReplays()`, `unshare(id)`, `signOut()`, `deleteAccount()`. Token in the keychain (`kSecClassGenericPassword`, service `$(bundle).sails`, accessible after first unlock), never in the App Group. Errors mapped to `SailsError.offline / rateLimited(retryAfter) / invalidCode / unavailable`.
- `SailUpload` encodes from `SailTrack` (it already has `pts`, `man`, `max`, `topBefore`, `wind`, `dur`, `tz`, `venue`, `boat`, `no`) + `source` + `clientId` (the phone's recording UUID).
- `SailsAccount` (`@Observable`, in `apple/Shared/`): `state: .signedOut | .signedIn(Person)`, `needsName`.
- "Sign in to get a link" sheet (`apple/WindWatch/Sails/SignInSheet.swift`): step 1 phone (`.telephoneNumber`, US formatting), step 2 code (6 boxes, `.oneTimeCode` so iOS autofills from the SMS), step 3 name (only when `needsName`). Copy in §6 slice 5. Shown by the detail screen's link row (`replays-ios`) when `SailsClient.isAvailable && state == .signedOut`; when `!isAvailable` the link row is not rendered at all (feature hidden when the endpoint is absent).
- Fixture hooks: `WW_SAILS_ACCOUNT=none|signedin|needsname`, `WW_SAILS_LINK=7Q2K` (link row shows the URL), `WW_SHEET=signin` (opens the sheet at step 1), `WW_SIGNIN_STEP=code|name`.
- Tests (`WindCoreTests/SailsClientTests`): URLProtocol stub — upload encodes the exact JSON above (snapshot), 429 maps to `rateLimited(60)`, 400 `invalid_code` maps, `isAvailable` false with empty base, keychain round-trip (macOS test host uses the data-protection keychain; skip on CI if unavailable).

### 4.7 Compatibility
- Henry's seven static sails stay served from Pages until re-uploaded; after upload they appear twice only if ids differ — slice 3 of `t2s-endpoints` de-duplicates by id, so re-upload with the **same ids** via a one-off admin script `scripts/import-static-sails.ts` (reads `../wind-watch/web/sails/*/sail.json`, inserts for Henry's person, copies files; dev/deploy-Mac only) and then delete the static copies in a follow-up PR.
- `SailTrack` decoding is unchanged; `source` is optional.
- Nothing in the forecast payload or `/v1/wind` changes.

### 4.8 Slice plan (branches `cap/replays-share/<n>`)

| n | repo | title | depends |
|---|---|---|---|
| 1 | text2sail | `replays-share 1/5: SMS-code sign-in, bearer tokens, /me (reuse the SMS Person, no subscription)` | t2s-endpoints 1 merged |
| 2 | text2sail | `replays-share 2/5: replay upload, list, unshare; files on the volume; public media routes; DbReplayStore` | 1 merged |
| 3 | text2sail | `replays-share 3/5: server renderer (resvg still, ffmpeg MP4), shore job, caps and retention, Docker` | 2 merged |
| 4 | wind-watch | `replays-share 4/5: Worker media proxy + purge hook; web provenance source word` | 3 merged, t2s-endpoints 3 merged |
| 5 | wind-watch | `replays-share 5/5: iOS SailsClient, keychain account, Sign in to get a link` | 4 merged, replays-ios list/detail merged |

## 5. Security & privacy — done 2026-12-12

Scope: an SMS-code login on a public host, bearer tokens, JSON uploads with files on disk, server-side rendering of user data, public media, a purge webhook, a keychain token on the phone.

| id | severity | finding | fix |
|---|---|---|---|
| S1 | high | SMS-code login is an SMS-pumping and enumeration target: unlimited `start` calls cost money per text and, if unknown numbers answered differently, reveal who is on the list. | Same 200 for every well-formed number; per-phone 3/15 min + 8/day, per-IP 10/15 min, both 429; codes 6 digits, 10 min, 5 attempts then burned, one open code per number; verify 10/15 min/IP; admin alert (`notifyAdmins`) when > 50 starts/hour process-wide; a `AUTH_ALLOWLIST_COUNTRY=+1` config so only NANP numbers are texted (configurable, default on). |
| S2 | high | Bearer tokens are long-lived credentials over a public API. | 32-byte random, sha256 at rest, 180 d sliding, `logout` revokes, `DELETE /me` revokes all; `Authorization` never logged (logger redaction for `/api/v1/auth` and `authorization`); HTTPS forced by Fly. On the phone: keychain, not UserDefaults/App Group; never shared with the watch. |
| S3 | high | Upload is user-controlled JSON that becomes SVG text (`venue`, `boat`, `no`, display name) rendered server-side and served as HTML on `/r/<id>`. | `sailcard.js` `esc()`s every text; zod caps lengths and character sets (`no` alphanumerics, `venue` ≤ 40 printable); resvg never executes scripts or fetches external hrefs (none are emitted); the web page escapes again. Add a test uploading `<script>` in `venue` and asserting the SVG and HTML contain `&lt;script&gt;`. |
| S4 | medium | Disk exhaustion on the one volume shared with PGlite: large or many uploads. | Body ≤ 512 KiB, pts ≤ 20 000, 20 uploads/person/day, 300 per person, 1 MiB per sail after render, 2 GiB total (507 beyond), 365-day retention nightly, failed renders cleaned. |
| S5 | medium | CPU: an MP4 render is ~13 s of a shared CPU; concurrent uploads could starve SMS handling. | Jobs run one at a time in the scheduler with a per-run budget (max 2 renders per tick); the HTTP request only renders the still. Measure on first deploy; if p95 > 20 s, lower frames to 24 fps. |
| S6 | medium | A stranger with a link learns display name, boat, sail number, venue, date/time of day, the trimmed path (≥ 100 m from start and finish), speeds and headings. Over many sails this is a pattern of life for a named person. | Signed off as the product (2c, 9c). Guards: hide-ends re-applied on the server; `at`/`lat0` coarse; no outing or person ids in any public body; unshare removes everything within a minute (proxy TTL + purge). Record in the iOS sheet copy that a shared replay is public. |
| S7 | medium | Purge webhook: a forged call could evict caches (nuisance) and a leaked secret gives nothing more. | Bearer secret via `wrangler secret`, constant-time compare, 204 even when nothing matched, rate 60/min. |
| S8 | medium | Account deletion must really delete (App Store 5.1.1(v)); keeping the Person when they are an SMS subscriber could read as not deleting. | Replays, tokens, boat/sail number are deleted in every case; the Person row survives only as the SMS subscription they still hold, and the response says so with the STOP hint. The App Store privacy answers list "phone number, display name, user content (tracks)". |
| S9 | low | `clientId` dedupe lets a user replay an old upload id; not cross-user (scoped by person). | Accept. |
| S10 | low | MP4 range requests on Fly through the Worker: `Range` passthrough with cache may store partial responses incorrectly. | Cache only full 200 responses; serve 206 straight from upstream without caching. |
| S11 | low | Fonts and ffmpeg in the image widen the attack surface marginally; ffmpeg only ever reads a pipe we write. | Pin the Debian package; no user-supplied input reaches ffmpeg arguments. |
| S12 | info | The shore job calls NOAA ENC from Fly per upload; a burst is a burst of outbound calls. | Jobs are serialised; cache by 0.01° cell for 30 days under `${REPLAYS_DIR}/_shore/`. |

**PM response.** S1 accept in full (slice 1). S2 accept (slices 1, 5). S3 accept with the test (slice 2 and 3). S4/S5 accept (slices 2, 3). S6 accept; sheet copy carries "Anyone with the link can see it" (slice 5). S7 accept (slice 4). S8 accept as written (slice 1). S9–S12 accept.

## 6. Hand-off — status: ready

Common: read repo `CLAUDE.md` "Capability loop", this dossier, `t2s-endpoints.md` §4.1 for the read shapes, the sign-off header. Branch from `main`, one commit, `pnpm check` / the wind-watch suites green, PR body with acceptance items, tests, screenshots, dossier link; progress row → `pr-open <url>`.

**Slice 1 — text2sail — `cap/replays-share/1`**
What: migrations for `auth_codes`, `api_tokens`, `people.boat`, `people.sail_no` (`pnpm db:generate`, commit `drizzle/0001_*.sql` + meta); `src/core/auth.ts` (`AuthService`, phone normalisation, throttles, token hashing, sliding expiry); `src/api/auth.ts` routes + `requireBearer`; mount at `/api/v1/auth` and `/api/v1/me` before `/api/v1`; config `AUTH_ALLOWLIST_COUNTRY`; logger redaction; `DELETE /me` semantics §4.3; admin alert at > 50 starts/hour. SMS copy exactly: `Wind Watch sign-in code: 482913. It expires in 10 minutes. If you didn't request it, ignore this text.` Tests `test/auth.test.ts`: start→fake SMS contains a 6-digit code; verify succeeds once, second use fails; wrong code ×5 burns; expiry via FakeClock; known number reuses the Person (same id) and `subscribed true`; unknown creates a Person with `notify false`, `needsName true`; throttles 429 with `Retry-After`; unknown vs known numbers return byte-identical `start` bodies; token works on `GET /me`, not after logout; `PATCH /me` rejects a 1-char name; `DELETE /me` for a subscriber keeps the Person, for an app-only person removes it. `/sim`: a "Sign-in code" panel line showing the last code texted to a fake phone. `PROGRESS.md` row; `DECISIONS.md`: "App sign-in = SMS code to the Person's number; never subscribes; tokens 180 d sliding". PR title: `replays-share 1/5: SMS-code sign-in, bearer tokens, /me (reuse the SMS Person, no subscription)`.

**Slice 2 — text2sail — `cap/replays-share/2`**
What: `replays` migration; `src/core/replays.ts` (`ReplayService`, zod schema, recompute, id, files, `DbReplayStore` wired into `App.replays`), `src/render/sailcard/` vendored `sailcard.js` + `estimate.js` + `sync:sailcard` script (no renderer yet: `still` null, `renderStatus 'pending'`); routes `POST/GET /api/v1/replays`, `DELETE /api/v1/replays/:id`, public media routes (404 until slice 3 renders); config keys §4.2; purge call (no-op when `WORKER_PURGE_URL` unset). Fixture: `test/fixtures/replay-7Q2K-upload.json` built from wind-watch `web/sails/7Q2K/sail.json` (strip `still`/`video`/`shore`/`lat0`/`stats`/`id`/`user`). Tests `test/replays.test.ts`: upload → 201 with 4-char id and `url` on `PUBLIC_SITE_BASE`; public list now has one row whose `user` is the display name and whose `thumb` starts with `<svg`; public detail equals the fixture's trimmed shape (pts count, stats within 0.01); `<script>` in `venue` escaped in `thumb`; second upload with the same `clientId` → 200 same id; other person's DELETE → 404; owner DELETE → 204, public 404, files gone; 21st upload in a day → 429; 20 001 pts → 400; 600 KiB body → 413; `trimEnds` applied even when the client sent an untrimmed track (first point ≥ 100 m from the raw start). `PROGRESS.md`, `DECISIONS.md` ("one switch: upload = shared = listed"). PR title: `replays-share 2/5: replay upload, list, unshare; files on the volume; public media routes; DbReplayStore`.

**Slice 3 — text2sail — `cap/replays-share/3`**
What: `@resvg/resvg-js` dependency, `assets/fonts/Inter-{Regular,Medium,SemiBold,Bold,ExtraBold}.ttf` + `OFL.txt`; `src/render/sailcard/frame.ts` (`frameSVG`), `renderer.ts` (`renderStill`, `renderVideo`, size budget with crf fallback and MP4 drop); still rendered inside `create()`; scheduler jobs `render_replay` (max 2 per tick, 2 retries), `shore_replay` (`src/render/shore.ts`, port of `web/tools/build-shore.mjs` with the 0.01° cell cache), `replays_retention` (03:30 Pacific); Dockerfile: `apt-get install -y --no-install-recommends ffmpeg && rm -rf /var/lib/apt/lists/*` in the runtime stage, `COPY assets ./assets`; `FFMPEG_PATH`. Tests: `frameSVG` at a = 0 / 7 / 14 agrees with `frameAt` (segment count visible, tile texts, boat opacity); `renderStill` on the fixture yields a 1080×1080 PNG (check IHDR) whose top-left pixel is `#0B0E12`; `renderVideo` is skipped when `ffmpeg` is absent (`describe.skipIf`), otherwise produces an MP4 > 50 KB in < 60 s; budget fallback drops the MP4 when `REPLAY_MAX_BYTES_PER_SAIL=1` ; retention deletes a 400-day-old replay and hard-deletes a 40-day-deleted row. Manual: `pnpm dev`, upload the fixture via curl with a token from `/sim`, open `localhost:3000/api/v1/public/replays/<id>/still.png`, compare by eye with `wind-watch/docs/design/sail-replays/reference/renders/Sail-Card.png` (font metrics may differ; layout must not). Commit the still as `docs/replays/still-7Q2K-server.png` in text2sail. `PROGRESS.md`; `DECISIONS.md` ("resvg + ffmpeg, no browser; Inter on the server"). PR title: `replays-share 3/5: server renderer (resvg still, ffmpeg MP4), shore job, caps and retention, Docker`.

**Slice 4 — wind-watch — `cap/replays-share/4`**
What: `server/src/t2s.ts` media proxy (`/v1/replays/<id>/still.png`, `/replay.mp4`, Cache API, Range passthrough uncached), `POST /v1/internal/purge` with `PURGE_SECRET` (wrangler secret; `.dev.vars.example`), tests (`t2s.test.ts`: media cached on second call, 206 not cached, purge 401/204 and KV keys gone); web `lib/pages.js` `provenance` source word + `site.test.js` assertion + fixture `source`; `docs/HANDOFF-OTHER-MACHINE.md`: set `PURGE_SECRET` on both sides (`wrangler secret put PURGE_SECRET`, `fly secrets set WORKER_PURGE_URL=https://wind.watch/v1/internal/purge WORKER_PURGE_SECRET=…`). Verify: `pnpm test && pnpm typecheck`, `cd web && node --test`. No screenshots. PR title: `replays-share 4/5: Worker media proxy + purge hook; web provenance source word`.

**Slice 5 — wind-watch — `cap/replays-share/5`**
What: `WindCore/Sails/SailsClient.swift`, `SailUpload`, `SailsError`, `KeychainToken.swift`; `apple/Shared/SailsAccount.swift`; `apple/WindWatch/Sails/SignInSheet.swift`; xcconfig `WW_T2S_BASE` (empty default; `Local.xcconfig.example` line), `project.yml` Info `WWT2SBase: $(WW_T2S_BASE)`, `./build.sh gen`; wire the detail screen's link row from `replays-ios`: `Get a link` → sheet or upload; after upload the row shows `wind.watch/r/7Q2K` with `Copy` and `Unshare…` (confirm dialog). Exact copy — sheet title `Sign in to get a link`; step 1 lead `Your replay gets a wind.watch link anyone can open. Sign in with the number you use for Text to Sail — or any mobile number.`; field label `Mobile number`; button `Text me a code`; fine print `Standard SMS rates may apply. One code, nothing else.`; step 2 lead `Enter the 6-digit code we texted to (360) 555-0142.`; link `Didn't get it? Send again` (disabled 30 s, then 429 → `Try again in a minute.`); error `That code didn't work.`; step 3 lead `What should your replays say?`; field `Display name`; helper `Shown on every replay you share.`; button `Done`; link row before sharing `Get a link`; sharing `Publishing…`; after `wind.watch/r/7Q2K` with `Copy`; note under it `Anyone with the link can see this replay; it is also listed on wind.watch/replays.`; unshare dialog title `Unshare this replay?`, body `The page and the listing disappear within a minute. Your copy stays on this phone.`, buttons `Unshare` (destructive) / `Keep`; offline `No connection. Try again when you're online.`; unavailable (5xx) `Sharing isn't available right now.` Settings/menu row (menu from `nav-and-menu`): `Sails account · (360) 555-0142` → `Sign out`, `Delete account…` (dialog: `Delete your sails account?` / `Your shared replays and link are removed. If you're on the Text to Sail list, text STOP to leave it.` / `Delete` / `Cancel`). Fixture hooks §4.6; `WW_T2S_BASE` empty ⇒ link row absent. Tests §4.6 + a `SailsAccount` state test. Screenshots `docs/screenshots/replays-share/`: `ios-signin-phone.png`, `ios-signin-code.png`, `ios-signin-name.png`, `ios-link-row.png`, `ios-unshare.png` (iPhone 18 Pro, `WW_FIXTURE=1 WW_SAILS=3 WW_SAILS_ACCOUNT=… WW_SHEET=signin`). Verify: `swift test`, `./build.sh all`. PR title: `replays-share 5/5: iOS SailsClient, keychain account, Sign in to get a link`.

### Slice 1 notes (Claude Code, 2026-12-12)

- **An app-only Person's first text starts the SMS signup.** Verify creates an unknown number's Person with an empty name and `notify false`. Without a change, that Person texting SAIL would skip signup (the identity already exists) and never be asked for a name or opted in. The handler now gives an active, nameless SMS Person whose identity has `notify false` the normal welcome, sets `notify true` and asks for the name. The keyword flow stays the only opt-in, as §4.2 requires.
- **Outside `AUTH_ALLOWLIST_COUNTRY` → 400 `bad_phone`**, not a silent 200: the country isn't a secret, and the app would otherwise wait for a text that never comes. A failed carrier send → 503 `sms_failed`. A banned Person's correct code → `invalid_code`.
- `PATCH /me` `sailNo` follows the upload's `no` rule (≤ 12, `[A-Za-z0-9 -]`). `boat` ≤ 24, no control characters or `<>`. Empty → null.
- `DELETE /me` for an app-only Person reuses the admin "remove" (their outings are cancelled first). Replays join it in slice 2.
- Throttles, the burst counter and the hourly alert are in memory on `App.auth` (one machine). The alert is one admin SMS an hour: `Text to Sail: N app sign-in codes requested in the last hour. Check /admin for abuse.`
- `/sim` has an "App sign-in" panel (the last code texted to a fake phone, plus a field to request one), shown in text2sail `docs/screenshots/replays-share-1-sim.png`.

### Slice 2 notes (Claude Code, 2026-12-13)

- **The upload is the full recording, and hide-ends happens on the server, once.** §4.2 says "re-apply `trimEnds` (idempotent)", but `trimEnds` isn't idempotent: it measures from the first point it's given, so a client-trimmed track loses another ~100 m at each end. `publishReplay` (text2sail `src/core/replays.ts`) is a port of `build-sails.mjs` `publish()`:
  - hide ends;
  - `topBefore` from the hidden start;
  - `lat0` over all fixes;
  - dist recomputed from the points;
  - top = the client's `max.kt` capped at the points' maximum;
  - ≈ tacks via `estimateTurns` when there are no maneuvers.

  Uploading the untrimmed 5 Dec recording (`sail-7Q2K-raw.json`) publishes exactly the static 7Q2K: the same 1509 points, `topBefore` 4.5, same stats except dist 5.03 against the watch's 5.04.
- **The test fixture is therefore the raw recording**, not `sail.json` stripped as §6 says. `test/fixtures/replay-7Q2K-upload.json` is the raw recording; `sail-7Q2K-published.json` is the expected detail. A trimmed upload is still accepted and still private, just shorter (tested).
- **For slice 5 (iOS):** `SailUpload` should send the untrimmed recording when the phone has it. Today `SailStore` keeps only the published `SailTrack`, so either keep the raw fixes beside it (replays-record) or accept the double trim for imported sails.
- **Maneuver types are kept as sent** (any short lowercase word). The watch records `stop` too; the static sails keep it; the card counts only tack/gybe; Swift maps unknown kinds to `.other`.
- **Errors beyond §4.3:**
  - the 300-per-person cap is 429 `too_many_replays` (no `Retry-After`);
  - a track that never got 100 m from its start is 400 `invalid` on `pts`, as the Swift builder refuses it.
- **The display name is filled in at read time** (rename → every replay follows). `sail.json` on disk holds no person, no `still`/`video`.
- **`stats`/`wind` in list rows** are rebuilt in the static sails' key order (jsonb sorts keys).
- **Media routes are live but 404** until slice 3 writes the files. Immutable for a year when `?v` is the render time, otherwise 60 s; single byte ranges.
- **The `clientId` after an unshare is free again:** a re-upload is a new replay with a new link.
- `sailcard.js` is vendored with a source-commit header (`pnpm sync:sailcard [--check]`), with `allowJs` so the build ships it. `estimateTurns` is ported to TypeScript (`estimate.ts`), not copied as JS.

### Slice 3 notes (Claude Code, 2026-12-13)

- **The still is rendered in the upload request; the shore and the MP4 follow as jobs.** So the 201 already carries `still`, while `renderStatus` stays `pending` until the MP4. Order: `shore_replay` → `render_replay`, and the render redraws the still with the shore in it. With `REPLAY_SHORE=off` (the test default) the render is queued directly. If the shore job is still failing after its retries, the render runs without a shore.
- **`renderStatus` values:** `pending` → `done` | `still` (over the 1 MiB budget even at crf 28: no MP4, sail stays shared) | `failed` (the partial MP4 is removed, the still is kept). Slice 5's link row should treat `still` and `failed` like `done`, minus the video.
- **The scheduler gained `registerJob`** (per-tick cap, retries a minute apart via `data.attempt`, give-up hook), so the render and shore jobs share the `jobs` table with `join_digest`. Retention runs as a scheduler step and records each Pacific day it ran as a `done` job keyed by the date.
- **Retention unshares by `shared_at`** (365 d), not by sail date. Unshared rows go after 30 d. The shore cache is pruned at 30 d.
- **resvg collapses a `<tspan>`'s leading space** (`Wind Watch`, `8.7 kt top`). `forResvg` turns it into a no-break space before rasterising, and the vendored `sailcard.js` is untouched.
- The still shows the display name at render time. A rename shows on the page at once, on the image only after a re-render (there is no re-render on rename yet).
- New config: `REPLAY_FPS` (30; S5's lever) and `REPLAY_SHORE`. The image sets `REPLAYS_DIR=/data/replays`.

### Slice 4 notes (Claude Code, 2026-12-13)

- **Media proxy** (`server/src/t2s.ts` `serveMedia`): `caches.default` keyed by the full URL, `?v` included. A 200 is kept for the upstream max-age clamped to 60 s … 1 y; a 404 for 60 s; a 5xx is passed through with `no-store`. A `Range` request always goes upstream and its 206 is never cached (S10). An id outside `REPLAY_ID` 404s in the Worker. The upstream timeout is 15 s, since an MP4 is about 1 MB. `Access-Control-*` headers are unchanged (DESIGN §4.4 pins them; `<video>` range loads don't preflight).
- **Purge** (`purge`): bearer secret with a constant-time compare; 401 when `PURGE_SECRET` is unset; 429 past 60 a minute (per isolate, in memory); 400 for a body without a string `id`; 204 otherwise, including ids that never existed. It deletes `t2s:replay:<id>`, every `t2s:replays:*` key, and both media URLs without `?v` on the request origin and `wind.watch`. `t2s:next` is left alone. GET → 405.
- **Provenance**: `sourceWords(s)`: absent or `watch` → `recorded on Apple Watch with Wind Watch`; `gpx`/`other` → `recorded with Wind Watch`. This reverses the 9 Dec drop (fdc4cfe, "sails will come from any GPX file") with the source-aware wording §4.5 specifies. The seven static pages were rebuilt (`build-site.mjs`) and now carry the watch wording. `fixtures/t2s/replay-7Q2K.json` gains `source: 'watch'`; `t2s-fixtures.test.js` allows that one extra key.
- **Gap, for a text2sail follow-up:** text2sail's public detail (`publishReplay` in `src/core/replays.ts`) doesn't include `source`. It is validated and logged but not written to `sail.json`. Until it is, every API replay reads as watch-recorded. The fix is one line, `source: u.source`, in `publishReplay`'s `detail`; the wind-watch side needs nothing more.
- `PURGE_SECRET` in `.dev.vars.example`; deploy steps for both secrets are in `docs/HANDOFF-OTHER-MACHINE.md` §2.

### Slice 5 notes (Claude Code, 2026-12-14)

- **`SailsAccount` lives in WindCore (`Sails/SailsAccount.swift`), not `apple/Shared/`**, so `swift test` covers its
  states (signed out → code → name → signed in → 401 → signed out). The app creates one in `WindWatchApp` and puts it in
  the environment. The words are `SailsCopy`, verbatim from §6.
- **The keychain item holds the token and who it is**: token, E.164 number, expiry and the last `/me` person, as one
  JSON blob (service `<bundle id>.sails`, `AfterFirstUnlockThisDeviceOnly`, not synced). The menu row shows the number
  without a network call. On macOS (tests) it uses the login keychain; the round-trip test returns early when no
  keychain is usable.
- **A 401 anywhere signs out**: the token leaves the keychain and the next `Get a link` opens the sheet again.
- **`WW_T2S_BASE` empty, `$(…)` unexpanded, or not http(s) → unavailable**: no link row, no menu row, no `Unshare…`.
  The `WW_SAILS_ACCOUNT` fixture turns the feature on without a network: any code but `000000` signs in, a share
  answers `7Q2K` after 1.2 s.
- **The upload is the trimmed track the phone keeps** (`SailUpload(summary:track:)`, `clientId` = the store's dedupe
  key). The server hides ends again, so a shared sail loses about another 100 m at each end (slice 2 notes). Keeping
  the raw fixes is the open 12c question for Henry; nothing here blocks changing it later.
- **`dur` is sent as an integer** (the server's zod `.int()`), at least 60. `venue` is cut to 40 characters.
- **`SailSummary.sharedURL`** sits beside `sharedId` and holds the link text2sail returned, so the phone never builds
  `wind.watch` URLs itself. Indexes from before this slice still decode.
- **Unshare is in the ⋯ menu, beside Delete** (`Unshare…`, then the §6 dialog). A 404 from text2sail counts as
  already unshared.
- **Deleting a shared sail leaves the link up**. The delete dialog then says
  `It is removed from this iPhone. Its link stays up: unshare it first to take it down.`; the original wording,
  "Nothing is shared yet", would be false. Unsharing as part of the delete can come later if Henry wants it.
- **Delete account**: when the server keeps a Text to Sail subscription (`{"kept":"subscription"}`), an alert says
  `Account deleted. You're still on the Text to Sail list: text STOP to leave it.` Every local link is forgotten
  either way.
- Extra screenshots: `ios-get-link.png` (signed out), `ios-menu-account.png`, and `ios-no-base.png` (no base: no row).
- Device-only: SMS autofill of the code and a real upload against text2sail (`HANDOFF-OTHER-MACHINE.md`).

## 9. Ship

Slice 1 PR: https://github.com/henryrose/text2sail/pull/10

Slice 2 PR: https://github.com/henryrose/text2sail/pull/11

Slice 3 PR: https://github.com/henryrose/text2sail/pull/13
Slice 4 PR: https://github.com/henryrose/wind-watch/pull/26
Slice 5 PR: https://github.com/henryrose/wind-watch/pull/28
