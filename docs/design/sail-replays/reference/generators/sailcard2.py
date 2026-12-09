"""Sail card v2: identity (username + boat class) instead of a hero number; the track is the hero;
tacks and gybes join the stats. One skeleton serves the still (filled in Python) and the replay (filled by JS)."""
import json, math, sys, os
sys.path.insert(0, '/tmp/claude-0/s/324172253302/scratchpad/gen')
from sailcard import load, trim_ends, compass, icon, speed_color, dist_m, TXT, RND, GROUND, CARD, HAIR, INK, BODY, SEC, DIS, RAMP, GYBE, wrap
OUT = '/tmp/claude-0/s/324172253302/scratchpad/ww/project/'
W = H = 1080; PAD = 56
ID_Y = 118                       # identity row top
TRACK_TOP, TRACK_BOT = 230, 820
TRACE_TOP, TRACE_BOT = 846, 906
STATS_Y = 950
DUR, T0, T1 = 14.0, 0.6, 11.6
USER, BOAT, SAILNO = 'henry', 'ILCA 7', '212946'

def geometry(S):
    pts, step = S['pts'], S['step']
    i0, i1 = trim_ends(pts, step)
    lat0 = sum(p[0] for p in pts) / len(pts)
    kx = 111320.0 * math.cos(math.radians(lat0)); ky = 111320.0
    xs = [p[1] * kx for p in pts]; ys = [-p[0] * ky for p in pts]
    minx, maxx = min(xs[i0:i1+1]), max(xs[i0:i1+1]); miny, maxy = min(ys[i0:i1+1]), max(ys[i0:i1+1])
    aw, ah = W - 2*PAD - 40, TRACK_BOT - TRACK_TOP - 40
    sc = min(aw/(maxx-minx), ah/(maxy-miny))
    ox = PAD + 20 + (aw - (maxx-minx)*sc)/2; oy = TRACK_TOP + 20 + (ah - (maxy-miny)*sc)/2
    P = [[round(ox + (xs[i]-minx)*sc, 1), round(oy + (ys[i]-miny)*sc, 1), pts[i][2], pts[i][3]] for i in range(len(pts))]
    return P, i0, i1, sc

