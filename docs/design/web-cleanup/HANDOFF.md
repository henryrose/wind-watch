# wind.watch — clarity cleanup, design handoff

*9 Dec 2026.* A review of every live page on wind.watch (`/`, `/replays/`, `/r/<id>/`, `/compare.html`, `/privacy.html`, `/text2sail/`, `/text2sail/terms.html`, `/text2sail/privacy.html`) for clarity and usability. **Nothing a visitor can do today is removed.** What goes is repetition, developer-facing labels, and one-off headers and footers. Build order is the order below; each item is independent.

Related: `docs/design/web-app-awareness/HANDOFF.md` (the rule this restores for the app banner), `docs/design/sail-replays/HANDOFF.md` (nav and footer as drawn there).

---

## 1. One nav, one footer, every page

Today `/`, `/replays/` and `/r/<id>/` carry the three-item nav; `/compare.html`, `/privacy.html` and `/text2sail/` each have their own header (compare and privacy have two links to home in the top bar; Text to Sail has a back link plus its own brand row). Footers differ on every page.

**Header, every page:** lockup (icon + "Wind Watch") → `/` · nav `Forecast · Sail Replays · Text to Sail` (active item white with the 2 px underline, others `ink.secondary`) · right: `iPhone & Watch app →`. One home link, the lockup. No "← Forecast" back links; the nav is the way back.

**Footer, every page, two lines:**

```
Wind Watch · weather data by Open-Meteo.com          Temperature °F | °C   (toggle only on pages with a chart)
Sail Replays · Text to Sail · Privacy · Contact      Built with love by Wilder Roses
```

- "HRRR 3 km" leaves the footer everywhere. The trust line already carries the run (`HRRR 15Z`) where it matters; About and `/compare.html` explain the model.
- "Compare models" leaves the footer (see §3).
- Text to Sail keeps its page-specific footer links (Privacy policy, SMS terms, © Text2Sail) as a third line under the shared footer, not instead of it.
- `/text2sail/` keeps its tagline "Port Townsend small-boat sailing" under the H1, not in a second header.

## 2. Home page: the app is pitched once, not four times

Four links go to the same App Store URL with three labels. Keep two.

- **Remove the "Also on iPhone and Apple Watch — Get it" banner** above the chart on desktop and on Safari iOS. It stays only where the awareness handoff put it: **iOS browsers that don't draw the Smart App Banner** (Chrome, Firefox, in-app browsers), once, dismissable for 30 days. Nothing sits above the chart otherwise.
- **Keep** the header link `iPhone & Watch app →` and the app card under the table.
- **In the app card, remove the visible `wind.watch/ios` line.** The QR beside it does that job; the `/ios` redirect stays for the QR and for typing.
- Button label is `Get it on the App Store` everywhere a button exists; the header link stays `iPhone & Watch app →`. No third wording.

Text to Sail on the home page: it is in the nav and in the card, so the home-page footer link is the one place it can go — but since the footer is now shared across pages (§1) it stays. Fine. What does go: nothing else on the page should say "Text to Sail" besides the nav, the card and the footer.

## 3. "Compare models" becomes a chart feature

`/compare.html` is a chart feature for people who know what RRFS and NBM are, not a site section. Move its entry point to where a visitor is thinking about models: a 12 px link in the chart card's title row, right of the `48 h | 7 d` control — `compare with RRFS and NBM →`. Remove it from the footer. The page itself keeps its URL and content; give it the shared header/footer (§1) and drop the duplicate "← Forecast".

## 4. Labels a visitor can read

- **Replays list row:** `ILCA 7 · sail 212946` (the word "sail", `ink.disabled`, before the number). A first-time reader took the bare number for an ID.
- **Replays filter:** caption `Venue` 11 px tracked `ink.secondary` above or left of the `Everyone | Port Townsend` control.
- **"Hourly table"** is fine as the row label but add the range, as the design has it: `Hourly table · 45 hours · Wed 9am → Fri 5am`.
- **Alt text pluralisation:** `1 gybes` → `1 gybe` (pluralise every count: tack/tacks, gybe/gybes, sail/sails).
- **Contact link** renders the obfuscated placeholder as its visible label on some pages. Label it `Contact` and keep the obfuscated `href`.

