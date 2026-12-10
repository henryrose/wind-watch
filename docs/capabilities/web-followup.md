# Capability: web-followup

Queue #1 · repos: wind-watch · matrix rows: web clean-up remainder; Text to Sail ahead of the app (home) · opened 9 Dec 2026

Sources: `docs/design/web-cleanup/HANDOFF.md`, `docs/design/web-cleanup/FOLLOWUP-2026-12-09.md` (A and C), `docs/design/web-app-awareness/HANDOFF.md` §1.4.

## 1. PM · coherence — done: 2026-12-09

**What it is.** The last four items of the web clean-up, plus putting Text to Sail ahead of the iPhone app on the home page.

**Who, when.** Anyone landing on wind.watch — a local sailor checking tomorrow's wind, or a stranger arriving from a replay link. The home page is the one page most visitors see; today it pitches the app three to four times and Text to Sail once, below it.

**The job nothing else does.** Makes the site lead with the thing that gets a local sailor on the water this week (the SMS list) instead of the thing that is a nicer way to read the forecast (the app), and finishes the "say each thing once" pass so the first screen is the forecast and only the forecast.

**Neighbours.** Depends on `web-cleanup` (shipped 9 Dec) and the banner rule in `web-app-awareness` §1.4. Depended on by `text-to-sail-upcoming` (#6), which adds the Next-sail line and the sailable nudge to the card and page this capability reorders — those two items are **not** in scope here. Must not duplicate: a second Text to Sail pitch beyond nav + card + footer; a third App Store link.

**Simplest version.** Eight small changes, no new data, no new pages:
1. Banner above the chart only on iOS browsers without the Smart App Banner (restore §1.4). Desktop and Safari iOS: nothing above the chart.
2. `/r/<id>/`: drop the "Replay" heading over the buttons.
3. Replays row: `ILCA 7 · sail 212946` (space both sides of the dot).
4. Text to Sail sample-conversation image: the conversation as alt text (or a visually hidden transcript).
5. Home: Text to Sail card directly under the hourly table; app card after it.
6. Home header action: `Text SAIL to join a sail →` (`sms:` on phones, `/text2sail/` elsewhere); `iPhone & Watch app` moves to the footer's first line.
7. Nav order everywhere: `Forecast · Text to Sail · Sail Replays`.
8. App card to one row on desktop (icon · one line · QR · button); card title for Text to Sail: `Going sailing this week?`

Verdict: serves a real purpose; keep. Nothing to fold.

## 2. PM · surfaces — done: 2026-12-09

| Surface | Verdict | Why |
|---|---|---|
| Web | belongs | It is the web; every change is on wind.watch pages. |
| iOS | no | iOS gets its Text to Sail entry through `nav-and-menu` (#4) and `text-to-sail-subscribe` (#7); nothing here applies to the app. |
| watchOS | no | By rule the watch carries forecast only; no promotion of anything. |
| SMS | no | Text to Sail is the SMS product; this capability only points at it. SMS copy is unchanged. |
| Discord | no | Same as SMS. |

Gate 1: confirmed by Henry 2026-12-09 — web only.

## 3. Designer · UX — done: 2026-12-09

Canvas row: **web-followup — Text to Sail first, last clean-up fixes** (three boards: desktop home, phone home in the Chrome-iOS case, `/r/7Q2K/` without the heading). Handoff: `docs/design/web-followup/HANDOFF.md` (eight changes with exact copy and sizes, removed list, acceptance, Claude Code prompt).

Judgement: the reordered home page reads in the same grammar as the Sail Replays and web-cleanup rows — one header, one footer, cards under the table in the existing `card` surface, nothing above the chart on desktop. Removed rather than added: the desktop banner, the app card's second row (complication drawing and captions), the header app link (now a footer word), and the replay page's "Replay" heading; the home page ends up with two App Store links instead of four. One deviation from §1: the phone app card keeps a `Get it` pill rather than the full store label, because at 390 px the one-row card has no room for seven words; and the strip board shows the Chrome-iOS case only, since that is now the only case the strip exists.

## 4. Engineer · technical design — done: 2026-12-09

**Where the code already is.** The handoff was written against the live site before `491c4f4` (PR #5, "Web clean-up
follow-up", deployed per progress WF7). On `main` today: the strip is built by `app.js` only when
`shouldShowStrip({ua, maxTouchPoints, dismissedAt})` (`lib/awareness.js`: iOS UA, not Safari, `localStorage.appStripDismissed`
older than 30 d) says so (1); `/r/<id>/` has no heading — the pill's word is `replays.css` `.pill::after` (2); `identity()`
in `lib/pages.js` renders `ILCA 7 · sail 212946` with real spaces (3); the sample thread on `/text2sail/` is a `div.phone`
with `role="img"` and a speaker-prefixed `aria-label` (4); home order is table → `.t2s-card` ("Going sailing this
week?") → `.app-card` (5); `siteHeader` carries `Text SAIL to join a sail →` and `siteFooter` the app link (6); nav is
`Forecast · Text to Sail · Sail Replays` on all 13 pages (7). `web/test/site.test.js` already asserts all of these
(95 web tests, green). The tagline named in (6) no longer exists in the header (web-cleanup §1); nothing to keep.

**What remains, per item.**

| # | State on main | Work |
|---|---|---|
| 1 | logic done | copy only: `STRIP_HTML` in `app.js` sub-text → ` — the 12-hour strip as a complication.`, pill → `Get it`. ✕ is already 32×32 with `aria-label="Dismiss for 30 days"`. |
| 2, 3, 5, 7 | done | verify-only; existing assertions stay. |
| 4 | done, different shape | the "image" is HTML; `role="img"` + `aria-label` is the equivalent of alt. Six messages, under the ~8-line rule, so no hidden `<ol>`. No change. |
| 6 | done, gate differs | `HEADER_JS` decides with `matchMedia('(pointer: coarse)')`; the handoff says user agent. Switch (below). |
| 8 | half done | desktop is one row but keeps title/tag, 56 px QR, body text and the complication drawing for phones. Rebuild the card (below). |

**(6) header `sms:` gate.** `(pointer: coarse)` is true on iPads and touch-screen laptops, where `sms:` dead-ends; the
handoff's rule names phones. In `lib/pages.js` add `export const PHONE_UA = /iPhone|iPod|Android/;` and
`export const isPhoneUA = ua => PHONE_UA.test(ua);`, and build `HEADER_JS` as
`"(function(a){if(" + PHONE_UA.source wrapped as a literal + ".test(navigator.userAgent))a.href=a.dataset.sms;…"`.
Then `node web/tools/build-site.mjs` restamps the 6 static pages and regenerates `/replays/` and the 7 `/r/<id>/` pages
(all 13 change by one line). No CSS change; `data-sms`/`data-event` attributes and the event listener stay.

**(8) app card.** `index.html`: replace the `.app-card` body with one row — one icon SVG (the 40 px one; drop the 48),
`<p class="app-card-line"><strong>Wind Watch for iPhone and Apple Watch.</strong> <span class="app-long">The same forecast as a
watch-face complication, the now readout a glance away, up to 12 saved spots. Free.</span><span class="app-short">The forecast as
a watch-face complication. Free.</span></p>`, the existing QR SVG at 96 (same path data, `aria-label` unchanged), and the
store pill with `<span class="store-long">Get it on the App Store</span><span class="store-short">Get it</span>`. Remove
`.app-card-head/-text/-title/-tag/-body/-art`, both `<figure>`s, `#comp-host` and the captions.
`styles.css`: `.app-card { display:flex; align-items:center; flex-wrap:wrap; gap:20px; padding:14px 20px }`, `.app-card-line
{ flex:1 1 320px; min-width:0; font-size:14px; line-height:19px; color:var(--ink-secondary) } strong { color:var(--ink-primary) }`,
`.store-btn { font-size:14px }`, `.app-short, .store-short { display:none }`; `@media (min-width: 900px) { .app-card { flex-wrap:nowrap } }`;
in the existing `(max-width: 599px)` block replace the app-card rules with `.app-icon { width:36px; height:36px }
.qr, .app-long, .store-long { display:none } .app-short, .store-short { display:inline }`. Delete the `(min-width: 600px)`
one-row block, `.app-card-fig/figcaption/.cap-*`, `.comp-host`, `.comp-mini`, `.cm-*`, and the two `.comp-mini` lines in the
`.state-old/.state-horizon` desaturation selector. `app.js`: delete `comp`, `drawComp`, `renderComp` (call sites at the
first-run render and after `render`), the `ResizeObserver` block in `installAwareness`, and the `compMiniHtml` import
(`COMPACT_MAX` stays; the table uses it). `lib/awareness.js`: delete `compMiniHtml`, `next12`, `RAMP_DARK`, `KITE`, `f1` and the
`derive.js` imports they used; `test/awareness.test.js` loses its `next12`/`compMiniHtml` cases (keep the platform and strip ones).

**Tests (`web/test/site.test.js`).** Home test: drop the `app-card-tag` assertion; add
`assert.match(html, /<strong>Wind Watch for iPhone and Apple Watch\.<\/strong>/)`, `assert.match(html, /class="qr" width="96" height="96"/)`,
`assert.match(html, /<span class="store-long">Get it on the App Store<\/span><span class="store-short">Get it<\/span>/)`,
`assert.doesNotMatch(html, /comp-host|<figcaption|cap-wide|cap-narrow|app-icon-48/)`, `assert.doesNotMatch(read('styles.css'), /comp-mini|\.cm-/)`,
and `assert.match(read('styles.css'), /@media \(min-width: 900px\) \{[^}]*\.app-card \{ flex-wrap: nowrap/)`.
Chrome test: replace the `sh-act` regex's companion with `assert.match(head, /\/iPhone\|iPod\|Android\/\.test\(navigator\.userAgent\)/)` and
`assert.doesNotMatch(head, /pointer: coarse/)`; new unit test `isPhoneUA`: true for the `chromeIOS`, `safari`, `android` UAs in
`test/awareness.test.js`'s table, false for `macSafari` and `ipadSafari` (iPad: `/text2sail/`). Strip copy: new test reads `app.js` and
asserts `/— the 12-hour strip as a complication\./` and `/data-event="app_strip">Get it<\/a>/`, and `assert.doesNotMatch(app, /detailed forecast/)`.
Net count: 95 − 2 (awareness drawing) + 2 = 95.

**Screenshots** → `docs/screenshots/web-followup/`: `/` at 1280 (`?fixture=1&state=fresh`, dark and light) and 390
(`?fixture=1&strip=1` under a Chrome-iOS UA for the strip; and without), `/` at 900 and 899 for the wrap, plus
`/replays/` and `/r/7Q2K/` at 1280 and 390 once (the restamped header). Compare with `docs/design/web-followup/reference/renders/`.

**Deploy note.** `web/deploy.sh` copies `index.html app.js styles.css site.css lib/ replays r text2sail …` whole, then
`tools/version-assets.mjs` stamps `?v=`; every file touched here is already in that list, nothing to add. Deploy stays
with the other Mac (CLAUDE.md "Capability loop"). text2sail: untouched — `web/text2sail/*` only receive the restamped
header line from `build-site.mjs`; the text2sail repo is not involved.

**Awkward in the handoff.** (a) Five of eight items are already live; the dossier and PR bodies should say "verified on
main" rather than re-implement. (b) Item 4 asks for `alt`; the thread is markup, so `role="img"` + `aria-label` is the
honest form. (c) `(pointer: coarse)` vs UA — the UA rule is adopted because it is what the handoff states and it keeps
iPads on `/text2sail/`. (d) The handoff keeps the sailable nudge out of scope; `#nudge` (§C7) is already on main and stays
untouched — it belongs to `text-to-sail-upcoming`'s acceptance, not this one's.

**Slice plan** (branches `cap/web-followup/<n>` from `main`, PR titles `web-followup <n>/2: …`).

1. **`web-followup 1/2: phone-only sms: header, strip copy, acceptance checks`** — `lib/pages.js` (`PHONE_UA`,
   `isPhoneUA`, `HEADER_JS`), 13 restamped pages, `app.js` `STRIP_HTML` copy, the test changes for (1) and (6), and the
   PR body ticks acceptance items 2, 3, 4, 5, 7 against main with the assertion names. Verify: `cd web && node --test`
   (95 green, `build-site.mjs --check` clean), one 390 px Chrome-iOS strip screenshot, `/r/7Q2K/` header at 1280.
   Under an hour; mechanical, every page changes by one line, so it is reviewed on its own.
2. **`web-followup 2/2: app card in one row, complication drawing removed`** — `index.html`, `styles.css`, `app.js`,
   `lib/awareness.js`, `test/awareness.test.js`, `test/site.test.js`, `progress.md`, the home screenshots at 1280 / 900 /
   899 / 390 in both schemes. Verify: tests green, no `comp-host` in the DOM, card one row at ≥ 900 and two rows at 899,
   phone shows `Get it`, exactly two `apps.apple.com` links on `/`, `/ios` still in `_redirects`. Half a day; the only
   slice with layout and dead-code removal, kept apart so a visual regression cannot hide behind the restamp diff.

Two slices rather than three: the handoff's "four clean-up fixes" are already shipped, so a slice for them would be empty.

## 5. Security & privacy — done: 2026-12-09

Scope: HANDOFF.md (eight web-only changes) + §4. No new storage, cookie, endpoint or payload field. The only
client-side state is the existing `localStorage.appStripDismissed` (a timestamp, never sent anywhere, read once per
load; effectively unbounded retention, harmless). The UA gate (`PHONE_UA`, `isIOS`/`isIOSSafari`) runs in the browser
and reveals nothing to the server. GA4 click events (`t2s_header`, `t2s_card`, `app_strip`, …) carry an event name
only. A stranger learns nothing new from this change; `sms:` links cannot send without the user tapping Send, so a third
party cannot cause texts or SMS cost through the page — the cost surface stays the published number itself.

| id | severity | finding | fix |
|---|---|---|---|
| S1 | medium | The home card and header are now opt-in calls-to-action carrying the keyword (`Text SAIL to …`) with no SMS disclosure. CTIA / 10DLC campaign vetting expects every CTA that invites the keyword to state program name, frequency, "Msg & data rates may apply", STOP/HELP and link terms + privacy. `/text2sail/` has the line (`.fine`); `/` does not. | Add one `fine` line under the t2s-card buttons: *Message frequency varies. Msg & data rates may apply. Reply STOP to opt out, HELP for help. [SMS terms] · [Privacy]* (links to `text2sail/terms.html`, `text2sail/privacy.html`). Header link is acceptable as a pointer if the card beneath carries the disclosure; otherwise keep its href `/text2sail/` everywhere. |
| S2 | low | `PHONE_UA = /iPhone\|iPod\|Android/` matches Android tablets (UA has `Android` without `Mobile`), which usually have no telephony: `sms:` dead-ends there, the case the gate was changed to avoid for iPads. | `/iPhone\|iPod\|Android.*Mobile/`; add an Android-tablet UA to the `isPhoneUA` false cases. |
| S3 | low | Smart App Banner `app-argument` is rewritten to `location.href` on `/`, so any query string (`?lat&lon`, `?fixture`, `?strip=1`) is handed to the app when the user taps Open. A crafted shared link therefore reaches the app's URL handler. (Pre-existing; the change keeps the meta.) | Confirm the iOS handler validates `lat`/`lon` ranges and ignores unknown params; or restrict the rewrite to `origin + pathname` plus whitelisted `lat`/`lon`. |
| S4 | low | `/text2sail/index.html` publishes a personal Gmail address in plain `mailto:`; the site footer's `mailto:windwatch@…` is plain too (not obfuscated, contrary to the brief's assumption). Scrape target; the header restamp touches this page. | Point the text2sail contact at the same role address as the footer (`CONTACT`), or render both addresses via a tiny JS join / Cloudflare email obfuscation. |
| S5 | info | Transcript as accessible text (`role="img"` + `aria-label`, or hidden `<ol>`) is read by every crawler and screen reader; today it names a real first name and venue. Keep it synthetic: no real phone numbers, surnames or addresses in the sample thread. | No change now; rule for future edits of the sample. |
| S6 | info | `?strip=1` forces the strip on any platform (test hook). Harmless: static copy, App Store link only. | None. |
| S7 | info | App Store links from a web page and a self-drawn "Get it" strip for non-Safari browsers break no Apple rule; Smart App Banner remains the Safari path. GA4 runs without a consent prompt (pre-existing, US-only audience, no PII events). | None for this capability; revisit consent if the audience widens. |

Add to slice 1: S1 disclosure line and S2 regex (both one-liners, covered by `site.test.js`). S3/S4 are backlog items.

**PM response (stage 1 voice), 9 Dec.**
- S1 (medium) — accept, two ways. (a) The header action no longer prefills an SMS: it links to `/text2sail/` on every device, where the full disclosure lives; one more tap on a phone, zero compliance exposure in the header. (b) The home card keeps its `sms:` button and gains one 12 px `fine` line under the buttons: *Msg & data rates may apply. Reply STOP to unsubscribe, HELP for help. [Terms] · [Privacy]*. Added to slice 1.
- S2 (low) — accept: `Android.*Mobile` in the phone gate (card button only, now that the header is a page link). Slice 1.
- S3 (low) — accept in principle; the fix belongs to the app's universal-link handler (`app-awareness`, queue #11). Recorded there; no change here.
- S4 (low) — accept: replace the plain `mailto:` on `/text2sail/` with the obfuscated contact link the rest of the site uses. Slice 1.
- S5–S7 — noted; transcript stays synthetic (it is the sample conversation, no real numbers or names).

**Slice plan after the review** (supersedes stage 4's list where they differ):
1. `web-followup 1/2` — header action → `/text2sail/` everywhere (drop the UA gate for it); card button gate `Android.*Mobile`; disclosure line under the card buttons; strip copy; `/text2sail/` contact link obfuscated; tests; PR body ticks the items already on `main`.
2. `web-followup 2/2` — one-row app card at desktop and phone; delete `compMiniHtml`/`next12` and their tests; screenshots 1280/900/899/390.

Gate 2: accepted by Henry 9 Dec — header links to `/text2sail/`; card keeps the `sms:` button with the disclosure line; two slices.

## 6. Engineer · implement — status: ready (run in Claude Code)

Slice 1 prompt — run in a terminal, in the repo, with `claude`:

> Read `CLAUDE.md` (the "Capability loop" section), `docs/capabilities/web-followup.md` (all of it; stage 5's PM response supersedes stage 4 where they differ) and `docs/design/web-followup/HANDOFF.md`. Create branch `cap/web-followup/1` from `main`. Implement slice 1 only: (a) the home header's Text to Sail action is a plain link to `/text2sail/` on every device, label `Text SAIL to join a sail →` → change the label to `Join a sail by text →` since it no longer prefills; (b) the home card keeps its `sms:` button; its phone gate uses `/iPhone|iPod|Android.*Mobile/`; (c) one 12 px `fine` line under the card's buttons: "Msg & data rates may apply. Reply STOP to unsubscribe, HELP for help." followed by links `Terms` → `/text2sail/terms.html` and `Privacy` → `/text2sail/privacy.html`; (d) the iOS strip copy per the handoff; (e) on `/text2sail/` replace the plain `mailto:` Gmail with the site's obfuscated contact link. Add or adjust assertions in `web/test/site.test.js` for each (header href, gate pattern, disclosure text and links, no plain Gmail). Run `cd web && node --test` (all green) and `node tools/build-site.mjs`. Retake `docs/screenshots/web-home-*.png` at 1280 and 390 and `/text2sail/` at 390. Add a `progress.md` entry under "Web clean-up" titled "web-followup 1/2". One commit, with the attribution lines from your session. Then `gh pr create` against `main`, title `web-followup 1/2: header links to Text to Sail, card disclosure, phone gate, contact link`, body: what changed, the dossier items this closes (including those already on main from PR #5, ticked), tests run, screenshots, link to `docs/capabilities/web-followup.md`. Paste the PR URL into the dossier's stage 9 section and commit that on the same branch.

Slice 2 prompt — after slice 1's PR is open:

> Same reading as slice 1. Branch `cap/web-followup/2` from `main`. Implement slice 2 only: the app card as one row at desktop (icon · one sentence · QR · `Get it on the App Store`) and the phone layout per the handoff (`Get it` pill); remove the complication drawing from the card (`compMiniHtml`, `next12`) and their tests; keep the QR and `/ios`. Update `site.test.js`, run the web tests and `build-site.mjs`, retake home screenshots at 1280, 900, 899 and 390. `progress.md` entry "web-followup 2/2". One commit, PR titled `web-followup 2/2: one-row app card`, same body shape. Record the PR URL in the dossier.

**Slice 1 decisions (implementation, 2026-12-09).**
- Card button: there was no phone gate on it before. The markup keeps `sms:` (so it works without JavaScript); `app.js` points it at `/text2sail/` when `isPhoneUA` (`lib/awareness.js`) is false.
- S4: the site has no obfuscated contact link; the footer's Contact is a plain `mailto:` to the role address. `/text2sail/` now uses that same address behind "Contact us", so the personal Gmail is gone from that page but nothing is obfuscated. `/text2sail/terms.html` and `/text2sail/privacy.html` still publish the Gmail: they are SMS legal pages outside this slice. **Open for Henry:** change those two as well?
- Strip: the phone rule that wrapped the pill under the words existed for the long label; removed, so the strip is the one row the handoff draws.
- Screenshots use the light scheme; the renders are dark.

**Slice 2 decisions (implementation, 2026-12-09).**
- The wrap below 900 px is explicit: the sentence's flex basis is the full width less the icon. Stage 4's `1 1 320px` still fits on one row at 899.
- Review comment on PR #8 (Henry): at 899 px the hour labels ran into the Beaufort key. The phone drawing was being stretched to 2.2×, so 600–899 px now has its own chart style (`CHART_STYLES.tablet`, `chartStyleFor`); the hover hint gets its own row under 800 px. `/compare.html` has the same stretch at those widths (hour labels spill out of the card); not changed here.

## 7. Engineer · verify — done 2026-12-09

Slice 1: `cd web && node --test` 96 green, `build-site.mjs --check` clean. Headless DOM check: Chrome-iOS UA gives the strip and `sms:`; Mac UA gives no strip and `/text2sail/`; header is `/text2sail/` on both. Handoff acceptance 1 (strip; the ✕ / 30-day logic is unchanged and unit-tested, not re-tapped), 4 (nav) and 6 (no replay heading) pass; 3 is superseded by gate 2.

Slice 2: `cd web && node --test` 95 green (the two complication-drawing tests are gone), `build-site.mjs --check` clean. Screenshots at 1280, 900, 899, 390: one row, one row, two rows, one row with `Get it`. Handoff acceptance 5 (app card one row at ≥ 900) and the two App Store links pass.

## 8. Engineer · regression — done 2026-12-09

Slice 1: server 133 tests + typecheck, WindCore 197 tests, web 96 tests green. `apple/` unchanged, so no app build. The web-cleanup acceptance list is asserted by `site.test.js`.

Slice 2: server 133 + typecheck, WindCore 197, web 95 green. `apple/` unchanged, so no app build.

## 9. Open the PR — status: both slices opened

Slice 1 PR: https://github.com/henryrose/wind-watch/pull/7

Slice 2 PR: https://github.com/henryrose/wind-watch/pull/8