def skeleton(S, P, i0, i1, sc, still):
    tacks = sum(1 for m in S['man'] if m['type']=='tack'); gybes = sum(1 for m in S['man'] if m['type']=='gybe')
    mins = round(S['dur']/60)
    wd = S['wind']; ws = [w[2] for w in S['windObs']]; wg = [w[3] for w in S['windObs']]
    lock_x = W - PAD - 44 - 14 - 182
    bar = 500*sc; nx, ny = PAD+10, TRACK_BOT-10
    tx = lambda i: PAD + (i-i0)/(i1-i0)*(W-2*PAD); ty = lambda kt: TRACE_BOT - max(0, min(1, kt/9))*(TRACE_BOT-TRACE_TOP)
    o = [f'<svg id="card" xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="{TXT}" role="img" aria-label="Sail card: {USER}, {BOAT}, Saturday 5 December, Port Townsend Bay">',
         f'<rect width="{W}" height="{H}" fill="{GROUND}"/>',
         f'<text x="{PAD}" y="{PAD+26}" font-size="26" font-weight="600" fill="{SEC}">Sat 5 Dec 2026 · 11:04 am · Port Townsend Bay</text>',
         f'<g transform="translate({lock_x},{PAD-6})">{icon(44)}<text x="58" y="33" font-family="{RND}" font-size="32" font-weight="800" letter-spacing="-0.03em" fill="{INK}">Wind<tspan font-weight="500" fill="{SEC}"> Watch</tspan></text></g>',
         # identity row: avatar + username + boat class; live readout on the right during replay
         f'<text x="{PAD-2}" y="{ID_Y+46}" font-family="{RND}" font-size="48" font-weight="800" letter-spacing="-0.03em" fill="{INK}">{USER}<tspan font-family="{TXT}" font-size="30" font-weight="600" letter-spacing="0" fill="{SEC}" dx="18">{BOAT}</tspan><tspan font-family="{TXT}" font-size="30" font-weight="500" letter-spacing="0" fill="{DIS}" dx="10">· {SAILNO}</tspan></text>',
         f'<text id="live" x="{W-PAD}" y="{ID_Y+46}" text-anchor="end" font-size="30" font-weight="600" fill="{BODY}" opacity="0">11:04 am · 0.3 kt</text>',
         '<g id="furn">',
         f'<line x1="{nx}" y1="{ny}" x2="{nx+bar:.1f}" y2="{ny}" stroke="{SEC}" stroke-width="2"/><line x1="{nx}" y1="{ny-6}" x2="{nx}" y2="{ny+6}" stroke="{SEC}" stroke-width="2"/><line x1="{nx+bar:.1f}" y1="{ny-6}" x2="{nx+bar:.1f}" y2="{ny+6}" stroke="{SEC}" stroke-width="2"/>',
         f'<text x="{nx+bar/2:.1f}" y="{ny-10}" text-anchor="middle" font-size="18" font-weight="600" fill="{SEC}">500 m</text>',
         f'<g transform="translate({W-PAD-22},{TRACK_TOP+16})"><path d="M0,-16 L8,10 L0,5 L-8,10 Z" fill="{SEC}"/><text x="0" y="30" text-anchor="middle" font-size="16" font-weight="700" fill="{SEC}">N</text></g>',
         f'<g transform="translate({W-PAD-22},{TRACK_TOP+96}) rotate({(wd+180)%360})"><path d="M0,-18 L11,18 L0,10 L-11,18 Z" fill="{INK}"/></g>',
         f'<text x="{W-PAD-44}" y="{TRACK_TOP+102}" text-anchor="end" font-size="22" font-weight="600" fill="{BODY}">wind {compass(wd)} {min(ws)}–{max(wg)} kt</text>',
         '</g>', '<g id="halo">', ]
    if still:
        for i in range(i0, i1):
            o.append(f'<line x1="{P[i][0]}" y1="{P[i][1]}" x2="{P[i+1][0]}" y2="{P[i+1][1]}" stroke="{GROUND}" stroke-width="13" stroke-linecap="round"/>')
    o.append('</g><g id="ink">')
    if still:
        for i in range(i0, i1):
            o.append(f'<line x1="{P[i][0]}" y1="{P[i][1]}" x2="{P[i+1][0]}" y2="{P[i+1][1]}" stroke="{speed_color((P[i][2]+P[i+1][2])/2)}" stroke-width="7" stroke-linecap="round"/>')
    o.append('</g><g id="dots">')
    idx = lambda t: max(i0, min(i1, int(t/S['step'])))
    if still:
        for m in S['man']:
            if m['type'] in ('tack', 'gybe'):
                i = idx(m['t']); o.append(f'<circle cx="{P[i][0]}" cy="{P[i][1]}" r="8" fill="{INK if m["type"]=="tack" else GYBE}" stroke="{GROUND}" stroke-width="3"/>')
    o.append('</g>')
    im = idx(S['max']['t']); mx, my = P[im][0], P[im][1]
    o.append(f'<g id="top" opacity="{1 if still else 0}"><circle cx="{mx}" cy="{my}" r="9" fill="{GROUND}" stroke="{INK}" stroke-width="3"/><line x1="{mx-7}" y1="{my-7}" x2="{mx-116}" y2="{my-86}" stroke="{INK}" stroke-width="2" stroke-opacity="0.7"/><text x="{mx-120}" y="{my-96}" text-anchor="end" font-family="{RND}" font-size="30" font-weight="800" fill="{INK}">{S["max"]["kt"]:.1f}<tspan font-family="{TXT}" font-size="20" font-weight="600" fill="{SEC}"> kt top</tspan></text></g>')
    o.append(f'<g id="boat" opacity="0"><circle r="11" fill="{INK}" stroke="{GROUND}" stroke-width="3"/><path id="boath" d="M0,-20 L5,-9 L-5,-9 Z" fill="{INK}"/></g>')
    # speed trace
    o.append(f'<g id="trace"><line x1="{PAD}" y1="{TRACE_BOT}" x2="{W-PAD}" y2="{TRACE_BOT}" stroke="{HAIR}" stroke-width="1.5"/><text x="{PAD}" y="{TRACE_TOP-6}" font-size="16" font-weight="700" letter-spacing="0.08em" fill="{SEC}">SPEED</text><text x="{W-PAD}" y="{TRACE_TOP-6}" text-anchor="end" font-size="16" font-weight="600" fill="{DIS}">0–9 kt · 11:04 → 11:57</text><g id="tr">')
    if still:
        for i in range(i0, i1):
            o.append(f'<line x1="{tx(i):.1f}" y1="{ty(P[i][2]):.1f}" x2="{tx(i+1):.1f}" y2="{ty(P[i+1][2]):.1f}" stroke="{speed_color((P[i][2]+P[i+1][2])/2)}" stroke-width="3" stroke-linecap="round"/>')
    o.append('</g><g id="trt">')
    if still:
        for m in S['man']:
            if m['type'] in ('tack', 'gybe'):
                i = idx(m['t']); o.append(f'<line x1="{tx(i):.1f}" x2="{tx(i):.1f}" y1="{TRACE_TOP-2}" y2="{TRACE_TOP+8}" stroke="{INK if m["type"]=="tack" else GYBE}" stroke-width="2"/>')
    o.append(f'</g><line id="ph" y1="{TRACE_TOP}" y2="{TRACE_BOT}" stroke="{INK}" stroke-width="2" opacity="0"/></g>')
    # stats: six tiles, values carry ids so the replay can run them live
    stats = [('dist', 'DISTANCE', f'{S["dist"]:.1f}', 'nm'), ('top', 'TOP SPEED', f'{S["max"]["kt"]:.1f}', 'kt'), ('time', 'TIME', f'{mins}', 'min'), ('tacks', 'TACKS', f'{tacks}', ''), ('gybes', 'GYBES', f'{gybes}', '')]
    cw = (W-2*PAD)/len(stats)
    o.append(f'<g id="stats"><line x1="{PAD}" y1="{STATS_Y-22}" x2="{W-PAD}" y2="{STATS_Y-22}" stroke="{HAIR}" stroke-width="1.5"/>')
    for k, (sid, lab, val, unit) in enumerate(stats):
        x = PAD + k*cw
        o.append(f'<text x="{x:.0f}" y="{STATS_Y+18}" font-size="18" font-weight="700" letter-spacing="0.08em" fill="{SEC}">{lab}</text><text x="{x:.0f}" y="{STATS_Y+72}" font-family="{RND}" font-size="52" font-weight="800" letter-spacing="-0.02em" fill="{INK}"><tspan id="v-{sid}">{val}</tspan><tspan font-family="{TXT}" font-size="22" font-weight="600" fill="{SEC}" dx="6">{unit}</tspan></text>')
    o.append('</g></svg>')
    return '\n'.join(o)

