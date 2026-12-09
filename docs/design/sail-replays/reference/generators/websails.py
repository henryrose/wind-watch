"""Sails on the web: share page (/s/<id>, loads as the still), recent-sails list (/sails), home-page entry strip, spec."""
import json, math, sys, re
sys.path.insert(0, '/tmp/claude-0/s/324172253302/scratchpad/gen')
from sailcard import load, trim_ends, speed_color, icon, TXT, RND, GROUND, CARD, HAIR, INK, BODY, SEC, DIS, RAMP, GYBE, wrap
from sailcard2 import build_all
D = '/tmp/claude-0/s/324172253302/scratchpad/sail/'
OUT = '/tmp/claude-0/s/324172253302/scratchpad/ww/project/'
LIVE = '/tmp/claude-0/s/324172253302/scratchpad/live/project/'

def pssc():
    s = open(D + 'tracks.js').read(); j = json.loads(s[s.index('{'):s.rindex('}')+1]); return j

def turns(pts, win=3, lo=60, hi=150):
    """Rough maneuver count from course over ground (PSSC points carry seconds, not heading): course change
    between win samples apart in [lo,hi]°, speed > 1.5 kt, 8-sample cooldown."""
    def brg(a, b):
        dy = b[0]-a[0]; dx = (b[1]-a[1])*math.cos(math.radians(a[0])); return math.degrees(math.atan2(dx, dy)) % 360
    n = 0; last = -99
    for i in range(2*win, len(pts)):
        h0 = brg(pts[i-2*win], pts[i-win]); h1 = brg(pts[i-win], pts[i])
        d = abs(((h1 - h0 + 540) % 360) - 180)
        if lo <= d <= hi and pts[i][2] > 1.5 and i - last > 8: n += 1; last = i
    return n

