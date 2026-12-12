# iOS catch-up with the web: menu sheet and About

Design for `nav-and-menu` (dossier: `docs/capabilities/nav-and-menu.md`). The source is the claude.ai design canvas, row
**iOS catch-up with the web** (boards `Phone-Parity-Spec`, `Phone-Main-Catchup`, `Phone-Menu`, `Phone-About-Simplified`).
The canvas is private and wasn't reachable from the implementing session, so `reference/renders/` hasn't been exported
yet; until it is, the built screens are in `docs/screenshots/nav-and-menu/`. This file copies dossier §3, which is the contract.

- **Header button**: `⋯` (SF `ellipsis.circle`, 22 pt, `ink.secondary`), same hit area as the gear had; accessibility label `Menu`.
- **Menu sheet** (`Phone-Menu`): grabber; section 1 rows 52 pt with SF glyph 20 pt in `ink.secondary`, title 17 Regular, chevron:
  `Locations` (`mappin.and.ellipse`, subtitle = selected location name), `Sail Replays`
  (`point.topleft.down.to.point.bottomright.curvepath`, subtitle `7 sails` or `Nothing recorded yet`), `Text to Sail`
  (`message`, subtitle `Next sail Thu 3 pm` when known, else `Hear about sails by text`). Hairline. Section 2: `Temperature`
  with the `°F | °C` control inline right, `Forecast model` with `HRRR | RRFS` inline right (same `SegmentedPicker`, 30 pt),
  `About` (`info.circle`, chevron). Footer caption `Wind Watch 1.4 (87) · wind.watch` 12 pt secondary.
- **About simplified** (`Phone-About-Simplified`): title `About`, the model paragraph (unchanged text), `What's a model run? →`
  link to `https://wind.watch/compare.html#reading` (opens Safari), Beaufort legend, `Data` card (Open-Meteo, NOAA
  HRRR/RRFS/NBM, one line each), `Privacy` card (`No account. No analytics. Forecasts are fetched from wind.watch.` + link
  to `/privacy.html`), version line. Settings cards removed.
- **Placeholders** (until `replays-ios` 1 and `text-to-sail-subscribe` 1): title = row title, body
  `Coming to the app soon. For now it lives on the web.`, button `Open wind.watch/replays` / `Open wind.watch/text2sail`.
- Dark only; Dynamic Type to AX3 (controls wrap under titles at AX sizes); VoiceOver: rows read title + subtitle, pickers
  read as segmented controls.
