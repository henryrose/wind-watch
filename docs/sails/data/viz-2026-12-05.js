/* Animated, speed-coloured track + synced speed trace for the Boat Haven reaches post. */
(function () {
  var S = window.SAIL;
  if (!S) return;
  var P = S.pts, STEP = S.step, TOTAL = (P.length - 1) * STEP;
  var START = Date.parse(S.start);

  // Sequential blue ramp (light = slow, dark = fast), same as the PSSC post.
  var RAMP = ['#86b6ef', '#6da7ec', '#5598e7', '#3987e5', '#2a78d6', '#256abf', '#1c5cab', '#184f95', '#104281', '#0d366b'];
  var MAX_KT = 9;
  var GYBE = '#d9622b';
  function hex(h) { return [1, 3, 5].map(function (i) { return parseInt(h.substr(i, 2), 16); }); }
  var RAMP_RGB = RAMP.map(hex);
  function speedColor(kt) {
    var x = Math.max(0, Math.min(1, kt / MAX_KT)) * (RAMP.length - 1);
    var i = Math.min(RAMP.length - 2, Math.floor(x)), f = x - i;
    var a = RAMP_RGB[i], b = RAMP_RGB[i + 1];
    return 'rgb(' + a.map(function (v, k) { return Math.round(v + (b[k] - v) * f); }).join(',') + ')';
  }
  function clock(t, secs) {
    return new Date(START + t * 1000).toLocaleTimeString('en-US', secs
      ? { hour: 'numeric', minute: '2-digit', second: '2-digit', timeZone: 'America/Los_Angeles' }
      : { hour: 'numeric', minute: '2-digit', timeZone: 'America/Los_Angeles' });
  }
  function at(t) {
    t = Math.max(0, Math.min(TOTAL, t));
    var i = Math.min(P.length - 2, Math.floor(t / STEP)), f = (t - i * STEP) / STEP;
    var a = P[i], b = P[i + 1];
    var dh = ((b[3] - a[3] + 540) % 360) - 180;
    return { lat: a[0] + (b[0] - a[0]) * f, lon: a[1] + (b[1] - a[1]) * f, kt: a[2] + (b[2] - a[2]) * f, hd: a[3] + dh * f, i: i };
  }
  var MAN = S.man.filter(function (m) { return m.type === 'tack' || m.type === 'gybe'; });
  var tackNo = 0, gybeNo = 0;
  MAN.forEach(function (m) { m.n = m.type === 'tack' ? ++tackNo : ++gybeNo; m.p = at(m.t); });

  var state = { t: 0, playing: false, userPaused: false };
  var listeners = [];
  function seek(t) {
    state.t = Math.max(0, Math.min(TOTAL, t));
    listeners.forEach(function (fn) { fn(state.t); });
  }

  // ---------------- Map ----------------
  var mapEl = document.getElementById('sail-map');
  if (mapEl && window.L) (function () {
    var map = L.map(mapEl, { preferCanvas: true, scrollWheelZoom: false, dragging: !L.Browser.mobile, tap: false, zoomSnap: 0.25 });
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 19, className: 'soft-tiles',
      attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
    }).addTo(map);
    var lats = P.map(function (p) { return p[0]; }), lons = P.map(function (p) { return p[1]; });
    map.fitBounds([[Math.min.apply(null, lats), Math.min.apply(null, lons)], [Math.max.apply(null, lats), Math.max.apply(null, lons)]], { padding: [26, 26] });

    // Full track faded; a full-colour copy is revealed up to the playhead.
    var bright = [];
    for (var i = 0; i < P.length - 1; i++) {
      var ll = [[P[i][0], P[i][1]], [P[i + 1][0], P[i + 1][1]]];
      var c = speedColor((P[i][2] + P[i + 1][2]) / 2);
      L.polyline(ll, { color: c, weight: 3.5, opacity: 0.18, lineCap: 'round', interactive: false }).addTo(map);
      bright.push(L.polyline(ll, { color: c, weight: 3.5, opacity: 0, lineCap: 'round', interactive: false }).addTo(map));
    }
    var shown = 0; // number of bright segments currently visible

    // Tack and gybe markers appear as the boat reaches them.
    var manLayers = MAN.map(function (m) {
      var tack = m.type === 'tack';
      return L.circleMarker([m.p.lat, m.p.lon], {
        radius: 5, weight: 2, color: tack ? '#1e2b30' : GYBE, fillColor: tack ? '#fff' : GYBE, fillOpacity: 1
      }).bindTooltip((tack ? 'Tack ' : 'Gybe ') + m.n + ' &middot; ' + clock(m.t), { direction: 'top', offset: [0, -6], className: 'map-tip' });
    });

    // Top and bottom speed, always labelled.
    var narrow = mapEl.clientWidth < 500;
    function note(t, text, dir) {
      var p = at(t);
      L.circleMarker([p.lat, p.lon], { radius: 6, color: '#fff', weight: 2, fillColor: '#1e2b30', fillOpacity: 1, interactive: false })
        .bindTooltip(text, { permanent: true, direction: dir, offset: dir === 'left' ? [-8, 0] : dir === 'top' ? [0, -8] : dir === 'bottom' ? [0, 8] : [8, 0], className: 'map-note' })
        .addTo(map);
    }
    note(S.max.t, 'Top speed <b>' + S.max.kt.toFixed(1) + ' kt</b> &middot; ' + clock(S.max.t), narrow ? 'top' : 'left');
    note(S.min.t, 'Slowest <b>' + S.min.kt.toFixed(1) + ' kt</b>' + (narrow ? '' : ' (dead stop)') + ' &middot; ' + clock(S.min.t), narrow ? 'top' : 'left');

    // Boat: an arrow pointing along the course, coloured by speed.
    var boat = L.marker([P[0][0], P[0][1]], {
      interactive: false, keyboard: false, zIndexOffset: 1000,
      icon: L.divIcon({ className: 'boat', iconSize: [26, 26], iconAnchor: [13, 13],
        html: '<svg viewBox="0 0 26 26" width="26" height="26"><path d="M13 2 L21 23 L13 18.5 L5 23 Z" stroke="#fff" stroke-width="2" stroke-linejoin="round"/></svg>' })
    }).addTo(map);
    var boatSvg = boat.getElement().querySelector('svg'), boatPath = boatSvg.querySelector('path');

    // Live read-out, top right.
    var hud = L.control({ position: 'topright' });
    hud.onAdd = function () {
      var d = L.DomUtil.create('div', 'hud');
      d.innerHTML = '<div class="hud-spd"><b>0.0</b><span>kt</span></div><div class="hud-time"></div>' +
        '<div class="hud-count"><span><i class="k-tack"></i>Tacks <b class="n-tack">0</b></span><span><i class="k-gybe"></i>Gybes <b class="n-gybe">0</b></span></div>';
      L.DomEvent.disableClickPropagation(d);
      return d;
    };
    hud.addTo(map);
    var hb = hud.getContainer();
    var spdEl = hb.querySelector('.hud-spd b'), timeEl = hb.querySelector('.hud-time');
    var nTack = hb.querySelector('.n-tack'), nGybe = hb.querySelector('.n-gybe');

    // Wind measured at the Northwest Maritime Center station, bottom left; follows the replay.
    var W = S.windObs || [];
    var wind = L.control({ position: 'bottomleft' });
    wind.onAdd = function () {
      var d = L.DomUtil.create('div', 'wind');
      d.innerHTML = '<svg viewBox="0 0 24 24" width="22" height="22"><path d="M12 3v15M6 12l6 7 6-7" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>' +
        '<span>Wind <b class="w-spd"></b><br><small>NW Maritime Center station</small></span>';
      return d;
    };
    wind.addTo(map);
    var windSvg = wind.getContainer().querySelector('svg'), windTxt = wind.getContainer().querySelector('.w-spd');
    var COMPASS = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW'];
    function windAt(t) { var o = W[0]; for (var j = 0; j < W.length && W[j][0] <= t; j++) o = W[j]; return o; }

    listeners.push(function (t) {
      var p = at(t);
      var k = Math.min(bright.length, Math.floor(t / STEP) + (t > 0 ? 1 : 0));
      while (shown < k) bright[shown++].setStyle({ opacity: 1 });
      while (shown > k) bright[--shown].setStyle({ opacity: 0 });
      boat.setLatLng([p.lat, p.lon]);
      boatSvg.style.transform = 'rotate(' + p.hd + 'deg)';
      boatPath.setAttribute('fill', speedColor(p.kt));
      spdEl.textContent = p.kt.toFixed(1);
      timeEl.textContent = clock(t, true);
      var nt = 0, ng = 0;
      MAN.forEach(function (m, j) {
        var on = m.t <= t;
        if (on) { if (m.type === 'tack') nt++; else ng++; }
        var lay = manLayers[j];
        if (on && !map.hasLayer(lay)) lay.addTo(map);
        else if (!on && map.hasLayer(lay)) map.removeLayer(lay);
      });
      nTack.textContent = nt; nGybe.textContent = ng;
      var w = windAt(t);
      if (w) {
        windSvg.style.transform = 'rotate(' + w[1] + 'deg)';
        windTxt.textContent = COMPASS[Math.round(w[1] / 22.5) % 16] + ' ' + w[2] + ' kt, gusts ' + w[3];
      }
    });
  })();

  // ---------------- Speed trace (also the scrubber) ----------------
  var chart = document.getElementById('sail-chart');
  var svgNS = 'http://www.w3.org/2000/svg';
  function el(name, attrs, text) {
    var n = document.createElementNS(svgNS, name);
    for (var k in attrs) n.setAttribute(k, attrs[k]);
    if (text != null) n.textContent = text;
    return n;
  }
  if (chart) (function () {
    var W = Math.max(320, Math.round(chart.clientWidth || 720)), H = W < 500 ? 170 : 190;
    var m = { t: 22, r: 10, b: 26, l: 30 }, iw = W - m.l - m.r, ih = H - m.t - m.b, YMAX = 10;
    function x(t) { return m.l + (t / TOTAL) * iw; }
    function y(kt) { return m.t + ih - (Math.min(YMAX, kt) / YMAX) * ih; }
    var svg = el('svg', { viewBox: '0 0 ' + W + ' ' + H, role: 'slider', tabindex: 0,
      'aria-label': 'Boat speed over time. Use the arrow keys to move through the sail.', 'aria-valuemin': 0, 'aria-valuemax': Math.round(TOTAL / 60) });
    [0, 2, 4, 6, 8, 10].forEach(function (v) {
      svg.appendChild(el('line', { x1: m.l, x2: W - m.r, y1: y(v), y2: y(v), stroke: v === 0 ? '#a7a294' : '#e6e2d9', 'stroke-width': 1 }));
      svg.appendChild(el('text', { x: m.l - 6, y: y(v) + 4, 'text-anchor': 'end', class: 'ax' }, v));
    });
    svg.appendChild(el('text', { x: m.l - 6, y: m.t - 9, 'text-anchor': 'end', class: 'ax' }, 'kt'));
    // Time axis: every 10 minutes on the clock.
    var first = Math.ceil(START / 600000) * 600000;
    for (var ms = first; ms <= START + TOTAL * 1000; ms += 600000) {
      var tt = (ms - START) / 1000;
      svg.appendChild(el('text', { x: x(tt), y: H - 6, 'text-anchor': 'middle', class: 'ax' }, clock(tt).replace(/ [AP]M/, '')));
      svg.appendChild(el('line', { x1: x(tt), x2: x(tt), y1: m.t + ih, y2: m.t + ih + 4, stroke: '#a7a294' }));
    }
    // Manoeuvre ticks.
    MAN.forEach(function (mn) {
      svg.appendChild(el('line', { x1: x(mn.t), x2: x(mn.t), y1: m.t, y2: m.t + ih, stroke: mn.type === 'tack' ? '#1e2b30' : GYBE, 'stroke-opacity': mn.type === 'tack' ? 0.16 : 0.6, 'stroke-width': 1 }));
    });
    var d = '', area = '';
    P.forEach(function (p, i) { d += (i ? 'L' : 'M') + x(i * STEP).toFixed(1) + ',' + y(p[2]).toFixed(1); });
    area = d + 'L' + x(TOTAL) + ',' + y(0) + 'L' + x(0) + ',' + y(0) + 'Z';
    var clipId = 'sail-clip';
    var defs = el('defs', {}), clip = el('clipPath', { id: clipId }), clipRect = el('rect', { x: 0, y: 0, width: m.l, height: H });
    clip.appendChild(clipRect); defs.appendChild(clip);
    var grad = el('linearGradient', { id: 'sail-grad', x1: 0, x2: 0, y1: 1, y2: 0 });
    [[0, RAMP[0]], [0.5, RAMP[4]], [0.9, RAMP[9]]].forEach(function (s) { grad.appendChild(el('stop', { offset: s[0], 'stop-color': s[1] })); });
    defs.appendChild(grad);
    svg.appendChild(defs);
    svg.appendChild(el('path', { d: d, fill: 'none', stroke: '#c9c4b8', 'stroke-width': 1.4, 'stroke-linejoin': 'round' }));
    var lit = el('g', { 'clip-path': 'url(#' + clipId + ')' });
    lit.appendChild(el('path', { d: area, fill: 'url(#sail-grad)', 'fill-opacity': 0.18 }));
    lit.appendChild(el('path', { d: d, fill: 'none', stroke: 'url(#sail-grad)', 'stroke-width': 1.8, 'stroke-linejoin': 'round' }));
    svg.appendChild(lit);
    // Top and bottom speed.
    function mark(t, kt, label, below) {
      var cx = x(t), cy = y(kt), right = cx > W - 140;
      svg.appendChild(el('circle', { cx: cx, cy: cy, r: 3.5, fill: '#1e2b30', stroke: '#fff', 'stroke-width': 1.5 }));
      svg.appendChild(el('text', { x: cx + (right ? -7 : 7), y: below ? cy - 6 : cy + 4, 'text-anchor': right ? 'end' : 'start', class: 'dl' }, label));
    }
    mark(S.max.t, S.max.kt, 'Top ' + S.max.kt.toFixed(1) + ' kt', false);
    mark(S.min.t, S.min.kt, 'Slowest ' + S.min.kt.toFixed(1) + ' kt', true);
    // Playhead.
    var head = el('line', { y1: m.t - 4, y2: m.t + ih, stroke: '#1e2b30', 'stroke-width': 1.25 });
    var dot = el('circle', { r: 4.5, fill: '#1e2b30', stroke: '#fff', 'stroke-width': 1.5 });
    svg.appendChild(head); svg.appendChild(dot);
    chart.appendChild(svg);

    listeners.push(function (t) {
      var p = at(t), hx = x(t);
      clipRect.setAttribute('width', hx);
      head.setAttribute('x1', hx); head.setAttribute('x2', hx);
      dot.setAttribute('cx', hx); dot.setAttribute('cy', y(p.kt)); dot.setAttribute('fill', speedColor(p.kt));
      svg.setAttribute('aria-valuenow', Math.round(t / 60));
      svg.setAttribute('aria-valuetext', clock(t) + ', ' + p.kt.toFixed(1) + ' knots');
    });

    // Drag or tap the trace to scrub; arrows step through it.
    var dragging = false;
    function tAt(ev) {
      var r = svg.getBoundingClientRect(), px = (ev.clientX - r.left) * (W / r.width);
      return ((px - m.l) / iw) * TOTAL;
    }
    svg.addEventListener('pointerdown', function (ev) { dragging = true; svg.setPointerCapture(ev.pointerId); state.userPaused = true; pause(); seek(tAt(ev)); });
    svg.addEventListener('pointermove', function (ev) { if (dragging) seek(tAt(ev)); });
    svg.addEventListener('pointerup', function () { dragging = false; });
    svg.addEventListener('pointercancel', function () { dragging = false; });
    svg.addEventListener('keydown', function (ev) {
      var dt = { ArrowRight: 30, ArrowLeft: -30, PageUp: 300, PageDown: -300 }[ev.key];
      if (ev.key === 'Home') dt = -TOTAL; if (ev.key === 'End') dt = TOTAL;
      if (ev.key === ' ') { ev.preventDefault(); toggle(); return; }
      if (dt == null) return;
      ev.preventDefault(); state.userPaused = true; pause(); seek(state.t + dt);
    });
  })();

  // ---------------- Playback ----------------
  var playBtn = document.getElementById('sail-play'), restartBtn = document.getElementById('sail-restart'), rateSel = document.getElementById('sail-rate');
  var raf = null, last = null, holdUntil = 0;
  function rate() { return rateSel ? +rateSel.value : 60; }
  function setBtn() {
    if (!playBtn) return;
    playBtn.innerHTML = state.playing ? '&#10074;&#10074;' : '&#9654;';
    playBtn.setAttribute('aria-label', state.playing ? 'Pause replay' : 'Play replay');
  }
  function frame(now) {
    raf = null;
    if (!state.playing) return;
    if (last === null) last = now;
    var dt = Math.min(0.25, (now - last) / 1000); last = now;
    if (holdUntil) {
      if (now < holdUntil) { raf = requestAnimationFrame(frame); return; }
      holdUntil = 0; seek(0);
    }
    var t = state.t + dt * rate();
    if (t >= TOTAL) { seek(TOTAL); holdUntil = now + 3000; }
    else seek(t);
    raf = requestAnimationFrame(frame);
  }
  function play() { if (state.playing) return; if (state.t >= TOTAL) seek(0); state.playing = true; last = null; setBtn(); if (!raf) raf = requestAnimationFrame(frame); }
  function pause() { state.playing = false; holdUntil = 0; setBtn(); if (raf) { cancelAnimationFrame(raf); raf = null; } }
  function toggle() { if (state.playing) { state.userPaused = true; pause(); } else { state.userPaused = false; play(); } }
  if (playBtn) playBtn.addEventListener('click', toggle);
  if (restartBtn) restartBtn.addEventListener('click', function () { seek(0); state.userPaused = false; play(); });

  var reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (reduceMotion) { seek(TOTAL); setBtn(); return; }
  seek(0); setBtn();
  var fig = document.getElementById('sail-figure');
  if ('IntersectionObserver' in window && fig) {
    new IntersectionObserver(function (es) {
      es.forEach(function (e) {
        if (e.isIntersecting && !state.userPaused) play(); else if (!e.isIntersecting) pause();
      });
    }, { threshold: 0.35 }).observe(fig);
  } else play();
})();
