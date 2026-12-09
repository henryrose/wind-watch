# Generators

Python 3 + Playwright (for renders) + ffmpeg (for the MP4). Paths at the top of each file point at the design scratchpad; set `D` / `OUT` / `LIVE` to this folder before running.

- `sailcard.py` — shared: ramp, speed colour, hide-ends trim (`trim_ends`, 100 m), 16-point compass, SVG helpers. (Its own `card_svg` is the retired v1 hero-number card; ignore.)
- `sailcard2.py` — **the card.** `geometry()` projects the track into the 1080 canvas; `skeleton(S, P, i0, i1, sc, still)` emits the SVG (still=True fills the track in Python; still=False leaves the groups for the replay JS); `JS` is the replay, driven by `window.seek(seconds)`.
- `sailreplay.py` — the replay timing spec board (text only now).
- `websails.py` — share page, list, home entry, Text to Sail card, thumbnails (`thumb`), rough turn counter for tracks without maneuvers.
- `render.py <srcdir> <outdir>` — artboards → PNG at 2×, fresh page per board.
- `frames.py <replay.dc.html> <outdir> [fps] [dur]` — steps `seek(t)`, screenshots each frame, ffmpeg → `replay.mp4` (H.264, yuv420p, crf 20).
- `brand_icon.py` — the app icon used in the lockups.
