"""Sail card — the shareable image of one recorded sail. Square 1080×1080, drawn as one SVG
from the real 5 Dec 2026 track (window.SAIL from wilder-roses.com)."""
import json, math, sys, os
sys.path.insert(0, '/tmp/claude-0/s/324172253302/scratchpad/sail')
from brand_icon import icon
D = '/tmp/claude-0/s/324172253302/scratchpad/sail/'
TXT = "-apple-system, 'SF Pro Text', system-ui, sans-serif"
RND = "-apple-system, 'SF Pro Rounded', system-ui, sans-serif"
GROUND, CARD, HAIR = '#0B0E12', '#171C23', '#2A2F36'
INK, BODY, SEC, DIS = '#FFFFFF', '#C7CED8', '#9AA4B1', '#5C6B7A'
RAMP = ['#4FA3D8', '#3FC2A0', '#8DD44A', '#F2D13D', '#F59A2B']   # 0 → 9 kt
MAX_KT = 9.0
GYBE = '#EC5A2A'

def load():
    s = open(D + 'track-2026-12-05.js').read()
    return json.loads(s[s.index('{'):s.rindex('}') + 1])

def hex2rgb(h): return tuple(int(h[i:i+2], 16) for i in (1, 3, 5))
RAMP_RGB = [hex2rgb(c) for c in RAMP]
def speed_color(kt):
    x = max(0, min(1, kt / MAX_KT)) * (len(RAMP) - 1)
    i = min(len(RAMP) - 2, int(x)); f = x - i
    a, b = RAMP_RGB[i], RAMP_RGB[i + 1]
    return '#%02x%02x%02x' % tuple(round(a[k] + (b[k] - a[k]) * f) for k in range(3))

def dist_m(a, b):
    k = 111320.0; dy = (b[0] - a[0]) * k; dx = (b[1] - a[1]) * k * math.cos(math.radians(a[0]))
    return math.hypot(dx, dy)

def trim_ends(pts, step, radius=100):
    """Hide start and finish: drop the samples within `radius` m of the first / last fix."""
    i0 = 0
    while i0 < len(pts) and dist_m(pts[0], pts[i0]) < radius: i0 += 1
    i1 = len(pts) - 1
    while i1 > i0 and dist_m(pts[-1], pts[i1]) < radius: i1 -= 1
    return i0, i1

