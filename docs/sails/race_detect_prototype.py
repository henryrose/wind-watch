#!/usr/bin/env python3
"""Race-or-practice prototype (parked, see SAILS-CONTEXT.md §6).

Usage: python3 race_detect_prototype.py track1.gpx [track2.gpx ...]
Needs numpy. Files that start within 10 min of the previous one's end are stitched into one outing.
Prints, per outing: estimated wind direction, then race / pre-start / drill segments.
This is a throwaway sketch to port into text2sail (TypeScript) later; thresholds were tuned on ten tracks.
"""
import sys, math, datetime as dt
from xml.etree import ElementTree as ET
from zoneinfo import ZoneInfo
import numpy as np

LA = ZoneInfo('America/Los_Angeles')
NS = {'g': 'http://www.topografix.com/GPX/1/1'}
STEP = 5  # resample interval, seconds

def load(path):
    pts = []
    for p in ET.parse(path).getroot().iterfind('.//g:trkpt', NS):
        t = p.find('g:time', NS)
        if t is not None:
            pts.append((float(p.get('lat')), float(p.get('lon')),
                        dt.datetime.fromisoformat(t.text.replace('Z', '+00:00')).timestamp()))
    return pts

def xy(lat, lon, lat0, lon0):
    return ((lon - lon0) * math.cos(math.radians(lat0)) * 111320, (lat - lat0) * 111320)

def outing(pts):
    """Resample onto a fixed grid; keep the raw gap each sample was interpolated across."""
    r, j, t = [], 0, pts[0][2]
    while t <= pts[-1][2]:
        while pts[j + 1][2] < t: j += 1
        a, b = pts[j], pts[j + 1]
        f = 0 if b[2] == a[2] else (t - a[2]) / (b[2] - a[2])
        r.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, t, b[2] - a[2])); t += STEP
    X = np.array([xy(q[0], q[1], r[0][0], r[0][1]) for q in r])
    V = np.vstack([np.zeros(2), np.diff(X, axis=0)]) / STEP
    V = np.vstack([np.convolve(V[:, i], np.ones(3) / 3, mode='same') for i in (0, 1)]).T
    return dict(X=X, T=np.array([q[2] for q in r]), gap=np.array([q[3] for q in r]),
                spd=np.hypot(V[:, 0], V[:, 1]) * 1.94384,
                cog=(np.degrees(np.arctan2(V[:, 0], V[:, 1])) + 360) % 360)

# 1. Wind from the track: find turns, split them into two opposite groups, the group that loses more speed is tacks.
def turns(t, win=6, thresh=70, minspd=1.2):
    h = np.degrees(np.unwrap(np.radians(t['cog']))); out = []; i = 0
    while i < len(h) - win:
        pre = t['spd'][max(0, i - 6):i]
        if t['gap'][i:i + win].max() > 15 or len(pre) < 4 or not (t['spd'][max(0, i - 4):i] > minspd).all():
            i += 1; continue
        d = h[i + win] - h[i]
        if abs(d) >= thresh:
            out.append(dict(i=i, mid=(h[i] + d / 2) % 360, loss=pre.mean() - t['spd'][i:i + win + 1].min())); i += win
        else: i += 1
    return out

def wind_from(t):
    tu = turns(t)
    if len(tu) < 3: return None
    a = np.radians([x['mid'] for x in tu]) * 2
    axis = (np.degrees(np.arctan2(np.sin(a).mean(), np.cos(a).mean())) / 2) % 180
    near = [x for x in tu if abs((x['mid'] - axis + 540) % 360 - 180) < 90]
    far = [x for x in tu if x not in near]
    loss = lambda g: np.median([x['loss'] for x in g]) if g else -1  # median: robust to junk turns (e.g. on land)
    tacks = near if loss(near) >= loss(far) else far
    r = np.radians([x['mid'] for x in tacks])
    return (np.degrees(np.arctan2(np.sin(r).mean(), np.cos(r).mean())) + 360) % 360