JS = r'''
<script>
(function(){
var D=__DATA__, RAMP=__RAMP__, MAX=9, GY='__GYBE__', GROUND='__GROUND__', W=1080, PAD=56, TT=__TTOP__, TB=__TBOT__, DUR=__DUR__, T0=__T0__, T1=__T1__;
var P=D.P, step=D.step, i0=D.i0, i1=D.i1, total=(i1-i0)*step, START=Date.parse(D.start);
function rgb(h){return [1,3,5].map(function(i){return parseInt(h.substr(i,2),16)})}
var RR=RAMP.map(rgb);
function col(kt){var x=Math.max(0,Math.min(1,kt/MAX))*(RAMP.length-1),i=Math.min(RAMP.length-2,Math.floor(x)),f=x-i,a=RR[i],b=RR[i+1];return 'rgb('+a.map(function(v,k){return Math.round(v+(b[k]-v)*f)}).join(',')+')'}
function el(n,a){var e=document.createElementNS('http://www.w3.org/2000/svg',n);for(var k in a)e.setAttribute(k,a[k]);return e}
var $=function(id){return document.getElementById(id)};
var halo=$('halo'),ink=$('ink'),dots=$('dots'),tr=$('tr'),trt=$('trt');
var segs=[],tsegs=[],dotEls=[];
var tx=function(i){return PAD+(i-i0)/(i1-i0)*(W-2*PAD)}, ty=function(kt){return TB-Math.max(0,Math.min(1,kt/MAX))*(TB-TT)};
// cumulative distance (nm) and running top speed from the START of the recording (stats are whole-sail numbers)
var cum=[0],topk=[P[0][2]];
for(var i=1;i<P.length;i++){var a=D.LL[i-1],b=D.LL[i];var dy=(b[0]-a[0])*111320,dx=(b[1]-a[1])*111320*Math.cos(a[0]*Math.PI/180);cum.push(cum[i-1]+Math.hypot(dx,dy)/1852);topk.push(Math.max(topk[i-1],P[i][2]));}
for(var i=i0;i<i1;i++){var c=col((P[i][2]+P[i+1][2])/2);
  var h=el('line',{x1:P[i][0],y1:P[i][1],x2:P[i+1][0],y2:P[i+1][1],stroke:GROUND,'stroke-width':13,'stroke-linecap':'round',opacity:0});halo.appendChild(h);
  var l=el('line',{x1:P[i][0],y1:P[i][1],x2:P[i+1][0],y2:P[i+1][1],stroke:c,'stroke-width':7,'stroke-linecap':'round',opacity:0});ink.appendChild(l);segs.push([h,l]);
  var t=el('line',{x1:tx(i),y1:ty(P[i][2]),x2:tx(i+1),y2:ty(P[i+1][2]),stroke:c,'stroke-width':3,'stroke-linecap':'round',opacity:0});tr.appendChild(t);tsegs.push(t);}
var man=D.man.filter(function(m){return m.type==='tack'||m.type==='gybe'});
man.forEach(function(m){var i=Math.max(i0,Math.min(i1,Math.floor(m.t/step)));var tack=m.type==='tack';
  var d=el('circle',{cx:P[i][0],cy:P[i][1],r:8,fill:tack?'#FFFFFF':GY,stroke:GROUND,'stroke-width':3,opacity:0});dots.appendChild(d);
  var k=el('line',{x1:tx(i),x2:tx(i),y1:TT-2,y2:TT+8,stroke:tack?'#FFFFFF':GY,'stroke-width':2,opacity:0});trt.appendChild(k);dotEls.push({m:m,i:i,d:d,k:k});});
var im=Math.max(i0,Math.min(i1,Math.floor(D.max.t/step)));
function clock(sec){return new Date(START+sec*1000).toLocaleTimeString('en-US',{hour:'numeric',minute:'2-digit',timeZone:'America/Los_Angeles'}).toLowerCase()}
var shown=0;
function seek(a){
  a=Math.max(0,Math.min(DUR,a));
  var f=Math.max(0,Math.min(1,(a-T0)/(T1-T0)));
  var sail=f*total, idx=i0+Math.floor(sail/step), n=idx-i0;
  if(n<shown){for(var j=n;j<shown;j++){segs[j][0].setAttribute('opacity',0);segs[j][1].setAttribute('opacity',0);tsegs[j].setAttribute('opacity',0);}shown=n;}
  else{for(var j=shown;j<n;j++){segs[j][0].setAttribute('opacity',1);segs[j][1].setAttribute('opacity',1);tsegs[j].setAttribute('opacity',1);}shown=n;}
  var tk=0,gb=0;dotEls.forEach(function(o){var on=o.i<=idx;o.d.setAttribute('opacity',on?1:0);o.k.setAttribute('opacity',on?1:0);if(on){if(o.m.type==='tack')tk++;else gb++;}});
  var cur=P[Math.min(i1,idx)], boat=$('boat'), live=$('live');
  if(f>0&&f<1){boat.setAttribute('opacity',1);boat.setAttribute('transform','translate('+cur[0]+','+cur[1]+')');$('boath').setAttribute('transform','rotate('+cur[3]+')');
    live.setAttribute('opacity',1);live.textContent=clock(idx*step)+' · '+cur[2].toFixed(1)+' kt';$('ph').setAttribute('opacity',1);$('ph').setAttribute('x1',tx(idx));$('ph').setAttribute('x2',tx(idx));
    var secs=idx*step, nm=cum[idx];
    $('v-dist').textContent=nm.toFixed(1);$('v-time').textContent=Math.round(secs/60);$('v-top').textContent=topk[idx].toFixed(1);
    $('v-tacks').textContent=tk;$('v-gybes').textContent=gb;}
  else{boat.setAttribute('opacity',0);$('ph').setAttribute('opacity',0);live.setAttribute('opacity',0);}
  if(f>=1){$('v-dist').textContent=D.fin.dist;$('v-time').textContent=D.fin.time;$('v-top').textContent=D.fin.top;$('v-tacks').textContent=D.fin.tacks;$('v-gybes').textContent=D.fin.gybes;}
  if(f<=0){$('v-dist').textContent='0.0';$('v-time').textContent='0';$('v-top').textContent='0.0';$('v-tacks').textContent='0';$('v-gybes').textContent='0';}
  $('top').setAttribute('opacity',idx>=im?1:0);
  $('furn').setAttribute('opacity',Math.min(1,a/0.5));
}
window.seek=seek;
var t0=null,raf=null;
function loop(ts){if(t0===null)t0=ts;var a=(ts-t0)/1000;seek(a);if(a<DUR)raf=requestAnimationFrame(loop);}
window.play=function(){if(raf)cancelAnimationFrame(raf);t0=null;raf=requestAnimationFrame(loop);};
if(!window.__nostart){window.play();}
var card=$('card');card.style.cursor='pointer';card.addEventListener('click',function(){window.play();});
})();
</script>'''

