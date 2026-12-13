# Sail recording on the watch: design handoff

The design contract for **replays-record** (`docs/capabilities/replays-record.md`), copied from the dossier's §3 so it sits
beside its renders. The renders (`reference/renders/*.png`) and artboards (`reference/artboards/*.dc.html`, exact values)
come from the canvas row **replays-record**. Where this text and a render disagree, this text wins.

| Render | State |
|---|---|
| `Watch-Record-Spec.png` | Tokens, sizes, page order |
| `Watch-Record-Idle.png` | Idle (Start), last sail / no sails yet |
| `Watch-Record-Recording.png` | Recording: speed, heading, elapsed, distance · top · tacks, Hold to stop |
| `Watch-Record-Paused.png` | "Still sailing?" prompt after 10 min under 0.5 kn |
| `Watch-Record-Stopped.png` | Saved, syncing when the iPhone is near |
| `Watch-Record-Synced.png` | Saved, ✓ On your iPhone |
| `Phone-Sync-Rows.png` | iPhone Sail Replays list: syncing / synced / waiting rows |

## Contract

Canvas row **replays-record** is the contract; renders already committed in `docs/design/replays-record/reference/renders/*.png` (artboards beside them). Key values, 46 mm (416 × 496 px at 2×):

- **Page order** Record · Strip · Now · Settings; the strip remains the launch page (`RootView` default selection unchanged). Page dot count becomes four.
- **Idle**: status `Record` 22 px Semibold; 176 px green (`bft.3`, `#3FC2A0`) disc, `Start` Rounded Heavy 40, halo 10 px at 18 % alpha; under it `Last sail Sat 5 Dec` / `53 min · 5.0 nm · 8.7 kt` 24 px (secondary / body). No last sail → `No sails yet` / `Start when you leave the dock`.
- **Recording**: status `● Recording` green; speed Rounded Heavy 92 + `kn` 30 secondary; `hdg 214°  up 11:21` 28 Semibold; `1.3 nm · top 7.9 · 4 tacks` 24 secondary; bottom pill 300 × 64 `Hold to stop` — hold 1.5 s, red (`#FF453A` at 28 %) fills left → right, release early cancels and the fill snaps back. Always-on dims to speed + elapsed only. Crown does nothing here.
- **Paused?** (amber status): `Under 0.5 kn for 10 minutes.` 28 Semibold, `Still sailing, or back at the dock?` 24 secondary, `Keep recording` (green pill), `Stop and save` (card pill). Shown once per still period; haptic `.notification`. Recording continues underneath while it is up.
- **Saved**: `Sat 5 Dec · 11:04`, three tiles TIME / DIST / TOP (Rounded Heavy 36 + unit 18), `16 tacks · 1 gybe`, sync line — `Saved on watch · syncing when iPhone is near` (dashed ring) or `✓ On your iPhone` (green) — `Done` → idle. Haptic `.success` on save.
- **Permission denied** (HealthKit or Location): idle page with the Start disc greyed and `Allow Health and Location in Settings to record` 22 px.
- **iPhone list sync rows** (`Phone-Sync-Rows`): `Syncing from your watch…` + `Sat 5 Dec · 53 min · 1.2 MB · about 20 s` (spinner); `Synced 2 min ago` / `Tap to sync now`; `1 sail waiting on your watch` / `Open Wind Watch on the watch with your iPhone nearby` (amber); GPX rows unchanged.

## Build slices

1. WindCore: recording format, live stats, store import; HealthKit entitlements and strings (no UI).
2. Watch: the Record page in every state (`WW_PAGE=record WW_STATE=…`).
3. Sync: watch → phone transfer and the phone's sync rows (`WW_SYNC=…`).