def compass(deg):
    return ['N','NNE','NE','ENE','E','ESE','SE','SSE','S','SSW','SW','WSW','W','WNW','NW','NNW'][int(((deg + 11.25) % 360) // 22.5)]

def card_svg(S, W=1080, H=1080, hide_ends=True, headline='tacks', uid='sc'):
    pts, step = S['pts'], S['step']
    i0, i1 = trim_ends(pts, step) if hide_ends else (0, len(pts) - 1)
    pad = 56
    # ---- layout bands
    head_y = pad                     # date / lockup row
    hero_y = 118                     # headline number top
    track_top, track_bot = 390, 905  # track area
    stats_y = 950
    # ---- projection (equirectangular, metres)
    lat0 = sum(p[0] for p in pts) / len(pts)
    kx = 111320.0 * math.cos(math.radians(lat0)); ky = 111320.0
    xs = [(p[1]) * kx for p in pts]; ys = [-(p[0]) * ky for p in pts]
    minx, maxx = min(xs[i0:i1+1]), max(xs[i0:i1+1]); miny, maxy = min(ys[i0:i1+1]), max(ys[i0:i1+1])
    bw, bh = maxx - minx, maxy - miny
    aw, ah = W - 2 * pad - 40, track_bot - track_top - 40
    sc = min(aw / bw, ah / bh)
    ox = pad + 20 + (aw - bw * sc) / 2; oy = track_top + 20 + (ah - bh * sc) / 2
    X = lambda i: ox + (xs[i] - minx) * sc; Y = lambda i: oy + (ys[i] - miny) * sc
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="{TXT}" role="img" aria-label="Sail card: 16 tacks, Saturday 5 December, Port Townsend Bay">',
         f'<rect width="{W}" height="{H}" fill="{GROUND}"/>']
    # ---- header: date + venue left, lockup right
    o.append(f'<text x="{pad}" y="{head_y+26}" font-size="26" font-weight="600" fill="{SEC}">Sat 5 Dec 2026 · 11:04 am · Port Townsend Bay</text>')
    lock_x = W - pad - 44 - 14 - 182
    o.append(f'<g transform="translate({lock_x},{head_y-6})">' + icon(44).replace('<svg ', '<svg x="0" y="0" ') + f'<text x="58" y="33" font-family="{RND}" font-size="32" font-weight="800" letter-spacing="-0.03em" fill="{INK}">Wind<tspan font-weight="500" fill="{SEC}"> Watch</tspan></text></g>')
    # ---- headline
    tacks = sum(1 for m in S['man'] if m['type'] == 'tack'); gybes = sum(1 for m in S['man'] if m['type'] == 'gybe')
    mins = round(S['dur'] / 60)
    o.append(f'<text x="{pad-8}" y="{hero_y+206}" font-family="{RND}" font-size="248" font-weight="800" letter-spacing="-0.05em" fill="{INK}">{tacks}</text>')
    o.append(f'<text x="{pad+290}" y="{hero_y+206}" font-family="{RND}" font-size="64" font-weight="600" letter-spacing="-0.02em" fill="{BODY}">tacks</text>')
    o.append(f'<text x="{pad}" y="{hero_y+258}" font-size="28" font-weight="500" fill="{SEC}">and {gybes} gybe · {mins} min on the water</text>')
    # ---- track area: north + scale
    # halo pass then colour pass, so crossings stay readable
    for pass_ in ('halo', 'ink'):
        for i in range(i0, i1):
            c = speed_color((pts[i][2] + pts[i+1][2]) / 2)
            if pass_ == 'halo':
                o.append(f'<line x1="{X(i):.1f}" y1="{Y(i):.1f}" x2="{X(i+1):.1f}" y2="{Y(i+1):.1f}" stroke="{GROUND}" stroke-width="13" stroke-linecap="round"/>')
            else:
                o.append(f'<line x1="{X(i):.1f}" y1="{Y(i):.1f}" x2="{X(i+1):.1f}" y2="{Y(i+1):.1f}" stroke="{c}" stroke-width="7" stroke-linecap="round"/>')
    # ---- maneuvers
    idx = lambda t: max(i0, min(i1, int(t / step)))
    for m in S['man']:
        i = idx(m['t'])
        if m['type'] == 'tack':
            o.append(f'<circle cx="{X(i):.1f}" cy="{Y(i):.1f}" r="8" fill="{INK}" stroke="{GROUND}" stroke-width="3"/>')
        elif m['type'] == 'gybe':
            o.append(f'<circle cx="{X(i):.1f}" cy="{Y(i):.1f}" r="8" fill="{GYBE}" stroke="{GROUND}" stroke-width="3"/>')
    # ---- top speed callout
    im = idx(S['max']['t'])
    mx, my = X(im), Y(im)
    o.append(f'<circle cx="{mx:.1f}" cy="{my:.1f}" r="9" fill="{GROUND}" stroke="{INK}" stroke-width="3"/>')
    lx, ly = mx - 120, my - 96
    o.append(f'<line x1="{mx-7:.1f}" y1="{my-7:.1f}" x2="{lx+4:.1f}" y2="{ly+10:.1f}" stroke="{INK}" stroke-width="2" stroke-opacity="0.7"/>')
    o.append(f'<text x="{lx:.1f}" y="{ly:.1f}" text-anchor="end" font-family="{RND}" font-size="30" font-weight="800" fill="{INK}">{S["max"]["kt"]:.1f}<tspan font-family="{TXT}" font-size="20" font-weight="600" fill="{SEC}"> kt top</tspan></text>')
    # ---- north + 500 m scale (bottom-left of the track band)
    nx, ny = pad + 10, track_bot - 10
    bar = 500 * sc
    o.append(f'<line x1="{nx}" y1="{ny}" x2="{nx+bar:.1f}" y2="{ny}" stroke="{SEC}" stroke-width="2"/>')
    o.append(f'<line x1="{nx}" y1="{ny-6}" x2="{nx}" y2="{ny+6}" stroke="{SEC}" stroke-width="2"/><line x1="{nx+bar:.1f}" y1="{ny-6}" x2="{nx+bar:.1f}" y2="{ny+6}" stroke="{SEC}" stroke-width="2"/>')
    o.append(f'<text x="{nx+bar/2:.1f}" y="{ny-10}" text-anchor="middle" font-size="18" font-weight="600" fill="{SEC}">500 m</text>')
    o.append(f'<g transform="translate({W-pad-22},{track_top+6})"><path d="M0,-16 L8,10 L0,5 L-8,10 Z" fill="{SEC}"/><text x="0" y="30" text-anchor="middle" font-size="16" font-weight="700" fill="{SEC}">N</text></g>')
    # ---- wind: TO-arrow + text, top-right of the track band (under N)
    wd = S['wind']; ws = [w[2] for w in S['windObs']]; wg = [w[3] for w in S['windObs']]
    o.append(f'<g transform="translate({W-pad-22},{track_top+86}) rotate({(wd+180)%360})"><path d="M0,-18 L11,18 L0,10 L-11,18 Z" fill="{INK}"/></g>')
    o.append(f'<text x="{W-pad-44}" y="{track_top+92}" text-anchor="end" font-size="22" font-weight="600" fill="{BODY}">wind {compass(wd)} {min(ws)}–{max(wg)} kt</text>')
    # ---- stats row
    stats = [('DISTANCE', f'{S["dist"]:.1f}', 'nm'), ('AVERAGE', f'{S["avg"]:.1f}', 'kt'), ('TOP SPEED', f'{S["max"]["kt"]:.1f}', 'kt'), ('TIME', f'{mins}', 'min')]
    cw = (W - 2 * pad) / len(stats)
    o.append(f'<line x1="{pad}" y1="{stats_y-22}" x2="{W-pad}" y2="{stats_y-22}" stroke="{HAIR}" stroke-width="1.5"/>')
    for k, (lab, val, unit) in enumerate(stats):
        x = pad + k * cw
        o.append(f'<text x="{x:.0f}" y="{stats_y+18}" font-size="18" font-weight="700" letter-spacing="0.08em" fill="{SEC}">{lab}</text>')
        o.append(f'<text x="{x:.0f}" y="{stats_y+72}" font-family="{RND}" font-size="52" font-weight="800" letter-spacing="-0.02em" fill="{INK}">{val}<tspan font-family="{TXT}" font-size="22" font-weight="600" fill="{SEC}" dx="6">{unit}</tspan></text>')
    o.append('</svg>')
    return '\n'.join(o)

def wrap(title, inner, w, h, bg='#262D36'):
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet><style>body{{margin:0;background:{bg}}}</style></helmet>
{inner}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":{w},"height":{h}}}}}'>
class Component extends DCLogic {{
  renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>'''

def anatomy(svg):
    small = svg.replace('width="1080" height="1080"', 'width="560" height="560"', 1)
    thumb = svg.replace('width="1080" height="1080"', 'width="160" height="160"', 1)
    thumb2 = svg.replace('width="1080" height="1080"', 'width="96" height="96"', 1)
    row = lambda k, v: f'<b style="color: #FFFFFF">{k}</b><span>{v}</span>'
    return f'''<div style="width: 1640px; height: 900px; box-sizing: border-box; padding: 40px 44px; background: #0B0E12; color: #FFFFFF; font-family: {TXT}; display: grid; grid-template-columns: 560px 1fr 1fr; gap: 40px; font-size: 13px; line-height: 1.5">
  <div style="display: flex; flex-direction: column; gap: 18px">
    <div style="border-radius: 16px; overflow: hidden; box-shadow: 0 0 0 1px #2A2F36">{small}</div>
    <div style="display: flex; gap: 16px; align-items: flex-end">
      <div style="border-radius: 8px; overflow: hidden">{thumb}</div>
      <div style="border-radius: 6px; overflow: hidden">{thumb2}</div>
      <div style="color: #9AA4B1; font-size: 12px; max-width: 240px">At feed-thumbnail sizes (160 / 96 px) the number is what survives. The track reads as a shape; the stats are gone. That is the test every card must pass.</div>
    </div>
  </div>
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">What the card is</div>
    <div style="color: #C7CED8">One image of one recorded sail, drawn by the phone from the watch track and shared through the share sheet. No account, no link, no server. It is the first thing other sailors see of Wind Watch, so it has to be a good picture of a sail before it is anything else: the headline says what was notable, the track shows how it went, the stats let a sailor judge it.</div>
    <div style="display: grid; grid-template-columns: 104px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('Canvas', '1080 × 1080 px, ground <span style="font-family: ui-monospace, Menlo, monospace">#0B0E12</span>, 56 px margin, radius 0 (platforms crop). Everything in px at export size; a 4:5 and 9:16 come later by changing the band heights, not the rules.')}
      {row('Header', 'Date · start time · venue, 26 px Semibold <span style="font-family: ui-monospace, Menlo, monospace">ink.secondary</span>. Venue at bay level only. Lockup right: 44 px icon + 32 px wordmark — the only brand on the card.')}
      {row('Headline', 'One number, Rounded Heavy 248 px, tracking −5 %, with its noun at 64 px Semibold <span style="font-family: ui-monospace, Menlo, monospace">ink.body</span> and a 28 px line under it with the second fact (gybes, time on the water). Picked automatically (right).')}
      {row('Track', 'The band 390–905 px. Equirectangular, fitted with a 20 px inset, aspect kept. Segments 7 px round-capped in the speed ramp over a 13 px ground halo, so crossings stay legible. Tacks: white 8 px dots with a 3 px ground ring. Gybes: the same in <span style="font-family: ui-monospace, Menlo, monospace">#EC5A2A</span>. Top speed: ring + leader + "8.7 kt top".')}
      {row('Furniture', 'N arrow and wind TO-arrow (Wind Watch rule: arrows point where the wind goes) with "wind ESE 14–23 kt" from the station, top-right; 500 m scale bar bottom-left. 16–22 px, secondary. Nothing else on the water.')}
      {row('Stats', 'Hairline, then four tiles: label 18 px 700 tracked, value Rounded 52 px Heavy + unit 22 px secondary. Distance nm · average kt · top kt · time min. One decimal, never two.')}
    </div>
  </div>
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">Rules</div>
    <div style="display: grid; grid-template-columns: 104px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('Headline pick', 'In order, first that applies: a race result if the sail was a race (later) → tacks if ≥ 8 → top speed if ≥ 7 kt → distance if ≥ 5 nm → time. Noun always plural-correct; "1 gybe" not "1 gybes". The sailor can override from a short list on the Share screen.')}
      {row('Hide ends', 'On by default: the track is cut where it comes within 100 m of its first and last fix, so the dock, the ramp and the mooring never appear. Stats stay computed on the full track. Off = the whole track, same drawing.')}
      {row('Speed ramp', '<span style="font-family: ui-monospace, Menlo, monospace">#4FA3D8 → #3FC2A0 → #8DD44A → #F2D13D → #F59A2B</span>, 0 → 9 kt, interpolated per segment. Same hues as the Beaufort ramp, read the same way: warm is fast. Above 9 kt stays amber (no red: red is reserved for gybes and for Beaufort 7+ in the forecast).')}
      {row('Honesty', 'Numbers come from the recorded track, nothing smoothed for looks; wind is the nearest station\'s observed range, labelled by compass point, never the forecast. If no station is within 10 km the wind line is omitted, not estimated.')}
      {row('Never', 'Map tiles (OSM terms), a shoreline until we have our own, the sailor\'s name or boat (that is the story variant, later), a URL or "download" line, emoji, exclamation marks, more than one number in the headline.')}
      {row('Light mode', 'None. The card is always dark; it is an image, not a view.')}
    </div>
    <div style="margin-top: auto; padding: 12px 14px; border-radius: 10px; background: #171C23; color: #9AA4B1; font-size: 12px">Decide: (1) is "tacks" the right first headline for this sail, or top speed? (2) wind from the station on the card, or leave wind to the recap page? (3) keep the stats row, or let the headline and track carry it alone (cleaner, less to judge by)?</div>
  </div>
</div>'''

if __name__ == '__main__':
    S = load()
    svg = card_svg(S)
    out = '/tmp/claude-0/s/324172253302/scratchpad/ww/project/'
    os.makedirs(out, exist_ok=True)
    open(out + 'Sail-Card.dc.html', 'w').write(wrap('Sail card — square 1080, 5 Dec 2026', f'<div style="width: 1080px; height: 1080px">{svg}</div>', 1080, 1080))
    open(out + 'Sail-Card-Anatomy.dc.html', 'w').write(wrap('Sail card — anatomy and rules', anatomy(svg), 1640, 900))
    open(D + 'sail-card-1080.svg', 'w').write(svg)
    print('ok', len(svg))