def build_all():
    S = load(); P, i0, i1, sc = geometry(S)
    still = skeleton(S, P, i0, i1, sc, True)
    tacks = sum(1 for m in S['man'] if m['type']=='tack'); gybes = sum(1 for m in S['man'] if m['type']=='gybe')
    data = {'P': P, 'LL': [[p[0], p[1]] for p in S['pts']], 'step': S['step'], 'i0': i0, 'i1': i1, 'man': S['man'], 'max': S['max'], 'start': S['start'],
            'fin': {'dist': f'{S["dist"]:.1f}', 'avg': f'{S["avg"]:.1f}', 'top': f'{S["max"]["kt"]:.1f}', 'time': str(round(S['dur']/60)), 'tacks': str(tacks), 'gybes': str(gybes)}}
    js = (JS.replace('__DATA__', json.dumps(data, separators=(',',':'))).replace('__RAMP__', json.dumps(RAMP)).replace('__GYBE__', GYBE).replace('__GROUND__', GROUND)
            .replace('__TTOP__', str(TRACE_TOP)).replace('__TBOT__', str(TRACE_BOT)).replace('__DUR__', str(DUR)).replace('__T0__', str(T0)).replace('__T1__', str(T1)))
    replay = f'<div style="width: {W}px; height: {H}px">{skeleton(S, P, i0, i1, sc, False)}</div>{js}'
    return still, replay