## 5. Text to Sail landing page: say each thing once

- **Fix the contradiction:** the CTA says "text SAIL", step 1 says "Any message starts signup". Make step 1: *Text SAIL to the number above (any message works, SAIL is just easiest).*
- **Remove the Commands table** from the landing page. The sample conversation shows J1/L1 in use and the terms page has the full table; link it: `All commands →` → `/text2sail/terms.html#commands` (add the anchor).
- **STOP / HELP once:** keep the one legal line under the CTA (`Reply STOP to unsubscribe or HELP for help at any time.`); remove the repeat in "Who runs this" ("or text HELP").
- **Name the club or drop the sentence.** "the club's Discord channel" names neither. Either `…or through the PTSA Discord (#text-to-sail)` with a link, or delete.
- **Alt text for the sample conversation image** = the conversation itself, line by line.
- Keep: hero, three steps, "What you'll receive", "Who runs this" (minus the HELP repeat), footer.

## 6. Privacy: lead with what's true

- Replace the opening claim ("does not sell or share data with anyone") with a three-line summary that matches the body: *Forecast requests carry no identity. Custom locations are rounded to ~1 km. The website uses Google Analytics; the apps use no analytics. No accounts.* Then the existing sections.
- Remove the **Children** and **Changes** boilerplate sections (nothing in them is specific to Wind Watch; the Contact section covers questions).
- Turn the four bold list items under "What the apps send" into sub-headings so the page scans.
- Shared header/footer (§1); one home link.

## 7. Replay page (`/r/<id>/`)

Already right. Two small things: the `Replay · 14 s` and `Share` controls sit under a visible "Replay" heading that the design doesn't have — drop the heading, the buttons are the heading. And confirm nothing autoplays (the page should load as the still with the pill; the handoff rule).

---

## What is *not* removed

The forecast chart, table, 48 h/7 d, °F/°C, the hourly table, the app card, the Text to Sail card and number, the compare page, the privacy and terms pages, the replays list and filter, the replay page and its fleet card, every link target. Only duplicates, labels and headers change.

## Acceptance

- [ ] Every page has the same header (lockup + 3-item nav + app link) and the same two-line footer; no page has two links to home in its top bar; no "← Forecast".
- [ ] Home on desktop and Safari iOS shows no banner above the chart; Chrome/Firefox iOS show the dismissable strip once.
- [ ] Exactly two App Store links on the home page (header, card button); no visible `wind.watch/ios`; `/ios` still redirects.
- [ ] "HRRR 3 km" and "Compare models" absent from footers; `compare with RRFS and NBM →` in the chart title row; `/compare.html` still works with the shared header/footer.
- [ ] Replays row reads `ILCA 7 · sail 212946`; filter captioned `Venue`; `1 gybe` singular; Contact label is the word Contact.
- [ ] Text to Sail: step 1 matches the CTA; no Commands table on the landing page; `All commands →` anchor works; STOP/HELP appear once; Discord sentence names the club or is gone; sample image has real alt text.
- [ ] Privacy opens with the three-line summary; no Children/Changes sections; sub-headings under "What the apps send".
- [ ] `/r/<id>/` has no "Replay" heading above the buttons; loads as the still, no autoplay.
- [ ] Lighthouse accessibility ≥ 95 on `/`, `/replays/`, `/r/<id>/`, `/text2sail/`.

## Suggested prompt for Claude Code

> Read `docs/design/web-cleanup/HANDOFF.md`. Work through §1–§7 in order on `web/` (and the Text to Sail pages in this repo). Start by extracting one shared header and one shared footer partial used by every page, then make the removals; do not change the chart, table, or any link target. Keep the iOS-only strip logic from `docs/design/web-app-awareness/HANDOFF.md` §1.4 and remove the banner everywhere else. Run `cd web && node --test`, then screenshot `/`, `/replays/`, `/r/7Q2K/`, `/compare.html`, `/privacy.html` and `/text2sail/` at 1280 and 390 px and check the acceptance list above.