# 2. Legs: distance upwind over time, split at turning points more than `prom` metres apart.
def legs(t, prom=60):
    w = np.radians(t['wind']); u = np.array([np.sin(w), np.cos(w)])
    up = np.convolve(np.pad(t['X'] @ u, (3, 3), mode='edge'), np.ones(7) / 7, mode='valid')
    pts, d, hi, lo = [0], 0, 0, 0
    for i in range(1, len(up)):
        if up[i] > up[hi]: hi = i
        if up[i] < up[lo]: lo = i
        if d >= 0 and up[hi] - up[i] > prom and hi > pts[-1]: pts.append(hi); d = -1; lo = i
        elif d <= 0 and up[i] - up[lo] > prom and lo > pts[-1]: pts.append(lo); d = 1; hi = i
    pts.append(len(up) - 1)
    return [dict(a=a, b=b, kind='beat' if up[b] > up[a] else 'run', m=abs(up[b] - up[a]), min=(b - a) * STEP / 60,
                 gapfrac=float((t['gap'][a:b + 1] > 30).mean()) if b > a else 0) for a, b in zip(pts, pts[1:])]

def milling_before(t, i, win=36):  # the 3 min before i stay within 250 m
    X = t['X'][max(0, i - win):i + 1]
    return len(X) >= 12 and np.max(np.hypot(*(X - X.mean(0)).T)) < 250

# 3. Classify.
def classify(t):
    L = legs(t); cut = len(L)
    for k, l in enumerate(L):  # end of session: long gaps, or faster than a dinghy (on land / in a car)
        kt = l['m'] / (l['min'] * 60) * 1.94384 if l['min'] > 0 else 0
        if (l['gapfrac'] >= 0.3 and l['min'] >= 10) or t['gap'][l['a']:l['b'] + 1].max() > 600 \
                or kt > 12 or (l['kind'] == 'beat' and kt > 6):
            cut = k; break
    L = [l for l in L[:cut] if l['gapfrac'] < 0.3]
    out, i = [], 0
    while i < len(L):
        l = L[i]
        if l['kind'] == 'beat':  # race: alternating legs of similar length >= 200 m, after milling
            j = i
            while j + 1 < len(L) and L[j + 1]['kind'] != L[j]['kind'] and 0.6 * l['m'] <= L[j + 1]['m'] <= 1.6 * l['m']: j += 1
            n = j - i + 1
            if n >= 2 and j + 1 < len(L) and L[j + 1]['kind'] == 'beat' and L[j + 1]['m'] >= 0.35 * l['m']: j += 1; n += 1  # upwind finish
            if l['m'] >= 200 and n >= 2 and milling_before(t, l['a']):
                out.append(['race', l['a'], L[j]['b'], n, np.mean([x['m'] for x in L[i:j + 1]])]); i = j + 1; continue
        j = i  # drill: 4+ alternating short legs
        while j + 1 < len(L) and L[j + 1]['kind'] != L[j]['kind'] and 60 <= L[j + 1]['m'] < 200: j += 1
        if j - i + 1 >= 4 and l['m'] < 200:
            out.append(['drill', l['a'], L[j]['b'], j - i + 1, np.mean([x['m'] for x in L[i:j + 1]])]); i = j + 1; continue
        i += 1
    for k, s in enumerate(out):  # drill running straight into a race = pre-start
        if s[0] == 'drill' and k + 1 < len(out) and out[k + 1][0] == 'race' and (out[k + 1][1] - s[2]) * STEP <= 120: s[0] = 'pre-start'
    return out

if __name__ == '__main__':
    files = sorted((p for p in (load(f) for f in sys.argv[1:]) if len(p) > 2), key=lambda p: p[0][2])
    groups = []
    for p in files:
        if groups and p[0][2] - groups[-1][-1][2] < 600: groups[-1] += p
        else: groups.append(list(p))
    for g in groups:
        t = outing(g); t['wind'] = wind_from(t)
        when = lambda k: dt.datetime.fromtimestamp(t['T'][k], LA).strftime('%H:%M')
        if t['wind'] is None: print(f"{dt.datetime.fromtimestamp(t['T'][0], LA):%a %d %b %Y}: too few turns to estimate wind"); continue
        segs = classify(t)
        kind = 'RACE DAY' if any(s[0] == 'race' for s in segs) else 'practice'
        print(f"{dt.datetime.fromtimestamp(t['T'][0], LA):%a %d %b %Y}  {kind}  (wind from ~{t['wind']:.0f}°)")
        for k, a, b, n, m in segs: print(f"   {k:9} {when(a)}–{when(b)}  {n} legs, ~{m:.0f} m each")