def anatomy(svg):
    small = svg.replace('width="1080" height="1080"', 'width="560" height="560"', 1)
    thumb = svg.replace('width="1080" height="1080"', 'width="160" height="160"', 1)
    thumb2 = svg.replace('width="1080" height="1080"', 'width="96" height="96"', 1)
    row = lambda k, v: f'<b style="color: #FFFFFF">{k}</b><span>{v}</span>'
    m = lambda t: f'<span style="font-family: ui-monospace, Menlo, monospace; font-size: 11.5px">{t}</span>'
    return f'''<div style="width: 1640px; height: 900px; box-sizing: border-box; padding: 40px 44px; background: #0B0E12; color: #FFFFFF; font-family: {TXT}; display: grid; grid-template-columns: 560px 1fr 1fr; gap: 40px; font-size: 13px; line-height: 1.5">
  <div style="display: flex; flex-direction: column; gap: 18px">
    <div style="border-radius: 16px; overflow: hidden; box-shadow: 0 0 0 1px #2A2F36">{small}</div>
    <div style="display: flex; gap: 16px; align-items: flex-end">
      <div style="border-radius: 8px; overflow: hidden">{thumb}</div>
      <div style="border-radius: 6px; overflow: hidden">{thumb2}</div>
      <div style="color: #9AA4B1; font-size: 12px; max-width: 240px">At feed sizes the track is what survives — a coloured scrawl on black, with a name. That is the test: does it still look like a sail?</div>
    </div>
  </div>
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">What the card is (v2)</div>
    <div style="color: #C7CED8">One image of one recorded sail. The <b>track is the hero</b>; who sailed it and in what sits above it; the numbers sit below it, all five equal. No single number is promoted — the sail speaks for itself, and the replay (next board) is where the card earns its share.</div>
    <div style="display: grid; grid-template-columns: 104px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('Canvas', '1080 × 1080 px, ground {m("#0B0E12")}, 56 px margin, no radius. 9:16 later by stretching the track band.')}
      {row('Header', 'Date · start time · venue, 26 px Semibold secondary, bay-level venue. Lockup right, the only brand.')}
      {row('Identity', '<b>username</b> Rounded Heavy 48, tracking −3 % · boat class 30 px Semibold secondary, 18 px gap · sail number 30 px Medium {m("ink.disabled")} after a middle dot, only when set. No avatar. Username is the text2sail handle; boat class and sail number are a per-boat setting in the app. During the replay the right end of this row is the live clock + speed.')}
      {row('Track', 'Band 230–820, 20 px inset, aspect kept, equirectangular. 7 px round-capped segments in the speed ramp over a 13 px ground halo. Tacks white 8 px dots with a ground ring, gybes {m("#EC5A2A")}. Top speed: ring + leader + "8.7 kt top". N, wind TO-arrow with the station range, 500 m scale.')}
      {row('Speed trace', '846–906, x = time, y = 0–9 kt, same ramp, tack and gybe ticks on its top edge. "SPEED" left, range and clock right in disabled grey.')}
      {row('Stats', 'Five equal tiles: distance nm · top speed kt · time min · tacks · gybes. Label 18 px tracked, value Rounded 52 Heavy, unit 22 secondary. One decimal; counts are integers with no unit. No average: top speed and distance ÷ time already say it.')}
    </div>
  </div>
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">Rules</div>
    <div style="display: grid; grid-template-columns: 104px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('Identity', 'Username, boat class and sail number come from the profile, never typed per sail. No username yet (not signed in) → the row shows the boat alone, or nothing; the card still works. Never the real name unless the username is the real name. No sail number set → nothing after the class.')}
      {row('Hide ends', 'On by default: the track is cut within 100 m of its first and last fix (the dock stays hidden; the first tack off the marina does not). Stats are computed on the whole recording.')}
      {row('Live stats', 'In the replay every tile runs from 0: distance and time accumulate, top speed is the running max, tacks and gybes count up as their dots pop. They land on the recorded totals at the end.')}
      {row('Speed ramp', '{m("#4FA3D8 → #3FC2A0 → #8DD44A → #F2D13D → #F59A2B")}, 0 → 9 kt, per segment. Warm is fast; no red on the track.')}
      {row('Honesty', 'Recorded numbers, nothing smoothed; wind is the nearest station\'s observed range, never the forecast; no station within 10 km → no wind line.')}
      {row('Never', 'Map tiles; a shoreline until it is ours; photos; a URL; emoji; a promoted number.')}
    </div>
    <div style="margin-top: auto; padding: 12px 14px; border-radius: 10px; background: #171C23; color: #9AA4B1; font-size: 12px">Decided 8 Dec: no hero number, no avatar, sail number when set, five stats (average dropped). Open: 9:16 layout; what the card shows for a sailor with no username.</div>
  </div>
</div>'''

if __name__ == '__main__':
    still, replay = build_all()
    open(OUT + 'Sail-Card.dc.html', 'w').write(wrap('Sail card — square 1080, 5 Dec 2026 (v2: identity, track hero)', f'<div style="width: 1080px; height: 1080px">{still}</div>', 1080, 1080))
    open(OUT + 'Sail-Card-Anatomy.dc.html', 'w').write(wrap('Sail card — anatomy and rules (v2)', anatomy(still), 1640, 900))
    open(OUT + 'Sail-Card-Replay.dc.html', 'w').write(wrap('Sail card — replay (animated), click to play', replay, 1080, 1080))
    open('/tmp/claude-0/s/324172253302/scratchpad/sail/sail-card-1080.svg', 'w').write(still)
    print('ok')