def thumb(pts, size=120, stroke=2.5, bg=CARD, radius=10, hide=True, step=2):
    i0, i1 = trim_ends(pts, step, 100) if hide else (0, len(pts)-1)
    lat0 = sum(p[0] for p in pts)/len(pts); kx = 111320*math.cos(math.radians(lat0)); ky = 111320
    xs = [p[1]*kx for p in pts]; ys = [-p[0]*ky for p in pts]
    minx, maxx = min(xs[i0:i1+1]), max(xs[i0:i1+1]); miny, maxy = min(ys[i0:i1+1]), max(ys[i0:i1+1])
    pad = size*0.12; a = size - 2*pad; sc = min(a/max(1,(maxx-minx)), a/max(1,(maxy-miny)))
    ox = pad + (a-(maxx-minx)*sc)/2; oy = pad + (a-(maxy-miny)*sc)/2
    o = [f'<svg width="{size}" height="{size}" viewBox="0 0 {size} {size}" aria-hidden="true" style="display:block"><rect width="{size}" height="{size}" rx="{radius}" fill="{bg}"/>']
    # downsample for weight
    st = max(1, (i1-i0)//400)
    idx = list(range(i0, i1, st)) + [i1]
    for a_, b_ in zip(idx, idx[1:]):
        o.append(f'<line x1="{ox+(xs[a_]-minx)*sc:.1f}" y1="{oy+(ys[a_]-miny)*sc:.1f}" x2="{ox+(xs[b_]-minx)*sc:.1f}" y2="{oy+(ys[b_]-miny)*sc:.1f}" stroke="{speed_color((pts[a_][2]+pts[b_][2])/2)}" stroke-width="{stroke}" stroke-linecap="round"/>')
    return ''.join(o) + '</svg>'

def sails():
    S = load(); P = pssc()
    return [
        {'id': '7Q2K', 'user': 'henry', 'boat': 'ILCA 7', 'no': '212946', 'when': 'Sat 5 Dec · 11:04 am', 'venue': 'Port Townsend Bay', 'dist': 5.0, 'top': 8.7, 'mins': 53, 'tacks': 16, 'gybes': 1, 'pts': S['pts'], 'est': False, 'wind': True},
        {'id': '6M1R', 'user': 'henry', 'boat': 'ILCA 7', 'no': '212946', 'when': 'Sun 27 Sep · 10:48 am', 'venue': 'Shilshole Bay', 'dist': P['sun']['dist'], 'top': P['sun']['peak'][0], 'mins': P['sun']['mins'], 'tacks': turns(P['sun']['pts']), 'gybes': None, 'pts': P['sun']['pts'], 'est': True, 'wind': False},
        {'id': '5K8W', 'user': 'henry', 'boat': 'ILCA 7', 'no': '212946', 'when': 'Sat 26 Sep · 1:17 pm', 'venue': 'Shilshole Bay', 'dist': P['sat']['dist'], 'top': P['sat']['peak'][0], 'mins': P['sat']['mins'], 'tacks': turns(P['sat']['pts']), 'gybes': None, 'pts': P['sat']['pts'], 'est': True, 'wind': False},
    ]

def topbar(active=None, w=1180):
    nav = lambda t, href, on: f'<a href="{href}" style="font-size: 14px; font-weight: 600; color: {"#FFFFFF" if on else "#9AA4B1"}; text-decoration: none; padding: 6px 0; border-bottom: 2px solid {"#FFFFFF" if on else "transparent"}">{t}</a>'
    return f'''<div style="display: flex; align-items: center; justify-content: space-between; gap: 12px; padding-bottom: 14px; border-bottom: 1px solid #171C23">
      <div style="display: flex; align-items: center; gap: 28px"><a href="/" style="display: flex; align-items: center; gap: 10px; text-decoration: none">{icon(28)}<span style="font-family: {RND}; font-size: 26px; line-height: 1; font-weight: 800; letter-spacing: -0.03em; color: #FFFFFF; white-space: nowrap">Wind<span style="font-weight: 500; color: #9AA4B1"> Watch</span></span></a>
        <span style="display: inline-flex; gap: 22px; margin-left: 8px">{nav('Forecast', '/', active=='forecast')}{nav('Sail Replays', '/replays', active=='sails')}{nav('Text to Sail', '/text2sail/', active=='t2s')}</span></div>
      <span style="display: inline-flex; align-items: center; gap: 16px"><span style="font-size: 12px; color: #5C6B7A">HRRR wind · Port Townsend Bay, WA</span><a href="https://apps.apple.com" style="font-size: 12px; font-weight: 600; color: #9BB7D4; text-decoration: none; white-space: nowrap">iPhone &amp; Watch app →</a></span>
    </div>'''

def btn(label, primary=False, glyph=''):
    bg, fg = ('#FFFFFF', '#0B0E12') if primary else ('#171C23', '#FFFFFF')
    return f'<button type="button" style="display: inline-flex; align-items: center; gap: 8px; min-height: 40px; padding: 0 16px; border: 0; border-radius: 10px; background: {bg}; color: {fg}; font: inherit; font-size: 15px; font-weight: 700; cursor: pointer; box-shadow: inset 0 0 0 1px {"transparent" if primary else "#2A2F36"}">{glyph}{label}</button>'
PLAY = '<svg width="14" height="14" viewBox="0 0 14 14" aria-hidden="true"><path d="M3,2 L12,7 L3,12 Z" fill="currentColor"/></svg>'

def t2s_card(local=True, phone=False):
    """Production's Text to Sail card, with the share-page variant leading with the fleet."""
    title = 'Sail with the Port Townsend fleet' if local else 'Text to Sail'
    body = 'A text-message list for Port Townsend small-boat sailors. When someone\'s heading out, you get one short text with the time, place, wind and tide, and reply to join. Free.'
    return f'''<section aria-label="Text to Sail" style="display: flex; flex-direction: column; gap: 10px; background: #171C23; border-radius: 10px; padding: {'16px' if phone else '20px 24px'}">
      <div style="font-size: {16 if phone else 17}px; font-weight: 700">{title}</div>
      <div style="font-size: {13 if phone else 14}px; line-height: 1.45; color: #9AA4B1">{body}</div>
      <div style="display: flex; flex-wrap: wrap; align-items: center; gap: 14px; margin-top: 2px"><a href="sms:+18773606751?&amp;body=SAIL" style="display: inline-flex; align-items: center; min-height: 40px; padding: 0 16px; border-radius: 10px; background: #FFFFFF; color: #0B0E12; text-decoration: none; font-size: 15px; font-weight: 700">Text SAIL to (877) 360-6751</a><a href="/text2sail/" style="font-size: 14px; font-weight: 600; color: #9BB7D4; text-decoration: none">How it works →</a></div>
    </section>'''

def share_page(still, phone=False):
    W = 390 if phone else 1280
    cardw = 358 if phone else 720
    card = still.replace('width="1080" height="1080"', f'width="{cardw}" height="{cardw}"', 1)
    controls = f'''<div style="display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 10px; width: {cardw}px">
        <div style="display: flex; gap: 10px">{btn('Replay · 14 s', True, PLAY)}{btn('Share')}</div>
        <a href="windwatch://r/7Q2K" style="font-size: 14px; font-weight: 600; color: #9BB7D4; text-decoration: none">Open in app →</a>
      </div>'''
    meta = f'''<div style="width: {cardw}px; display: flex; flex-direction: column; gap: 6px; font-size: {13 if phone else 14}px; line-height: 1.5; color: #9AA4B1">
        <div>Sail Replay · recorded on Apple Watch with Wind Watch · wind from station KWAPORTT71 · start and finish hidden</div>
        <div><a href="/replays" style="color: #9BB7D4; text-decoration: none; font-weight: 600">More replays from henry →</a></div>
      </div>'''
    inner = f'''<div style="min-height: 100vh; box-sizing: border-box; background: #0B0E12; color: #FFFFFF; font-family: {TXT}; padding: {'24px 16px 32px' if phone else '32px 24px 40px'}; font-variant-numeric: tabular-nums">
  <div style="max-width: 1180px; margin: 0 auto; display: flex; flex-direction: column; gap: 20px; align-items: {'stretch' if phone else 'center'}">
    {topbar('sails') if not phone else f'<div style="display: flex; align-items: center; justify-content: space-between; padding-bottom: 14px; border-bottom: 1px solid #171C23"><a href="/" style="display: flex; align-items: center; gap: 9px; text-decoration: none">{icon(24)}<span style="font-family: {RND}; font-size: 22px; font-weight: 800; letter-spacing: -0.03em; color: #FFFFFF">Wind<span style="font-weight: 500; color: #9AA4B1"> Watch</span></span></a><span style="display: inline-flex; gap: 16px"><a href="/replays" style="font-size: 14px; font-weight: 600; color: #FFFFFF; text-decoration: none">Sail Replays</a><a href="/text2sail/" style="font-size: 14px; font-weight: 600; color: #9AA4B1; text-decoration: none">Text to Sail</a></span></div>'}
    <div style="display: flex; flex-direction: column; gap: 14px; align-items: center; {'align-self: center;' if not phone else ''} width: {cardw}px; max-width: 100%">
      <div style="border-radius: {12 if phone else 16}px; overflow: hidden; box-shadow: 0 0 0 1px #2A2F36; width: {cardw}px; height: {cardw}px; position: relative">{card}
        <div aria-hidden="true" style="position: absolute; right: {12 if phone else 18}px; bottom: {cardw*0.29:.0f}px; display: inline-flex; align-items: center; gap: 8px; padding: 8px 12px; border-radius: 999px; background: rgba(11,14,18,0.85); box-shadow: 0 0 0 1px #2A2F36; font-size: 13px; font-weight: 700; color: #FFFFFF">{PLAY}Replay</div>
      </div>
      {controls}
      {meta}
      <div style="width: {cardw}px; max-width: 100%">{t2s_card(True, phone)}</div>
    </div>
  </div>
</div>'''
    return inner

def list_page(rows, still):
    def row(r):
        est = ' <span style="color: #5C6B7A">≈</span>' if r['est'] else ''
        g = f' · {r["gybes"]} gybe{"s" if r["gybes"]!=1 else ""}' if r['gybes'] is not None else ''
        wind = ' · wind ESE 14–23 kt' if r.get('wind') else ''
        return f'''<a href="/r/{r['id']}" style="display: grid; grid-template-columns: 120px 1fr auto 20px; gap: 20px; align-items: center; padding: 14px 16px; border-radius: 12px; background: #171C23; color: #FFFFFF; text-decoration: none">
          {thumb(r['pts'], 120, bg='#0B0E12')}
          <div style="display: flex; flex-direction: column; gap: 6px; min-width: 0">
            <div style="font-family: {RND}; font-size: 22px; font-weight: 800; letter-spacing: -0.02em">{r['user']}<span style="font-family: {TXT}; font-size: 15px; font-weight: 600; color: #9AA4B1; margin-left: 12px">{r['boat']}</span><span style="font-family: {TXT}; font-size: 15px; font-weight: 500; color: #5C6B7A; margin-left: 8px">· {r['no']}</span></div>
            <div style="font-size: 15px; color: #C7CED8">{r['when']} · {r['venue']}</div>
            <div style="font-size: 14px; color: #9AA4B1">{r['tacks']} tacks{est}{g}{wind}</div>
          </div>
          <div style="display: flex; gap: 26px; font-variant-numeric: tabular-nums">
            {''.join(f'<div style="display: flex; flex-direction: column; align-items: flex-end"><span style="font-size: 11px; font-weight: 700; letter-spacing: 0.08em; color: #9AA4B1">{lab}</span><span style="font-family: {RND}; font-size: 26px; font-weight: 800; letter-spacing: -0.02em">{val}<span style="font-family: {TXT}; font-size: 13px; font-weight: 600; color: #9AA4B1; margin-left: 4px">{u}</span></span></div>' for lab,val,u in [('DISTANCE', f"{r['dist']:.1f}", 'nm'), ('TOP', f"{r['top']:.1f}", 'kt'), ('TIME', r['mins'], 'min')])}
          </div>
          <svg width="10" height="16" viewBox="0 0 10 16" aria-hidden="true"><path d="M2,2 L8,8 L2,14" fill="none" stroke="#5C6B7A" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>
        </a>'''
    inner = f'''<div style="min-height: 100vh; box-sizing: border-box; background: #0B0E12; color: #FFFFFF; font-family: {TXT}; padding: 32px 24px 40px; font-variant-numeric: tabular-nums">
  <div style="max-width: 1180px; margin: 0 auto; display: flex; flex-direction: column; gap: 20px">
    {topbar('sails')}
    <header style="display: flex; align-items: flex-end; justify-content: space-between; gap: 16px; flex-wrap: wrap">
      <div><h1 style="margin: 0; font-size: 32px; line-height: 38px; font-weight: 700; letter-spacing: -0.01em">Sail Replays</h1><div style="font-size: 14px; line-height: 20px; font-weight: 500; color: #9AA4B1; margin-top: 6px">Sails recorded on Apple Watch, shared by their sailors · last 30 days, newest first · 3 sails</div></div>
      <div style="display: inline-flex; padding: 2px; border-radius: 8px; background: #171C23; box-shadow: inset 0 0 0 1px #2A2F36"><span style="padding: 6px 12px; border-radius: 6px; background: #2A2F36; font-size: 13px; font-weight: 600">Everyone</span><span style="padding: 6px 12px; font-size: 13px; font-weight: 600; color: #9AA4B1">Port Townsend</span></div>
    </header>
    <div style="display: flex; flex-direction: column; gap: 10px">{''.join(row(r) for r in rows)}</div>
    <div style="font-size: 13px; color: #5C6B7A; padding: 4px 2px">Only sails their sailor chose to share appear here. Start and finish are hidden on every track. ≈ counts are estimated from the track where the watch recorded no maneuvers.</div>
    <footer style="display: flex; flex-wrap: wrap; justify-content: space-between; gap: 8px 24px; font-size: 13px; color: #9AA4B1; padding-top: 8px; border-top: 1px solid #2A2F36"><span>Wind Watch · weather data by <a href="https://open-meteo.com" style="color: #9BB7D4; text-decoration: none">Open-Meteo.com</a> · HRRR 3 km</span><span style="display: inline-flex; gap: 14px"><a href="/compare.html" style="color: #9BB7D4; text-decoration: none">Compare models</a><a href="/replays" style="color: #9BB7D4; text-decoration: none">Sail Replays</a><a href="/text2sail/" style="color: #9BB7D4; text-decoration: none">Text to Sail</a><a href="/privacy.html" style="color: #9BB7D4; text-decoration: none">Privacy</a></span></footer>
  </div>
</div>'''
    return inner

def home_entry(rows):
    s = open(LIVE + 'Web-Desktop-App.dc.html').read()
    s = s.replace('<title>Wind Watch — web desktop with app card</title>', '<title>Wind Watch — home: Sail Replays in the nav and footer, Text to Sail card kept</title>')
    # nav: Forecast / Sails after the lockup
    s = s.replace('''</span></span></div><span style="display: inline-flex; align-items: center; gap: 16px"><span style="font-size: 12px; color: #5C6B7A">HRRR wind · Port Townsend Bay, WA</span>''',
                  '''</span></span><span style="display: inline-flex; gap: 22px; margin-left: 28px"><a href="/" style="font-size: 14px; font-weight: 600; color: #FFFFFF; text-decoration: none; padding: 6px 0; border-bottom: 2px solid #FFFFFF">Forecast</a><a href="/replays" style="font-size: 14px; font-weight: 600; color: #9AA4B1; text-decoration: none; padding: 6px 0; border-bottom: 2px solid transparent">Sail Replays</a><a href="/text2sail/" style="font-size: 14px; font-weight: 600; color: #9AA4B1; text-decoration: none; padding: 6px 0; border-bottom: 2px solid transparent">Text to Sail</a></span></div><span style="display: inline-flex; align-items: center; gap: 16px"><span style="font-size: 12px; color: #5C6B7A">HRRR wind · Port Townsend Bay, WA</span>''', 1)
    def mini(r):
        est = '≈' if r['est'] else ''
        return f'''<a href="/r/{r['id']}" style="display: flex; gap: 14px; align-items: center; padding: 12px; border-radius: 12px; background: #0B0E12; color: #FFFFFF; text-decoration: none; min-width: 0">
          {thumb(r['pts'], 84, stroke=2, bg='#171C23', radius=8)}
          <div style="display: flex; flex-direction: column; gap: 3px; min-width: 0">
            <div style="font-family: {RND}; font-size: 17px; font-weight: 800; letter-spacing: -0.02em; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{r['user']} <span style="font-family: {TXT}; font-size: 13px; font-weight: 600; color: #9AA4B1">{r['boat']}</span></div>
            <div style="font-size: 13px; color: #C7CED8">{r['when'].split(' · ')[0]} · {r['venue']}</div>
            <div style="font-size: 13px; color: #9AA4B1">{est}{r['tacks']} tacks · {r['dist']:.1f} nm · {r['top']:.1f} kt</div>
          </div>
        </a>'''
    strip = f'''<section aria-label="Sail Replays" style="background: #171C23; border-radius: 10px; padding: 16px 20px 18px 20px; display: flex; flex-direction: column; gap: 12px">
      <div style="display: flex; align-items: baseline; justify-content: space-between"><div style="display: flex; align-items: baseline; gap: 12px"><span style="font-size: 16px; font-weight: 700">Sail Replays</span><span style="font-size: 13px; color: #9AA4B1">recent sails recorded on Apple Watch, shared by their sailors</span></div><a href="/replays" style="font-size: 13px; font-weight: 600; color: #9BB7D4; text-decoration: none">All replays →</a></div>
      <div style="display: grid; grid-template-columns: repeat(3, 1fr); gap: 12px">{''.join(mini(r) for r in rows[:3])}</div>
    </section>
    <section aria-label="Wind Watch for iPhone and Apple Watch"'''
    # 8 Dec: no replays strip on the home page for now (one sailor's replays don't merchandise); nav + footer are the entry
    s = s.replace('    <footer style="display: flex; flex-wrap: wrap;', t2s_card(False) + '\n    <footer style="display: flex; flex-wrap: wrap;', 1)
    s = s.replace('<span>Wind Watch · weather data by <a href="https://open-meteo.com" style="color: #9BB7D4; text-decoration: none">Open-Meteo.com</a> · HRRR 3 km · times in PDT</span>', '<span>Wind Watch · weather data by <a href="https://open-meteo.com" style="color: #9BB7D4; text-decoration: none">Open-Meteo.com</a> · HRRR 3 km · times in PDT</span><span style="display: inline-flex; gap: 14px"><a href="/compare.html" style="color: #9BB7D4; text-decoration: none">Compare models</a><a href="/replays" style="color: #9BB7D4; text-decoration: none">Sail Replays</a><a href="/text2sail/" style="color: #9BB7D4; text-decoration: none">Text to Sail</a><a href="/privacy.html" style="color: #9BB7D4; text-decoration: none">Privacy</a></span>', 1)
    s = s.replace('windwatch.app/ios', 'wind.watch/ios')
    s = s.replace('"$preview":{"width":1280,"height":1200}', '"$preview":{"width":1280,"height":1400}')
    return s

def spec():
    row = lambda k, v: f'<b style="color: #FFFFFF">{k}</b><span>{v}</span>'
    m = lambda t: f'<span style="font-family: ui-monospace, Menlo, monospace; font-size: 11.5px">{t}</span>'
    return f'''<div style="width: 1400px; height: 900px; box-sizing: border-box; padding: 40px 44px; background: #0B0E12; color: #FFFFFF; font-family: {TXT}; display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 36px; font-size: 13px; line-height: 1.5">
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">The name, then the load state</div>
    <div style="color: #C7CED8"><b style="color: #FFFFFF">Sail Replays</b> is the feature's name everywhere a person sees it: the nav item, the list page, the home strip, the section in the app. One of them is <b>a replay</b> ("send me the replay"); its page says "Sail Replay". Title case as a name, lower case as a noun, never abbreviated, never a wordmark of its own — it sits inside Wind Watch and borrows its lockup. URLs follow it: {m("/replays")} for the list, {m("/r/&lt;id&gt;")} for one replay. "Watch me sail" survives as a share caption, not a name.</div>
    <div style="color: #C7CED8">A share page loads as the <b>still card</b> — the last frame of the replay, as a real image — with a Replay pill on it. Nothing moves until the visitor asks. That is also what link previews, screenshots, slow connections and {m('prefers-reduced-motion')} get, so the card never depends on the animation to make sense.</div>
    <div style="display: grid; grid-template-columns: 100px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('First paint', 'The still as {m("&lt;img&gt;")} (PNG 1080², also the {m("og:image")}). The replay SVG + JS load behind it and swap in without a flash when ready; if JS never arrives, the image is the page.')}
      {row('Replay', 'Tap the card or the Replay button: the pill fades, the replay runs once from zero and ends on the still (same frame as the image). Tap again to replay. No autoplay, no loop on the web — the sailor is one tap away and the page stays quiet in a tab.')}
      {row('Reduced motion', 'Replay button still works (the visitor asked for it); nothing plays on load.')}
      {row('Share', 'The Share button copies {m("wind.watch/r/7Q2K")} and, on devices that support it, opens the system share sheet with the still PNG and the MP4 attached. Open in app → universal link to the sail in the app (installed) or the App Store (not).')}
    </div>
  </div>
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">Entry points and URLs</div>
    <div style="display: grid; grid-template-columns: 100px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row(m('/'), 'The forecast page gains a <b>Forecast · Sail Replays · Text to Sail</b> nav after the lockup and a <b>Sail Replays</b> link in the footer row. Production today has no nav, just two header links ("Find people to sail with" → {m("/text2sail/")} and the app link); the nav replaces the first and keeps the second. "Text to Sail" is the public spelling already live on the site; text2sail stays the internal name. <b>No replays strip on the home page for now:</b> with one sailor\'s replays it would merchandise one person. The Text to Sail card stays under the app card as it is in production. When several sailors are sharing, revisit a strip between the table and the cards.')}
      {row(m('/replays'), 'The list, titled Sail Replays: newest first, last 30 days, up to 20, then a "Earlier sails" link that pages. Row = 120 px thumbnail · sailor, boat, number · date, venue · tacks/gybes/wind line · distance, top, time · chevron. Filter: Everyone / Port Townsend (venue within 25 km of the bay). Rows are one link to {m("/r/&lt;id&gt;")}.')}
      {row(m('/r/&lt;id&gt;'), 'One replay ({m("wind.watch/r/7Q2K")}, short enough to read aloud). Only the card, its controls, one line of provenance (watch, wind station, ends hidden) and "More replays from &lt;sailor&gt; →". No comments, no map, no nav beyond the top bar. {m("&lt;title&gt;")}: "henry · ILCA 7 · Sat 5 Dec — Wind Watch". OG: still PNG, {m("og:video")} the MP4 for sites that play it. IDs are opaque, 4 chars, unguessable enough for "private by link".')}
      {row('Phone', 'Same pages at 390 px: the card is full-width, controls stack under it, list rows drop the stats column to a second line.')}
    </div>
  </div>
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">Where the sails come from</div>
    <div style="color: #C7CED8">Per ADR 0001 the Worker serves forecast only, so the web reads sails from <b>text2sail</b>: {m("GET /api/sails?limit=20&amp;since=…")} → rows (id, sailor, boat, start, venue, stats, thumbnail SVG) and {m("GET /api/sails/&lt;id&gt;")} → the card data (trimmed track, maneuvers, stats, wind, still PNG URL, MP4 URL). text2sail renders stills and MP4s once on upload; the web never computes from raw tracks. Until that API exists the page can read a static {m("sails.json")} exported from the phone — the same shapes.</div>
    <div style="display: grid; grid-template-columns: 100px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('Privacy', 'A sail is on the web only after its sailor tapped Share in the app (private by default). Hide-ends is applied by the server before anything leaves it; the trimmed track is all the web ever sees. Unshare removes the page and the row within a minute; the still URL is versioned so scrapers drop it.')}
      {row('Thumbnails', 'Speed-coloured track on {m("card")}, 2–2.5 px, no dots, ends hidden, same ramp. Served as inline SVG in the list payload (≈ 3 KB each after downsampling to 400 segments).')}
      {row('Estimates', 'A sail with no maneuver data (older recordings) shows ≈ before its tack count on the list and no tacks/gybes tiles on the card.')}
      {row('Awareness', 'The share page and list are the best entry for the app: the "Open in app" link and the footer card from the awareness handoff apply here too, nothing extra.')}
    </div>
    <div style="margin-top: auto; padding: 12px 14px; border-radius: 10px; background: #171C23; color: #9AA4B1; font-size: 12px">Decide: (1) autoplay once on {m("/r/")} when arriving from a shared link, or always wait for the tap? (2) is the home strip three sails or one (the newest, larger)? (3) list filter by venue, or by sailor you follow (needs accounts)?</div>
  </div>
</div>'''

if __name__ == '__main__':
    still, _ = build_all()
    rows = sails()
    open(OUT + 'Web-Sail-Share.dc.html', 'w').write(wrap('Web · /r/7Q2K — Sail Replay share page, loads as the still', share_page(still), 1280, 1000, bg='#0B0E12'))
    open(OUT + 'Web-Sail-Share-Phone.dc.html', 'w').write(wrap('Web · /r/7Q2K at phone width', share_page(still, phone=True), 390, 860, bg='#0B0E12'))
    open(OUT + 'Web-Sails-List.dc.html', 'w').write(wrap('Web · /replays — Sail Replays list', list_page(rows, still), 1280, 820, bg='#0B0E12'))
    open(OUT + 'Web-Desktop-Sails-Entry.dc.html', 'w').write(home_entry(rows))
    open(OUT + 'Web-Sails-Spec.dc.html', 'w').write(wrap('Sail Replays on the web — load state, entry points, data', spec(), 1400, 900))
    print('ok', [(r['id'], r['tacks']) for r in rows])
