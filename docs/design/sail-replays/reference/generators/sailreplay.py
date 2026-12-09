"""Animated sail card (the replay): the still card plus a 14 s replay that draws the track,
counts the tacks and builds the speed trace. One HTML with inline JS; window.seek(t) for frame capture."""
import json, math, sys
sys.path.insert(0, '/tmp/claude-0/s/324172253302/scratchpad/gen')
from sailcard import load, trim_ends, compass, icon, TXT, RND, GROUND, CARD, HAIR, INK, BODY, SEC, DIS, RAMP, GYBE, wrap
OUT = '/tmp/claude-0/s/324172253302/scratchpad/ww/project/'
W = H = 1080; PAD = 56
TRACK_TOP, TRACK_BOT = 380, 820
TRACE_TOP, TRACE_BOT = 846, 906
STATS_Y = 950
DUR = 14.0; T0, T1 = 0.6, 11.6   # replay window in seconds of animation

def build():
    S = load(); pts, step = S['pts'], S['step']
    i0, i1 = trim_ends(pts, step)
    lat0 = sum(p[0] for p in pts) / len(pts)
    kx = 111320.0 * math.cos(math.radians(lat0)); ky = 111320.0
    xs = [p[1] * kx for p in pts]; ys = [-p[0] * ky for p in pts]
    minx, maxx = min(xs[i0:i1+1]), max(xs[i0:i1+1]); miny, maxy = min(ys[i0:i1+1]), max(ys[i0:i1+1])
    aw, ah = W - 2*PAD - 40, TRACK_BOT - TRACK_TOP - 40
    sc = min(aw/(maxx-minx), ah/(maxy-miny))
    ox = PAD + 20 + (aw - (maxx-minx)*sc)/2; oy = TRACK_TOP + 20 + (ah - (maxy-miny)*sc)/2
    P = [[round(ox + (xs[i]-minx)*sc, 1), round(oy + (ys[i]-miny)*sc, 1), pts[i][2], pts[i][3]] for i in range(len(pts))]
    tacks = sum(1 for m in S['man'] if m['type']=='tack'); gybes = sum(1 for m in S['man'] if m['type']=='gybe')
    mins = round(S['dur']/60)
    wd = S['wind']; ws = [w[2] for w in S['windObs']]; wg = [w[3] for w in S['windObs']]
    data = {'P': P, 'step': step, 'i0': i0, 'i1': i1, 'man': S['man'], 'max': S['max'], 'start': S['start'], 'tacks': tacks}
    lock_x = W - PAD - 44 - 14 - 182
    bar = 500*sc; nx, ny = PAD+10, TRACK_BOT-10
    svg = f'''<svg id="card" xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="{TXT}">
<rect width="{W}" height="{H}" fill="{GROUND}"/>
<text x="{PAD}" y="{PAD+26}" font-size="26" font-weight="600" fill="{SEC}">Sat 5 Dec 2026 · 11:04 am · Port Townsend Bay</text>
<g transform="translate({lock_x},{PAD-6})">{icon(44)}<text x="58" y="33" font-family="{RND}" font-size="32" font-weight="800" letter-spacing="-0.03em" fill="{INK}">Wind<tspan font-weight="500" fill="{SEC}"> Watch</tspan></text></g>
<text id="num" x="{PAD-8}" y="{118+206}" font-family="{RND}" font-size="248" font-weight="800" letter-spacing="-0.05em" fill="{INK}">0</text>
<text id="noun" x="{PAD+290}" y="{118+206}" font-family="{RND}" font-size="64" font-weight="600" letter-spacing="-0.02em" fill="{BODY}">tacks</text>
<text id="sub" x="{PAD}" y="{118+258}" font-size="28" font-weight="500" fill="{SEC}">11:04 am · 0.3 kt</text>
<g id="furn">
<line x1="{nx}" y1="{ny}" x2="{nx+bar:.1f}" y2="{ny}" stroke="{SEC}" stroke-width="2"/><line x1="{nx}" y1="{ny-6}" x2="{nx}" y2="{ny+6}" stroke="{SEC}" stroke-width="2"/><line x1="{nx+bar:.1f}" y1="{ny-6}" x2="{nx+bar:.1f}" y2="{ny+6}" stroke="{SEC}" stroke-width="2"/>
<text x="{nx+bar/2:.1f}" y="{ny-10}" text-anchor="middle" font-size="18" font-weight="600" fill="{SEC}">500 m</text>
<g transform="translate({W-PAD-22},{TRACK_TOP+6})"><path d="M0,-16 L8,10 L0,5 L-8,10 Z" fill="{SEC}"/><text x="0" y="30" text-anchor="middle" font-size="16" font-weight="700" fill="{SEC}">N</text></g>
<g transform="translate({W-PAD-22},{TRACK_TOP+86}) rotate({(wd+180)%360})"><path d="M0,-18 L11,18 L0,10 L-11,18 Z" fill="{INK}"/></g>
<text x="{W-PAD-44}" y="{TRACK_TOP+92}" text-anchor="end" font-size="22" font-weight="600" fill="{BODY}">wind {compass(wd)} {min(ws)}–{max(wg)} kt</text>
</g>
<g id="halo"></g><g id="ink"></g><g id="dots"></g>
<g id="top" opacity="0"><circle id="topc" r="9" fill="{GROUND}" stroke="{INK}" stroke-width="3"/><line id="topl" stroke="{INK}" stroke-width="2" stroke-opacity="0.7"/><text id="topt" text-anchor="end" font-family="{RND}" font-size="30" font-weight="800" fill="{INK}">{S['max']['kt']:.1f}<tspan font-family="{TXT}" font-size="20" font-weight="600" fill="{SEC}"> kt top</tspan></text></g>
<g id="boat" opacity="0"><circle r="11" fill="{INK}" stroke="{GROUND}" stroke-width="3"/><path id="boath" d="M0,-20 L5,-9 L-5,-9 Z" fill="{INK}"/></g>
<g id="trace"><line x1="{PAD}" y1="{TRACE_BOT}" x2="{W-PAD}" y2="{TRACE_BOT}" stroke="{HAIR}" stroke-width="1.5"/><text x="{PAD}" y="{TRACE_TOP-6}" font-size="16" font-weight="700" letter-spacing="0.08em" fill="{SEC}">SPEED</text><text x="{W-PAD}" y="{TRACE_TOP-6}" text-anchor="end" font-size="16" font-weight="600" fill="{DIS}">0–9 kt · 11:04 → 11:57</text><g id="tr"></g><g id="trt"></g><line id="ph" y1="{TRACE_TOP}" y2="{TRACE_BOT}" stroke="{INK}" stroke-width="2" opacity="0"/></g>
<g id="stats" opacity="0">
<line x1="{PAD}" y1="{STATS_Y-22}" x2="{W-PAD}" y2="{STATS_Y-22}" stroke="{HAIR}" stroke-width="1.5"/>'''
    stats = [('DISTANCE', f'{S["dist"]:.1f}', 'nm'), ('AVERAGE', f'{S["avg"]:.1f}', 'kt'), ('TOP SPEED', f'{S["max"]["kt"]:.1f}', 'kt'), ('TIME', f'{mins}', 'min')]
    cw = (W-2*PAD)/4
    for k,(lab,val,unit) in enumerate(stats):
        x = PAD + k*cw
        svg += f'<text x="{x:.0f}" y="{STATS_Y+18}" font-size="18" font-weight="700" letter-spacing="0.08em" fill="{SEC}">{lab}</text><text x="{x:.0f}" y="{STATS_Y+72}" font-family="{RND}" font-size="52" font-weight="800" letter-spacing="-0.02em" fill="{INK}">{val}<tspan font-family="{TXT}" font-size="22" font-weight="600" fill="{SEC}" dx="6">{unit}</tspan></text>'
    svg += '</g></svg>'
    js = '''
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
for(var i=i0;i<i1;i++){var c=col((P[i][2]+P[i+1][2])/2);
  var h=el('line',{x1:P[i][0],y1:P[i][1],x2:P[i+1][0],y2:P[i+1][1],stroke:GROUND,'stroke-width':13,'stroke-linecap':'round',opacity:0});halo.appendChild(h);
  var l=el('line',{x1:P[i][0],y1:P[i][1],x2:P[i+1][0],y2:P[i+1][1],stroke:c,'stroke-width':7,'stroke-linecap':'round',opacity:0});ink.appendChild(l);segs.push([h,l]);
  var t=el('line',{x1:tx(i),y1:ty(P[i][2]),x2:tx(i+1),y2:ty(P[i+1][2]),stroke:c,'stroke-width':3,'stroke-linecap':'round',opacity:0});tr.appendChild(t);tsegs.push(t);}
var man=D.man.filter(function(m){return m.type==='tack'||m.type==='gybe'});
man.forEach(function(m){var i=Math.max(i0,Math.min(i1,Math.floor(m.t/step)));var tack=m.type==='tack';
  var d=el('circle',{cx:P[i][0],cy:P[i][1],r:8,fill:tack?'#FFFFFF':GY,stroke:GROUND,'stroke-width':3,opacity:0});dots.appendChild(d);
  var k=el('line',{x1:tx(i),x2:tx(i),y1:TT-2,y2:TT+8,stroke:tack?'#FFFFFF':GY,'stroke-width':2,opacity:0});trt.appendChild(k);dotEls.push({m:m,i:i,d:d,k:k});});
var im=Math.max(i0,Math.min(i1,Math.floor(D.max.t/step)));
$('topc').setAttribute('cx',P[im][0]);$('topc').setAttribute('cy',P[im][1]);
$('topl').setAttribute('x1',P[im][0]-7);$('topl').setAttribute('y1',P[im][1]-7);$('topl').setAttribute('x2',P[im][0]-116);$('topl').setAttribute('y2',P[im][1]-86);
$('topt').setAttribute('x',P[im][0]-120);$('topt').setAttribute('y',P[im][1]-96);
function clock(sec){return new Date(START+sec*1000).toLocaleTimeString('en-US',{hour:'numeric',minute:'2-digit',timeZone:'America/Los_Angeles'}).toLowerCase()}
var shown=0;
function seek(a){ // a = animation seconds 0..DUR
  a=Math.max(0,Math.min(DUR,a));
  var f=Math.max(0,Math.min(1,(a-T0)/(T1-T0))); // replay progress
  var sail=f*total, idx=i0+Math.floor(sail/step), n=idx-i0;
  if(n<shown){for(var j=n;j<shown;j++){segs[j][0].setAttribute('opacity',0);segs[j][1].setAttribute('opacity',0);tsegs[j].setAttribute('opacity',0);}shown=n;}
  else{for(var j=shown;j<n;j++){segs[j][0].setAttribute('opacity',1);segs[j][1].setAttribute('opacity',1);tsegs[j].setAttribute('opacity',1);}shown=n;}
  var cnt=0;dotEls.forEach(function(o){var on=o.i<=idx;o.d.setAttribute('opacity',on?1:0);o.k.setAttribute('opacity',on?1:0);if(on&&o.m.type==='tack')cnt++;});
  $('num').textContent=cnt;
  var cur=P[Math.min(i1,idx)];
  var boat=$('boat');
  if(f>0&&f<1){boat.setAttribute('opacity',1);boat.setAttribute('transform','translate('+cur[0]+','+cur[1]+')');$('boath').setAttribute('transform','rotate('+cur[3]+')');
    $('sub').textContent=clock(sail+i0*step)+' · '+cur[2].toFixed(1)+' kt';$('ph').setAttribute('opacity',1);$('ph').setAttribute('x1',tx(idx));$('ph').setAttribute('x2',tx(idx));}
  else{boat.setAttribute('opacity',0);$('ph').setAttribute('opacity',0);}
  if(f>=1){$('sub').textContent='and 1 gybe · 53 min on the water';}
  else if(f<=0){$('sub').textContent='11:04 am · 0.3 kt';}
  $('top').setAttribute('opacity',idx>=im?1:0);
  var so=Math.max(0,Math.min(1,(a-T1)/0.6));$('stats').setAttribute('opacity',so);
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
    js = (js.replace('__DATA__', json.dumps(data, separators=(',',':'))).replace('__RAMP__', json.dumps(RAMP)).replace('__GYBE__', GYBE).replace('__GROUND__', GROUND)
            .replace('__TTOP__', str(TRACE_TOP)).replace('__TBOT__', str(TRACE_BOT)).replace('__DUR__', str(DUR)).replace('__T0__', str(T0)).replace('__T1__', str(T1)))
    html = f'<div style="width: {W}px; height: {H}px">{svg}</div>{js}'
    return html

def spec():
    row = lambda k, v: f'<b style="color: #FFFFFF">{k}</b><span>{v}</span>'
    m = lambda t: f'<span style="font-family: ui-monospace, Menlo, monospace; font-size: 11.5px">{t}</span>'
    return f'''<div style="width: 1400px; height: 900px; box-sizing: border-box; padding: 40px 44px; background: #0B0E12; color: #FFFFFF; font-family: {TXT}; display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 36px; font-size: 13px; line-height: 1.5">
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">The replay, 14 seconds</div>
    <div style="color: #C7CED8">The still card is the last frame. Everything that moves is the sail itself happening: the track draws at a constant time scale (53 min → 11 s), every stat runs live from zero and lands on the recorded total, the speed trace fills in under it, the boat marker shows heading. Nothing decorative moves. Loops when posted; the hold at the end is the card people screenshot.</div>
    <div style="display: grid; grid-template-columns: 96px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('0.0–0.6 s', 'Header, lockup, identity row (username · boat class), empty track band, stats at zero, furniture (N, wind, scale) fade in over 0.5 s. The live readout at the right of the identity row shows the clock: "11:04 am · 0.3 kt".')}
      {row('0.6–11.6 s', 'Replay. Track segments appear in order; speed trace draws in step; the readout is live time and speed; the boat marker (white dot + heading tick) leads the line. Stats run live: distance and time accumulate, top speed is the running max. Each tack: its white dot pops <b>and the TACKS tile increments</b> at the same frame; the gybe pops in red-orange and GYBES goes to 1. At 11:17 the top-speed ring and leader appear and stay.')}
      {row('11.6–12.2 s', 'Boat marker, playhead and live readout fade; stats snap to the recorded totals. This frame is the still card.')}
      {row('12.2–14 s', 'Hold. Export ends here; social loops restart from 0.')}
      {row('Easing', 'None on the replay (linear time is the point). 0.5 s ease-out on the fades. No camera moves, no zoom, no parallax.')}
      {row('Tap', 'In the app, tapping the card replays it; a scrub on the speed trace seeks. On the canvas: click the card to replay.')}
    </div>
  </div>
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">What was added to the still</div>
    <div style="color: #C7CED8">The <b>speed trace</b> strip above the stats (846–906 px, 0–9 kt, same ramp, tack ticks on its top edge). It exists because the replay needs a timeline, and it earns its place on the still too: it shows the rhythm of the sail — the long reaches, the slow stop — that the track alone can\'t.</div>
    <div style="display: grid; grid-template-columns: 96px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('Trace', '3 px round-capped segments, x = time, y = speed clipped at 9 kt, label "SPEED" 16 px left and the range/clock right in {m("ink.disabled")}. Tack ticks 2 px white, gybe tick in {m("#EC5A2A")}. Playhead 2 px white during the replay only.')}
      {row('Boat marker', '11 px white dot, 3 px ground ring, heading triangle (GPS heading, not COG-smoothed). Never on the still.')}
      {row('Readout', 'Right end of the identity row during replay: {m("11:17 am · 7.4 kt")}, 30 px Semibold {m("ink.body")}, tabular numerals. Time of day in the venue\'s zone. Gone on the still.')}
      {row('Counters', 'Stats tiles are the counters; same glyph size, so nothing shifts. They step, never tween digits.')}
    </div>
  </div>
  <div style="display: flex; flex-direction: column; gap: 14px">
    <div style="font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: #9AA4B1; font-weight: 600">How it ships</div>
    <div style="display: grid; grid-template-columns: 96px 1fr; gap: 8px 12px; border: 1px solid #2A2F36; border-radius: 10px; padding: 12px 14px; font-size: 12px; color: #C7CED8">
      {row('Render', 'On the phone: the same SwiftUI drawing stepped through {m("seek(t)")} and written frame by frame with AVAssetWriter, 30 fps, H.264, 1080×1080, ~14 s, no audio track. Target under 4 MB. No server (ADR 0001: share works without an account).')}
      {row('Formats', 'Square MP4 (default), 9:16 MP4 for stories (track band taller, stats under), and the still PNG. A short GIF (480 px, 10 fps, 2 MB) only as the iMessage fallback where video previews don\'t autoplay.')}
      {row('Share sheet', 'Video and still are both offered; video first. The still is also the video\'s poster frame. Hide-start/finish applies to both.')}
      {row('Reference', 'The canvas board is the spec: {m("Sail-Card-Replay.dc.html")} runs the real timing in JS with {m("window.seek(seconds)")}, which is what produced the MP4 in the handoff — match it frame for frame.')}
      {row('Not now', 'Aerial imagery, coastline, music, titles, slow-motion on highlights. The replay is the sail at constant speed on a dark ground; that is the style.')}
    </div>
    <div style="margin-top: auto; padding: 12px 14px; border-radius: 10px; background: #171C23; color: #9AA4B1; font-size: 12px">Decide: (1) 14 s, or shorter (10 s) for feeds that cut off? (2) keep the speed trace on the still, or only in the video? (3) boat marker with heading tick, or a plain dot?</div>
  </div>
</div>'''

if __name__ == '__main__':
    open(OUT + 'Sail-Card-Replay-Spec.dc.html', 'w').write(wrap('Sail card replay — timing, additions, shipping', spec(), 1400, 900))
    print('ok')
