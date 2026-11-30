// StudioSync's Song page: the shared DAW view, stage 1 (view only), and the song's history on the same timeline. Drawn on a canvas from the
// topics lib/dawview.lua publishes (daw, dawc<k>, dawcur, dawhist), which app.js hands over as an 'ss-state' event. What's sent: "I'm looking"
// (so Live sync builds the topics at all), Play/Stop together (refused by Live sync for whoever may not), "Restore this", which only opens that
// version on the panel's own Restore page, where it asks as ever, and stage 2's item and marker edits (below: lib/dawedit.lua checks and
// applies them). Stage 3's piano roll and automation lanes are pianoroll.js and autolanes.js, through the hooks at window.ssDaw (X, below).
// Bandmates' text goes in as text (canvas fillText, textContent), never HTML. No framework or CDN. GPL-3.0-or-later. (James, rt)
'use strict';
(() => {
  const mk = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const arr = (x) => (Array.isArray(x) ? x : []);
  const clamp = (v, a, z) => Math.max(a, Math.min(z, v));
  const PEAK = {}; // peak character -> 0..1
  '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_'.split('').forEach((c, i) => { PEAK[c] = i / 63; });
  const KIND = { a: 'added an item', c: 'changed an item', d: 'deleted something', r: 'brought something back', t: 'changed the track',
    f: 'changed plug-ins', e: 'changed automation or settings', m: 'changed tempo or markers' };

  // ---- the page itself: Project > Arrange (tabs.js's shell: ssTabs.sub below, rt-ui1) --------------------------------------------------
  const page = mk('div', 'song');
  page.id = 'song';
  page.hidden = true;
  page.innerHTML = // (fixed markup, no data in it)
    '<div class="dbar">' +
    '<button type="button" class="dplay" title="Play together: everyone starts from your edit cursor, after a bar’s count-in" aria-label="Play together">▶</button>' +
    '<button type="button" class="dstop" title="Stop together" aria-label="Stop together">■</button>' +
    '<label class="dskip" title="Play together jumps over the time selection on every computer, as REAPER’s Play (skip time selection)"><input type="checkbox"> skip selection</label>' +
    '<span class="dtime" aria-live="off"></span>' +
    '<label class="dfollow">Follow <select aria-label="Watch a bandmate"></select></label>' +
    '<button type="button" class="dfit" title="Whole project">Fit</button>' +
    '<button type="button" class="dhistb" aria-pressed="false" title="The project’s life: every change, saved versions, notes">History</button>' +
    '</div>' +
    '<div class="dhist" hidden><canvas class="dstrip" height="36" aria-label="When things changed: saved versions and changes over time"></canvas>' +
    '<div class="dlegend"></div><div class="dvers"><ol></ol><div class="ddetail"></div></div></div>' +
    '<div class="dwrap"><canvas class="dcv" role="img" aria-label="The project’s arrange view"></canvas><div class="dtip" hidden></div></div>' +
    '<div class="dmsg dim" role="status"></div>';
  const q = (s) => page.querySelector(s);
  const cv = q('.dcv'), wrap = q('.dwrap'), tip = q('.dtip'), msg = q('.dmsg'), sel = q('.dfollow select');
  const strip = q('.dstrip'), histBox = q('.dhist'), histBtn = q('.dhistb'), vlist = q('.dvers ol'), detail = q('.ddetail');
  const ctx = cv.getContext('2d');

  let onSong = false;
  function showPage(song) {
    onSong = song;
    if (song) { want(); resize(); }
  }

  // ---- talking to Live sync ----------------------------------------------------------------------------------------------------------
  // View / Edit (rt-ui7, docs/rt/ui-web-plan.md 2.6): an edit (an item or marker's, a note's, an envelope's, a send's) goes only while the page
  // is in Edit, with `edit: true` in it (lib/dawedit.lua and lib/dawmidi.lua refuse one without); in View nothing is sent. Looks, Play/Stop
  // together and Follow aren't edits.
  const EDITS = ['edit', 'note', 'auto', 'send'];
  let editing = false, editAt = 0;
  function act(o) {
    const k = EDITS.find((n) => o[n] && typeof o[n] === 'object');
    if (k) {
      if (!editing) return Promise.reject(new Error('View'));
      o = Object.assign({}, o, { [k]: Object.assign({}, o[k], { edit: true }) });
      editAt = performance.now();
    }
    return fetch('api/action', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-StudioSync': '1' },
      body: JSON.stringify(Object.assign({ topic: 'daw' }, o)) }).then((r) => { if (!r.ok) throw new Error(String(r.status)); });
  }
  let histOn = false;
  // (Live sync builds the Song page's topics only while a page says it's looking: every 10 s, and at once on a change)
  // (watch: whose view this page follows, so their StudioSync sends it over the link a few times a second meanwhile: lib/follow.lua. rt-follow)
  function want() { if (onSong && !document.hidden) act({ want: true, history: histOn, watch: watched() }).catch(() => {}); }
  setInterval(want, 10000);
  document.addEventListener('visibilitychange', want);

  // ---- the state ---------------------------------------------------------------------------------------------------------------------
  const T = {}; // topics as last received (the stream sends only the changed ones)
  let engine = false, head = null, lanes = [], cur = null, curAt = 0, hist = null, songEnd = 10;
  function model() {
    head = T.daw && T.daw.key ? T.daw : null;
    lanes = [];
    if (!head) return;
    songEnd = Math.max(10, head.len || 0);
    for (let k = 0; k < (head.chunks || 0); k++) {
      const c = T['dawc' + k];
      if (!c || c.key !== head.key || c.gone) continue;
      arr(c.tr).forEach((items, j) => {
        lanes[c.from + j] = arr(items);
        for (const it of arr(items)) songEnd = Math.max(songEnd, it.p + it.l);
      });
    }
    layout();
  }
  // seed: only topics not had yet (the stream's first, whole snapshot can come before this script listens; later ones carry changes only)
  function take(s, seed) {
    const t = s.topics || {};
    engine = !!s.engine;
    let song = false;
    for (const k in t) {
      if (seed && k in T) continue;
      T[k] = t[k];
      if (k === 'daw' || /^dawc\d+$/.test(k)) song = true;
    }
    if (song) { const first = !head; model(); if (first && head) fit(); dirty = true; roCheck(); }
    if (!seed) edTake(t, song);
    if (t.dawsend || t.daw) renderSends();
    if (t.dawcur) { cur = t.dawcur; curAt = performance.now(); followView(); followList(); }
    if (t.dawhist) { hist = t.dawhist; histPanel(); dirty = true; }
    bar();
    draw();
  }
  addEventListener('ss-state', (e) => take(e.detail || {}, false));
  fetch('api/state').then((r) => r.json()).then((s) => take(s, true)).catch(() => {});

  // ---- the view: seconds at the left edge, pixels a second, vertical scroll -------------------------------------------------------------
  let x0 = 0, pps = 20, y0 = 0, W = 300, H = 200, dirty = true, follow = 'off';
  const off = document.createElement('canvas'), octx = off.getContext('2d');
  const narrow = () => W < 480;
  const HEAD = () => (narrow() ? 64 : 140), TOP = 34, LANE = () => (narrow() ? 30 : 40);
  const xOf = (t) => HEAD() + (t - x0) * pps;
  // Stage 3's hooks, filled by pianoroll.js and autolanes.js (window.ssDaw, at the end): X.extra(i) px of automation lanes under track i,
  // X.drawAuto(g, i, y, part) draws them ('body', then 'head' over the names column), X.isOpen(i), X.header(i) for a tap on a track's name,
  // the pointer in the lanes (X.autoDown / autoMove / autoUp / autoTap / autoAdd / autoMenu), and X.openMidi(h) a MIDI item's piano roll.
  const X = {};
  let tops = [0]; // each track's top, px below the first's (its lane, then its automation lanes): layout()
  // Each track's lane as tall, against the others, as REAPER draws it (the topic's h, px there: the middle one is LANE() px here), within
  // 16 px and four lanes. rt-ui7
  let hk = 0;
  function laneH(i) {
    const h = hk && head && head.tracks[i] && head.tracks[i].h;
    return h ? clamp(Math.round(h * hk), 16, LANE() * 4) : LANE();
  }
  // An item's box in its track's lane, [top, height] (a track with fixed lanes: the item's row, ln of nl). rt-ui7
  function itemBox(i, it) {
    const y = laneY(i), h = laneH(i), tr = head && head.tracks[i], nl = (tr && tr.nl) || 1, r = it && it.ln < nl ? it.ln || 0 : 0;
    return nl > 1 ? [y + 1 + r * (h - 2) / nl, (h - 2) / nl] : [y + 2, h - 4];
  }
  function layout() {
    const n = head ? head.tracks.length : 0;
    const hs = head ? head.tracks.map((t) => t && t.h).filter((h) => h > 0).sort((a, z) => a - z) : [];
    hk = hs.length ? LANE() / hs[hs.length >> 1] : 0;
    tops = [0];
    for (let i = 0; i < n; i++) tops[i + 1] = tops[i] + laneH(i) + (X.extra ? X.extra(i) : 0);
  }
  const laneY = (i) => TOP + (i < tops.length ? tops[i] : tops[tops.length - 1] + (i - tops.length + 1) * LANE()) - y0;
  // The track whose lane or automation holds y (px in the canvas): -1 above the first, the track count below the last.
  function trackAt(y) {
    const c = y - TOP + y0, n = tops.length - 1;
    if (c < 0) return -1;
    if (c >= tops[n]) return n;
    let lo = 0, hi = n - 1;
    while (lo < hi) { const m = (lo + hi + 1) >> 1; if (tops[m] <= c) lo = m; else hi = m - 1; }
    return lo;
  }
  function clampView() {
    const span = W - HEAD();
    pps = clamp(pps, span / (songEnd * 4), 4000);
    x0 = clamp(x0, -span / pps * 0.5, songEnd);
    y0 = clamp(y0, 0, Math.max(0, tops[tops.length - 1] - (H - TOP) + 8));
  }
  function fit() { x0 = 0; pps = (W - HEAD()) / (songEnd * 1.02); y0 = 0; clampView(); dirty = true; }
  function resize() {
    const r = wrap.getBoundingClientRect(), dpr = window.devicePixelRatio || 1;
    if (r.width < 10 || r.height < 10) return;
    const was = W - HEAD();
    W = r.width; H = r.height;
    for (const c of [cv, off]) { c.width = Math.round(W * dpr); c.height = Math.round(H * dpr); }
    cv.style.width = W + 'px'; cv.style.height = H + 'px';
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0); octx.setTransform(dpr, 0, 0, dpr, 0, 0);
    if (was > 0) pps *= (W - HEAD()) / was; // (the same stretch of song stays in view)
    clampView();
    dirty = true;
    draw();
  }
  new ResizeObserver(() => { if (onSong) resize(); }).observe(wrap);
  new MutationObserver(() => { dirty = true; draw(); drawStrip(); }).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => { dirty = true; draw(); drawStrip(); });

  // ---- time and bars -----------------------------------------------------------------------------------------------------------------
  function barAt(t) { // the bar (0-based) holding t, by binary search
    const b = arr(head && head.bars);
    let lo = 0, hi = b.length - 1;
    if (!b.length || t < b[0]) return -1;
    while (lo < hi) { const m = (lo + hi + 1) >> 1; if (b[m] <= t) lo = m; else hi = m - 1; }
    return lo;
  }
  function sigAt(bar) { let s = [0, 4, 4]; for (const x of arr(head && head.sigs)) { if (x[0] <= bar) s = x; else break; } return s; }
  function barLen(i) { const b = head.bars; return i + 1 < b.length ? b[i + 1] - b[i] : (i > 0 ? b[i] - b[i - 1] : 2); }
  function mmss(t) { const neg = t < 0; t = Math.abs(t); const m = Math.floor(t / 60), s = t - m * 60; return (neg ? '-' : '') + m + ':' + (s < 10 ? '0' : '') + s.toFixed(1); }
  // The ruler's format, as the project's (the topic's rf: lib/dawview.lua ruler_mode): time (0 m:ss, 3 seconds, 4 samples at the topic's sr,
  // 5 h:m:s:f and 8 absolute frames at its fps, each from the project's start time `to`, as REAPER writes them), bars.beats (2), or both (1, or
  // not said). rt-ui7, rt-c5
  const timeRuler = () => !!head && [0, 3, 4, 5, 8].includes(head.rf);
  const pad2 = (n) => (n < 10 ? '0' : '') + n;
  function tfmt(t, short) { // (short: a ruler label)
    const rf = head ? head.rf : 0, v = t + ((head && head.to) || 0), fps = (head && head.fps) || 30;
    if (rf === 3) return short ? String(+v.toFixed(3)) : v.toFixed(3);
    if (rf === 4) return String(Math.round(v * ((head && head.sr) || 48000)));
    if (rf === 8) return String(Math.floor(v * fps + 1e-6));
    if (rf === 5) {
      const a = Math.abs(v), s = Math.floor(a + 1e-9), f = Math.floor((a - s) * fps + 1e-6);
      return (v < 0 ? '-' : '') + Math.floor(s / 3600) + ':' + pad2(Math.floor(s / 60) % 60) + ':' + pad2(s % 60) + ':' + pad2(f);
    }
    const m = mmss(v);
    return short ? m.replace(/\.0$/, '') : m;
  }
  function where(t) {
    const i = head ? barAt(t) : -1;
    if (i < 0 || timeRuler()) return tfmt(Math.max(0, t));
    const num = sigAt(i)[1], bb = (i + 1) + '.' + (Math.floor((t - head.bars[i]) / (barLen(i) / num)) + 1);
    return head.rf === 2 ? bb : bb + '  ' + tfmt(t);
  }
  function playPos() {
    if (!cur || !cur.play) return null;
    const p = cur.play;
    return p.on ? p.pos + (performance.now() - curAt) / 1000 * (p.rate || 1) : null;
  }

  // ---- colours -----------------------------------------------------------------------------------------------------------------------
  let C = {};
  function colours() {
    const cs = getComputedStyle(document.documentElement), v = (n) => cs.getPropertyValue(n).trim();
    C = { bg: v('--bg'), panel: v('--panel'), text: v('--text'), dim: v('--dim'), line: v('--line'), accent: v('--accent'), rec: v('--rec'), play: v('--play') };
  }
  function personCol(name, given) {
    if (given) return given;
    let h = 0;
    for (const ch of String(name)) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
    return 'hsl(' + (h % 360) + ',65%,55%)';
  }

  // ---- drawing: the song in an offscreen layer (only when it or the view changes), cursors on top every frame ---------------------
  function drawSong(g) {
    colours();
    const head_w = HEAD();
    g.fillStyle = C.bg; g.fillRect(0, 0, W, H);
    if (!head) return;
    layout();
    const t0 = x0, t1 = x0 + (W - head_w) / pps;
    // lanes
    const first = clamp(trackAt(TOP), 0, head.tracks.length - 1), last = Math.min(head.tracks.length - 1, trackAt(H));
    for (let i = first; i <= last; i++) {
      if (i % 2) { g.fillStyle = C.panel; g.globalAlpha = 0.5; g.fillRect(head_w, laneY(i), W - head_w, laneH(i)); g.globalAlpha = 1; }
    }
    // bars, beats and the grid
    const bars = arr(head.bars);
    let from = Math.max(0, barAt(t0)), labelEvery = 1;
    const bl = bars.length > 1 ? barLen(from) * pps : 100;
    while (bl * labelEvery < 34) labelEvery *= 2;
    g.font = '11px system-ui, sans-serif';
    for (let i = from; i < bars.length && bars[i] <= t1; i++) {
      const x = xOf(bars[i]), len = barLen(i), s = sigAt(i), num = s[1], den = s[2];
      g.fillStyle = C.line; g.fillRect(Math.round(x), TOP, 1, H - TOP);
      const beat = len / num;
      if (beat * pps >= 10) {
        g.globalAlpha = 0.45;
        for (let k = 1; k < num; k++) g.fillRect(Math.round(x + k * beat * pps), TOP, 1, H - TOP);
        const qn = num * 4 / den, per = head.grid > 0 ? qn / (head.grid * 4) : 0, step = per > 0 ? len / per : 0;
        if (step > 0 && step * pps >= 8 && Math.abs(per - num) > 1e-6) {
          g.globalAlpha = 0.2;
          for (let k = 1; k < per; k++) g.fillRect(Math.round(x + k * step * pps), TOP, 1, H - TOP);
        }
        g.globalAlpha = 1;
      }
      if (i % labelEvery === 0) { g.fillStyle = C.dim; g.fillText(String(i + 1), x + 3, 12); }
    }
    // items (one being dragged or just sent is drawn where it's going, by edItems)
    for (let i = first; i <= last; i++) {
      const tr = head.tracks[i] || {};
      arr(lanes[i]).forEach((it, j) => { if (!(ovr && ovr.lane === i && ovr.idx === j)) { const [y, h] = itemBox(i, it); drawItem(g, it, tr, y, h, it.p, it.p + it.l); } });
    }
    edItems(g, first, last);
    if (X.drawAuto) for (let i = first; i <= last; i++) if (X.extra(i)) X.drawAuto(g, i, laneY(i) + laneH(i), 'body');
    if (histOn && hist) drawHistory(g);
    // track names over the left edge
    g.fillStyle = C.panel; g.fillRect(0, TOP, head_w, H - TOP);
    g.fillStyle = C.line; g.fillRect(head_w - 1, TOP, 1, H - TOP);
    g.font = (narrow() ? '11px' : '12px') + ' system-ui, sans-serif';
    for (let i = first; i <= last; i++) {
      const tr = head.tracks[i] || {}, y = laneY(i), lh = laneH(i);
      g.fillStyle = tr.c || C.line; g.fillRect(0, y + 1, 4, lh - 2);
      const ind = 6 + Math.min(tr.d || 0, 6) * (narrow() ? 4 : 8);
      g.fillStyle = tr.m ? C.dim : C.text;
      g.save(); g.beginPath(); g.rect(ind, y, head_w - ind - (narrow() ? 14 : 30), lh); g.clip();
      g.fillText((tr.f ? '▾ ' : '') + (tr.n || 'Track ' + (i + 1)), ind, y + lh / 2 + 4); g.restore();
      let bx = head_w - 4;
      if (tr.s) { bx -= 12; g.fillStyle = '#e8c547'; g.fillText('S', bx, y + lh / 2 + 4); }
      if (tr.m) { bx -= 12; g.fillStyle = C.rec; g.fillText('M', bx, y + lh / 2 + 4); }
      // (it has envelopes: a tap on its name opens its automation lanes under it, autolanes.js)
      if (tr.e) { bx -= 12; g.fillStyle = X.isOpen && X.isOpen(i) ? C.accent : C.dim; g.fillText('A', bx, y + lh / 2 + 4); }
      g.fillStyle = C.line; g.fillRect(0, y + lh - 1, head_w, 1);
      if (X.drawAuto && X.extra(i)) X.drawAuto(g, i, y + lh, 'head');
    }
    // the ruler, markers and regions on top
    g.fillStyle = C.panel; g.fillRect(0, 0, W, TOP);
    g.fillStyle = C.line; g.fillRect(0, TOP - 1, W, 1);
    g.font = '11px system-ui, sans-serif';
    const tick = (x, label) => { if (x >= head_w) { g.fillStyle = C.dim; g.fillText(label, x + 3, 12); g.fillRect(Math.round(x), 0, 1, 16); } };
    if (timeRuler()) { // (in the ruler's own time format, as REAPER's: a label every 1 to 600 s, 50 px apart at least, 80 for the long ones)
      const gap = head.rf === 4 || head.rf === 5 ? 80 : 50, st = [1, 2, 5, 10, 15, 30, 60, 120, 300, 600].find((v) => v * pps >= gap) || 600;
      for (let v = Math.max(0, Math.floor(t0 / st) * st); v <= t1; v += st) tick(xOf(v), tfmt(v, true));
    } else for (let i = from; i < bars.length && bars[i] <= t1; i++) if (i % labelEvery === 0) tick(xOf(bars[i]), String(i + 1));
    for (const m0 of arr(head.markers)) {
      const m = edMarker(m0), x = xOf(m.p);
      if (m.e != null) {
        const xz = xOf(m.e);
        if (xz < head_w || x > W) continue;
        g.globalAlpha = 0.45; g.fillStyle = m.c || C.accent; g.fillRect(Math.max(head_w, x), 17, Math.min(W, xz) - Math.max(head_w, x), 15); g.globalAlpha = 1;
        if (m.n) { g.fillStyle = C.text; g.save(); g.beginPath(); g.rect(Math.max(head_w, x), 17, Math.max(0, Math.min(W, xz) - Math.max(head_w, x) - 2), 15); g.clip(); g.fillText(m.n, Math.max(head_w, x) + 3, 29); g.restore(); }
      } else if (x >= head_w && x <= W) {
        g.fillStyle = m.c || C.rec; g.fillRect(Math.round(x), 17, 2, 15);
        if (m.n) { g.fillStyle = C.text; g.fillText(m.n, x + 4, 29); }
      }
    }
    edMarkSel(g);
    g.fillStyle = C.panel; g.fillRect(0, 0, head_w, TOP);
    g.fillStyle = C.dim; g.fillText(head.tracks.length + ' tracks', 6, 12);
  }
  // One item: a, z the box's span (a trim being dragged keeps the content where it is in time, cut to the new edges).
  function drawItem(g, it, tr, y, h, a, z) {
    const head_w = HEAD(), t0 = x0, t1 = x0 + (W - head_w) / pps;
    if (a > t1 || z < t0) return;
    const xa = Math.max(head_w, xOf(a)), xz = Math.min(W, xOf(z));
    if (xz - xa < 0.5) return;
    const col = it.c || tr.c || C.dim, cut = a !== it.p || z !== it.p + it.l, dim = it.m || tr.m || it.lo; // (lo: a fixed lane that doesn't play. rt-c5)
    g.globalAlpha = dim ? 0.15 : 0.35; g.fillStyle = col; g.fillRect(xa, y, xz - xa, h);
    g.globalAlpha = dim ? 0.35 : 0.9; g.strokeStyle = col; g.strokeRect(xa + 0.5, y + 0.5, xz - xa - 1, h - 1);
    g.fillStyle = C.text; g.globalAlpha = dim ? 0.3 : 0.75;
    if (cut) { g.save(); g.beginPath(); g.rect(xa, y, xz - xa, h); g.clip(); }
    const tk = takeRows(it, h);
    if (tk) drawTakes(g, it, tk, col, y, h, xa, xz, dim);
    else {
      // (a video or picture item: its frames under a fainter waveform. video.js, rt-video2)
      if (it.v && window.ssVideo && window.ssVideo.draw(g, it, xOf(it.p), y, it.l * pps, h, xa, xz)) { g.fillStyle = C.text; g.globalAlpha *= 0.5; }
      if (it.x) drawNotes(g, it, y, h);
      else if (it.k) drawPeaks(g, it, y, h, xa, xz);
    }
    if (cut) g.restore();
    drawFades(g, it, y, h, a, z, xa, xz);
    if (!tk && it.n && xz - xa > 44 && h > 18) { g.globalAlpha = 0.8; g.save(); g.beginPath(); g.rect(xa, y, xz - xa - 2, h); g.clip(); g.fillText(it.n, xa + 3, y + 11); g.restore(); }
    g.globalAlpha = 1;
  }
  // Take lanes (rt-c5): while REAPER shows all takes in lanes (the topic's tl) an item with more than one take shows each in its own row, the
  // active one (ta) bright, as REAPER does "when room": rows of 10 px at least, else the active take alone.
  function takeRows(it, h) { const tk = arr(it.tk); return head && head.tl && tk.length > 1 && h / tk.length >= 10 ? tk : null; }
  function drawTakes(g, it, tk, col, y, h, xa, xz, dim) {
    const rh = h / tk.length, base = dim ? 0.3 : 0.75;
    tk.forEach((t, k) => {
      const ry = y + k * rh, on = k === (it.ta || 0), one = Object.assign({}, it, { k: t.k, x: t.x, nt: t.nt });
      if (on) { g.globalAlpha = 0.2; g.fillStyle = t.c || col; g.fillRect(xa, ry, xz - xa, rh); }
      if (k) { g.globalAlpha = 0.6; g.fillStyle = col; g.fillRect(xa, Math.round(ry), xz - xa, 1); }
      g.fillStyle = C.text; g.globalAlpha = base * (on ? 1 : 0.45);
      if (t.x) drawNotes(g, one, ry, rh); else if (t.k) drawPeaks(g, one, ry, rh, xa, xz);
      if (t.n && xz - xa > 44 && rh >= 13) { g.globalAlpha = on ? 0.85 : 0.5; g.save(); g.beginPath(); g.rect(xa, ry, xz - xa - 2, rh); g.clip(); g.fillText(t.n, xa + 3, ry + Math.min(11, rh - 2)); g.restore(); }
    });
  }
  // REAPER's fade shapes 0..6 (C_FADEINSHAPE / C_FADEOUTSHAPE: linear, fast start, fast end, both steep, slow start and end, steep) as a fade-in's
  // gain at u, 0..1 along it; a fade-out is its mirror. Close to REAPER's curves, not sample-exact; the curvature (D_FADEINDIR) isn't drawn. rt-c5
  function fadeGain(shape, u) {
    u = clamp(u, 0, 1);
    switch (shape) {
      case 1: return 1 - (1 - u) * (1 - u);
      case 2: return u * u;
      case 3: return 1 - Math.pow(1 - u, 4);
      case 4: return Math.pow(u, 4);
      case 5: return (1 - Math.cos(Math.PI * u)) / 2;
      case 6: return u < 0.5 ? 4 * u * u * u : 1 - 4 * Math.pow(1 - u, 3);
      default: return u;
    }
  }
  // An item's own fades (it.fi, it.fo seconds, shapes it.fis, it.fos: each drawn in its shape, fadeGain, rt-c5): the part they take away dimmed,
  // the curve along each, and for the selected item a handle at each end to drag. rt-p14
  function drawFades(g, it, y, h, a, z, xa, xz) {
    const fi = it.fi || 0, fo = it.fo || 0;
    if (!fi && !fo && !(selI && selItem() === it)) return;
    g.save(); g.beginPath(); g.rect(xa, y, xz - xa, h); g.clip();
    g.fillStyle = C.bg; g.strokeStyle = C.text;
    for (const side of [0, 1]) {
      const len = side ? fo : fi;
      if (!len) continue;
      const xs = side ? xOf(z - len) : xOf(a), xe = side ? xOf(z) : xOf(a + len), shape = (side ? it.fos : it.fis) || 0;
      const n = clamp(Math.ceil((xe - xs) / 3), 2, 64), pts = [];
      for (let k = 0; k <= n; k++) { const u = k / n; pts.push([xs + (xe - xs) * u, y + h - h * fadeGain(shape, side ? 1 - u : u)]); }
      g.globalAlpha = 0.55; g.beginPath(); g.moveTo(xs, y); for (const [px, py] of pts) g.lineTo(px, py); g.lineTo(xe, y); g.closePath(); g.fill();
      g.globalAlpha = 0.8; g.beginPath(); pts.forEach(([px, py], k) => (k ? g.lineTo(px, py) : g.moveTo(px, py))); g.stroke();
    }
    g.restore();
    if (selI && selItem() === it) { // (the handles: top corners, or where each fade ends)
      g.fillStyle = C.accent; g.globalAlpha = 1;
      for (const hx of [xOf(a + fi), xOf(z - fo)]) if (hx >= HEAD() && hx <= W) g.fillRect(hx - 3, y, 7, 7);
    }
    g.globalAlpha = 1;
  }
  function drawPeaks(g, it, y, h, xa, xz) {
    const k = it.k, n = k.length, colW = it.l * pps / n, mid = y + h / 2;
    const stride = Math.max(1, Math.floor(1 / colW)); // (columns under a pixel wide: the loudest of each pixel's)
    for (let i = Math.max(0, Math.floor((xa - xOf(it.p)) / colW)); i < n; i += stride) {
      const x = xOf(it.p) + i * colW;
      if (x > xz) break;
      let v = 0;
      for (let j = i; j < i + stride && j < n; j++) v = Math.max(v, PEAK[k[j]] || 0);
      const a = v * (h / 2 - 2);
      if (a >= 0.5) g.fillRect(x, mid - a, Math.max(1, colW * stride - (colW > 3 ? 1 : 0)), a * 2);
    }
  }
  function drawNotes(g, it, y, h) {
    const nt = arr(it.nt);
    if (!nt.length) return;
    let lo = 127, hi = 0;
    for (let i = 2; i < nt.length; i += 3) { lo = Math.min(lo, nt[i]); hi = Math.max(hi, nt[i]); }
    const span = Math.max(12, hi - lo + 1), nh = Math.max(1, Math.min(4, (h - 4) / span)), base = y + h - 2 - (h - 4 - span * nh) / 2;
    for (let i = 0; i + 2 < nt.length; i += 3) {
      const x = xOf(it.p + nt[i] / 1000);
      if (x > W) break;
      g.fillRect(Math.max(HEAD(), x), base - (nt[i + 2] - lo + 1) * nh, Math.max(1, nt[i + 1] / 1000 * pps), nh);
    }
  }
  function draw() {
    if (!onSong) return;
    if (dirty) { drawSong(octx); dirty = false; }
    ctx.clearRect(0, 0, W, H);
    ctx.drawImage(off, 0, 0, W, H);
    if (X.over) X.over(); // (the drawing layer over it, on its own canvas: draw.js, rt-draw)
    // (otherwise who's editing what right now: "Bo is editing this", lib/follow.lua)
    if (!sayUntil) msg.textContent = !engine ? 'Live sync isn’t running, so the project can’t be shown.' : !head ? 'Waiting for the project…'
      : arr(cur && cur.people).filter((p) => p.ed).map((p) => p.user + ' is editing ' + p.ed).join(' · ');
    if (!head || !cur) return;
    const head_w = HEAD();
    // everyone's edit cursor in their colour, then the play cursor
    ctx.font = '11px system-ui, sans-serif';
    const marks = [];
    for (const p of arr(cur.people)) if (p.cur != null) marks.push([p.cur, personCol(p.user, p.col), p.user]);
    for (const [t, col, who] of marks) {
      const x = xOf(t);
      if (x < head_w || x > W) continue;
      ctx.fillStyle = col; ctx.globalAlpha = 0.9; ctx.fillRect(Math.round(x), TOP, 1, H - TOP);
      ctx.globalAlpha = 1; ctx.fillRect(Math.round(x) - 3, 0, 7, 4);
      const tw = ctx.measureText(who).width; // (a pill, so it reads over a region's name)
      ctx.fillStyle = C.panel; ctx.fillRect(x + 2, TOP - 13, tw + 4, 12);
      ctx.fillStyle = col; ctx.fillText(who, x + 4, TOP - 3);
    }
    // this REAPER's own edit cursor as REAPER draws it: a thin line through the ruler and the tracks with a small flag at the top, unnamed. rt-c5
    if (cur.me && cur.me.cur != null) {
      const x = Math.round(xOf(cur.me.cur));
      if (x >= head_w && x <= W) {
        ctx.fillStyle = C.text; ctx.globalAlpha = 0.9; ctx.fillRect(x, 0, 1, H); ctx.globalAlpha = 1;
        ctx.beginPath(); ctx.moveTo(x - 5, 0); ctx.lineTo(x + 6, 0); ctx.lineTo(x + 0.5, 7); ctx.closePath(); ctx.fill();
      }
    }
    const pp = playPos();
    if (pp != null) {
      const x = xOf(pp);
      if (x >= head_w && x <= W) { ctx.fillStyle = cur.play.rec ? C.rec : C.play; ctx.fillRect(Math.round(x) - 1, 0, 2, H); }
      if (follow === 'play' && (x > W - 20 || x < head_w)) { x0 = pp - (W - head_w) * 0.05 / pps; clampView(); dirty = true; }
      bar();
      requestAnimationFrame(draw);
    }
  }

  // ---- history on the same timeline: dots on their tracks at their positions, notes, the life strip and the versions ----------------
  let pick = -1; // the chosen version (index in hist.versions)
  function inPick(t) {
    if (pick < 0 || !hist) return true;
    const v = hist.versions, a = pick > 0 ? v[pick - 1].t : -Infinity;
    return t > a && t <= v[pick].t;
  }
  function userCol(u) { return personCol(hist.users[u], hist.cols[u]); }
  function drawHistory(g) {
    const head_w = HEAD();
    for (const d of arr(hist.dots)) {
      const [t, lane, u, , pos] = d, chosen = inPick(t);
      const x = pos === false ? head_w + 5 : xOf(pos), y = lane < 0 ? 24 : laneY(lane) + laneH(lane) / 2;
      if (x < head_w || x > W || y < (lane < 0 ? 0 : TOP) || y > H) continue;
      g.globalAlpha = chosen ? 0.95 : 0.15; g.fillStyle = userCol(u);
      g.beginPath(); g.arc(x, y, chosen && pick >= 0 ? 4 : 3, 0, Math.PI * 2); g.fill();
    }
    g.globalAlpha = 1;
    for (const n of arr(hist.notes)) {
      if (n.pos == null) continue;
      const x = xOf(n.pos), y = n.lane == null ? 24 : laneY(n.lane) + 4;
      if (x < head_w || x > W) continue;
      g.fillStyle = userCol(n.u); g.fillRect(x - 5, y - 5, 10, 8); g.beginPath(); g.moveTo(x - 2, y + 3); g.lineTo(x, y + 6); g.lineTo(x + 2, y + 3); g.fill();
    }
  }
  function drawStrip() {
    if (!hist || histBox.hidden) return;
    const r = strip.getBoundingClientRect(), dpr = window.devicePixelRatio || 1, w = r.width, h = 36;
    strip.width = Math.round(w * dpr); strip.height = Math.round(h * dpr);
    const g = strip.getContext('2d');
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    colours();
    g.fillStyle = C.panel; g.fillRect(0, 0, w, h);
    const ts = arr(hist.dots).map((d) => d[0]).concat(arr(hist.versions).map((v) => v.t));
    if (!ts.length) return;
    const a = Math.min(...ts), z = Math.max(...ts, a + 60), X = (t) => 8 + (t - a) / (z - a) * (w - 16);
    strip._x = X;
    if (pick >= 0) {
      const v = hist.versions;
      g.fillStyle = C.accent; g.globalAlpha = 0.18;
      const xa = pick > 0 ? X(v[pick - 1].t) : 0;
      g.fillRect(xa, 0, X(v[pick].t) - xa, h); g.globalAlpha = 1;
    }
    for (const d of arr(hist.dots)) { g.fillStyle = userCol(d[2]); g.fillRect(Math.round(X(d[0])), 14, 1, 14); }
    arr(hist.versions).forEach((v, i) => {
      const x = X(v.t);
      g.fillStyle = i === pick ? C.accent : C.text; g.fillRect(Math.round(x), 2, 2, h - 4);
      g.beginPath(); g.moveTo(x + 1, 2); g.lineTo(x + 7, 6); g.lineTo(x + 1, 10); g.fill();
    });
  }
  strip.addEventListener('click', (e) => {
    if (!hist || !strip._x) return;
    const x = e.clientX - strip.getBoundingClientRect().left;
    let best = -1, bd = 14;
    arr(hist.versions).forEach((v, i) => { const d = Math.abs(strip._x(v.t) - x); if (d < bd) { bd = d; best = i; } });
    choose(best);
  });
  const when = (t) => new Date(t * 1000).toLocaleString([], { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });
  function histPanel() {
    if (!hist) return;
    if (pick >= arr(hist.versions).length) pick = -1;
    const lg = q('.dlegend');
    lg.replaceChildren();
    arr(hist.users).forEach((name, u) => { const s = mk('span', 'who', name); s.style.setProperty('--c', userCol(u)); lg.append(s); });
    vlist.replaceChildren();
    const vs = arr(hist.versions);
    for (let i = vs.length - 1; i >= 0; i--) {
      const v = vs[i], li = mk('li'), b = mk('button', i === pick ? 'on' : '');
      b.type = 'button';
      b.append(mk('span', 'vl', v.label + (v.keep ? ' (kept)' : '')), mk('span', 'dim', ' ' + (v.by ? v.by + ', ' : '') + when(v.t)));
      b.addEventListener('click', () => choose(i === pick ? -1 : i));
      li.append(b);
      vlist.append(li);
    }
    if (!vs.length) vlist.append(mk('li', 'dim', 'No saved versions yet. Every handover saves one.'));
    details();
    drawStrip();
  }
  function choose(i) { pick = i; histPanel(); dirty = true; draw(); }
  function details() {
    detail.replaceChildren();
    if (pick < 0 || !hist) { detail.append(mk('p', 'dim', 'Pick a saved version to see what changed since the one before it.')); return; }
    const v = hist.versions[pick], prev = pick > 0 ? hist.versions[pick - 1] : null;
    const ds = arr(hist.dots).filter((d) => inPick(d[0]));
    detail.append(mk('h3', '', v.label), mk('p', 'dim', (prev ? 'Since “' + prev.label + '” (' + when(prev.t) + ')' : 'Everything before it') + ': ' +
      ds.length + ' change' + (ds.length === 1 ? '' : 's') + (v.behind ? '. Saved while catching up: it restores by time.' : '')));
    const by = {};
    for (const d of ds) { const k = hist.users[d[2]] + ' on ' + (d[1] >= 0 && head && head.tracks[d[1]] ? head.tracks[d[1]].n || 'a track' : 'the project'); by[k] = (by[k] || 0) + 1; }
    const ul = mk('ul', 'dsum');
    Object.keys(by).sort((a, z) => by[z] - by[a]).slice(0, 12).forEach((k) => ul.append(mk('li', '', by[k] + ' × ' + k)));
    detail.append(ul);
    const lines = mk('ol', 'dlines');
    ds.slice(-30).reverse().forEach((d) => lines.append(mk('li', '', words(d))));
    if (ds.length) detail.append(lines);
    const b = mk('button', 'drestore', 'Restore this…');
    b.type = 'button';
    b.title = 'Opens this version under History > Versions: it asks there before anything changes';
    b.addEventListener('click', () => act({ restore: v.f }).then(() => say('Opened under History > Versions: confirm there.'))
      .catch(() => say('Couldn’t reach Live sync.')));
    detail.append(b);
  }
  function words(d) {
    const [t, lane, u, k, pos] = d;
    const on = lane >= 0 && head && head.tracks[lane] ? ' on ' + (head.tracks[lane].n || 'a track') : '';
    return hist.users[u] + ' ' + (KIND[k] || 'changed something') + on + (pos !== false ? ' at ' + where(pos) : '') + ' · ' + when(t);
  }
  histBtn.addEventListener('click', () => {
    histOn = !histOn;
    histBtn.setAttribute('aria-pressed', String(histOn));
    histBox.hidden = !histOn;
    want();
    if (histOn) histPanel();
    resize();
  });

  // ---- the bar: play/stop together, where, follow ----------------------------------------------------------------------------------
  const playB = q('.dplay'), stopB = q('.dstop'), timeEl = q('.dtime');
  let sayUntil = 0;
  function say(t) { msg.textContent = t; sayUntil = performance.now() + 5000; }
  function bar() {
    const may = !!(head && head.may), ok = engine && !!head;
    playB.disabled = stopB.disabled = !(ok && may);
    const why = !ok ? 'Live sync isn’t running' : may ? '' : 'Only the driver starts and stops in this room';
    playB.title = why || 'Play together: everyone starts from your edit cursor, after a bar’s count-in';
    stopB.title = why || 'Stop together';
    const pp = playPos();
    timeEl.textContent = head ? where(pp != null ? pp : cur && cur.me ? cur.me.cur || 0 : 0) : '';
    timeEl.classList.toggle('rec', !!(cur && cur.play && cur.play.rec));
  }
  playB.addEventListener('click', () => act({ play: 'start', skip: q('.dskip input').checked }).then(() => say('Play together sent: everyone starts in a few seconds.')).catch(() => say('Couldn’t reach Live sync.')));
  stopB.addEventListener('click', () => act({ play: 'stop' }).then(() => say('Stop together sent.')).catch(() => say('Couldn’t reach Live sync.')));
  q('.dfit').addEventListener('click', () => { setFollow('off'); fit(); draw(); });
  function followList() {
    const want = ['off', 'play', 'me'].concat(arr(cur && cur.people).map((p) => p.user));
    const have = Array.from(sel.options).map((o) => o.value);
    if (want.join('\n') === have.join('\n')) return;
    sel.replaceChildren();
    for (const v of want) {
      const o = mk('option', '', v === 'off' ? 'Nobody' : v === 'play' ? 'Play cursor' : v === 'me' ? 'This REAPER' : 'Watch ' + v); // (P7's wording)
      o.value = v;
      sel.append(o);
    }
    sel.value = want.includes(follow) ? follow : 'off';
  }
  function watched() { return follow === 'off' || follow === 'play' || follow === 'me' ? '' : follow; }
  function setFollow(v) { const was = watched(); follow = v; if (sel.value !== v) sel.value = v; if (watched() !== was) want(); followView(); }
  sel.addEventListener('change', () => setFollow(sel.value));
  function followView() {
    if (!cur || follow === 'off' || follow === 'play') return;
    const p = follow === 'me' ? cur.me : arr(cur.people).find((x) => x.user === follow);
    const v = p && p.view;
    if (!v || !(v[1] > v[0])) { if (p && !v) say('Watching ' + follow + ': their view arrives once their StudioSync sends it.'); return; }
    x0 = v[0]; pps = (W - HEAD()) / (v[1] - v[0]);
    if (p.top != null && p.top >= 0 && p.top < tops.length) y0 = tops[p.top]; // (the track at the top of their arrange view at the top here too)
    clampView(); dirty = true;
  }

  // ---- pan and zoom: drag, two-finger pinch, wheel (Ctrl/pinch zooms, Shift scrolls sideways), double-click fits -----------------------
  const pts = new Map();
  let pinch = null, tapAt = 0, moved = false;
  function zoomAt(px, f) {
    const t = x0 + (px - HEAD()) / pps;
    pps *= f; clampView();
    x0 = t - (px - HEAD()) / pps; clampView();
    dirty = true;
  }
  function manual() { if (follow !== 'off' && follow !== 'play') setFollow('off'); }
  cv.addEventListener('pointerdown', (e) => {
    cv.setPointerCapture(e.pointerId);
    pts.set(e.pointerId, { x: e.offsetX, y: e.offsetY, x0: e.offsetX, y0: e.offsetY });
    moved = false;
    if (pts.size === 2) { const [a, b] = [...pts.values()]; pinch = { d: Math.hypot(a.x - b.x, a.y - b.y), mx: (a.x + b.x) / 2 }; }
    edDown(e);
  });
  cv.addEventListener('pointermove', (e) => {
    const p = pts.get(e.pointerId);
    if (!p) { edHover(e); hover(e); return; }
    const dx = e.offsetX - p.x, dy = e.offsetY - p.y;
    p.x = e.offsetX; p.y = e.offsetY;
    if (Math.hypot(p.x - p.x0, p.y - p.y0) > 6) moved = true;
    if (edMove(e)) return; // (a drag that edits an item or marker, not a pan)
    if (pts.size === 1 && moved) { x0 -= dx / pps; y0 -= dy; manual(); clampView(); dirty = true; draw(); }
    else if (pts.size === 2 && pinch) {
      const [a, b] = [...pts.values()], d = Math.hypot(a.x - b.x, a.y - b.y), mx = (a.x + b.x) / 2;
      if (pinch.d > 10) zoomAt(mx, d / pinch.d);
      x0 -= (mx - pinch.mx) / pps; clampView();
      pinch = { d, mx }; manual(); dirty = true; draw();
    }
  });
  const up = (e) => {
    const was = pts.get(e.pointerId);
    pts.delete(e.pointerId);
    if (pts.size < 2) pinch = null;
    if (edUp(e, was)) return;
    if (was && !moved && pts.size === 0) {
      const now = performance.now();
      // a double tap: a point in an automation lane, a MIDI item's piano roll (stage 3), else the whole project; on a track's name, nothing
      if (now - tapAt < 300) {
        const h = itemAt(e.offsetX, e.offsetY, e.pointerType !== 'mouse');
        if (e.offsetX < HEAD()) { /* (its taps open and close its automation) */ }
        else if (editing && X.autoAdd && X.autoAdd(e.offsetX, e.offsetY)) { /* (a point added) */ }
        else if (h && h.it.x && X.openMidi) X.openMidi(h);
        else { setFollow('off'); fit(); draw(); }
      } else hover(e, true);
      tapAt = now;
    }
  };
  cv.addEventListener('pointerup', up);
  cv.addEventListener('pointercancel', up);
  cv.addEventListener('wheel', (e) => {
    e.preventDefault();
    const k = e.deltaMode === 1 ? 16 : e.deltaMode === 2 ? H : 1;
    if (e.ctrlKey || e.metaKey) zoomAt(e.offsetX, Math.exp(-e.deltaY * k * 0.0025));
    else if (e.shiftKey) x0 += e.deltaY * k / pps;
    else { x0 += e.deltaX * k / pps; y0 += e.deltaY * k; }
    manual(); clampView(); dirty = true; draw();
  }, { passive: false });
  cv.addEventListener('pointerleave', () => { if (!pts.size) tip.hidden = true; });

  // a history dot or note under the pointer (hover with a mouse, a tap on a phone): who, what, when
  function hover(e, tap) {
    if (!histOn || !hist || !head) { tip.hidden = true; return; }
    const x = e.offsetX, y = e.offsetY;
    let best = null, bd = tap ? 14 : 8;
    for (const n of arr(hist.notes)) {
      if (n.pos == null) continue;
      const nx = xOf(n.pos), ny = n.lane == null ? 24 : laneY(n.lane) + 4, d = Math.hypot(nx - x, ny - y);
      if (d < bd) { bd = d; best = hist.users[n.u] + (n.client ? ' (from ' + n.client + ')' : '') + ' · ' + when(n.t) + '\n' + n.text; }
    }
    for (const dd of arr(hist.dots)) {
      if (!inPick(dd[0])) continue;
      const dx = dd[4] === false ? HEAD() + 5 : xOf(dd[4]), dy = dd[1] < 0 ? 24 : laneY(dd[1]) + laneH(dd[1]) / 2, d = Math.hypot(dx - x, dy - y);
      if (d < bd) { bd = d; best = words(dd); }
    }
    if (!best) { tip.hidden = true; return; }
    tip.textContent = best;
    tip.hidden = false;
    tip.style.left = Math.min(x + 12, W - 220) + 'px';
    tip.style.top = Math.min(y + 12, H - 60) + 'px';
  }

  // ---- stage 2: item and marker edits ---------------------------------------------------------------------------------------------------
  // Click (or tap) an item or marker to select it; drag it to move it, an item's edge to trim it (snapping to the grid when REAPER snaps);
  // the edit row splits at the cursor, mutes and colours it, and adds or renames markers and regions. On a phone a drag moves only what's
  // already selected (anything else pans), and a long press opens a small menu; right-click opens it with a mouse. Every edit goes to Live
  // sync as an action (lib/dawedit.lua), which checks it as REAPER's own edits are and applies it there; the normal sync sends it on. Until
  // the change comes back the item is drawn where it's going; a refusal snaps it back with the reason (the dawedit topic).
  let selI = null;   // the selected item: { lane, idx, p, l } as last drawn (idx -1: found again by p and l when its chunk comes)
  let selM = null;  // the selected marker or region: { i, r, p }
  let grab = null;  // a drag that edits: { kind: 'item', h, t0, y } or { kind: 'marker', m, t0 }
  let ovr = null;   // an item drawn where it's going: { lane, idx, it, a, z, shift, tolane, to }
  let ovrM = null;  // a marker drawn where it's going: { i, r, to }
  let pend = null;  // the edit sent and not yet back: { id, keys (topics that bring it back), until, sel, selM (to go back to on a refusal) }
  let lp = null, lpFired = false, seq = 0;
  const ebar = mk('div', 'dedit'), esel = mk('span', 'esel dim');
  const eb = (text, title) => { const b = mk('button', '', text); b.type = 'button'; b.title = title; return b; };
  const bSplit = eb('Split', 'Split the selected item at the edit cursor (the play cursor while playing), as REAPER’s S');
  const bMute = eb('Mute', 'Mute or unmute the selected item');
  const colIn = mk('input', 'ecol');
  colIn.type = 'color'; colIn.title = 'The selected item’s colour'; colIn.setAttribute('aria-label', 'Item colour');
  const bNoCol = eb('No colour', 'The selected item takes its track’s colour again');
  const bAddM = eb('+ Marker', 'A marker at the edit cursor (the play cursor while playing), as REAPER’s M');
  const bAddR = eb('+ Region', 'A region over the selected item, or a bar from the edit cursor');
  const bName = eb('Rename', 'Rename the selected marker or region');
  const shapeSel = (side) => {
    const s = mk('select', 'eshape');
    s.title = 'The selected item’s fade ' + side + ' shape (REAPER’s types 1 to 7; drag the square at the item’s top corner for its length)';
    s.setAttribute('aria-label', 'Fade ' + side + ' shape');
    for (let i = 0; i < 7; i++) { const o = mk('option', '', 'Fade ' + side + ': type ' + (i + 1) + (i ? '' : ' (linear)')); o.value = String(i); s.append(o); }
    return s;
  };
  const fadeIn = shapeSel('in'), fadeOut = shapeSel('out');
  const bSends = eb('Sends', 'The selected item’s track’s sends: level, pan, mute, add and remove (or right-click or long-press a track’s name)');
  const bPiano = eb('Piano roll', 'Open the selected MIDI item’s notes (or double-click it)');
  const bDel = eb('Delete', 'Delete the selected item, marker or region, as REAPER’s Delete (Ctrl+Z in REAPER takes it back)');
  ebar.append(esel, bSplit, bMute, colIn, bNoCol, bAddM, bAddR, bName, bPiano, fadeIn, fadeOut, bSends, bDel);
  for (const b of [bSplit, bMute, colIn, bNoCol, bAddM, bAddR, bName, fadeIn, fadeOut, bDel]) b.classList.add('eonly'); // (hidden in View: daw.css)
  q('.dbar').after(ebar);
  const menu = mk('div', 'dmenu');
  menu.hidden = true;
  menu.setAttribute('role', 'menu');
  wrap.append(menu);

  const timeAt = (x) => x0 + (x - HEAD()) / pps;
  const ref = (s) => ({ lane: s.lane, idx: s.idx, p: s.p, l: s.l });
  const keyOf = (lane) => 'dawc' + Math.floor(lane / ((head && head.per) || 4));
  const selItem = () => (selI && selI.idx >= 0 && lanes[selI.lane] ? lanes[selI.lane][selI.idx] : null);
  const markerOf = (s) => (s && head ? arr(head.markers).find((m) => m.i === s.i && (m.e != null) === s.r) : null);
  const cursorNow = () => { const pp = playPos(); return pp != null ? pp : cur && cur.me ? cur.me.cur || 0 : 0; };
  // A time on the project's grid, as REAPER snaps (only while its snapping is on; Live sync snaps it again with REAPER's own SnapToGrid).
  function snapT(t) {
    t = Math.max(0, t);
    const b = arr(head && head.bars);
    if (!head || !head.snap || !b.length) return t;
    const i = Math.max(0, barAt(t)), s = sigAt(i), per = head.grid > 0 ? (s[1] * 4 / s[2]) / (head.grid * 4) : 1;
    const step = per >= 1 ? barLen(i) / per : barLen(i);
    return Math.max(0, b[i] + Math.round((t - b[i]) / step) * step);
  }
  // What's under a point: an item (with the part grabbed: its edges trim) or a marker/region in the ruler.
  function itemAt(x, y, touch) {
    if (!head || y < TOP || x < HEAD()) return null;
    const lane = trackAt(y);
    if (lane < 0 || y > laneY(lane) + laneH(lane)) return null; // (below its lane: its automation, autolanes.js)
    const list = arr(lanes[lane]), rows = ((head.tracks[lane] || {}).nl || 1) > 1;
    for (let j = list.length - 1; j >= 0; j--) {
      const it = list[j], xa = xOf(it.p), xz = xOf(it.p + it.l), edge = touch ? 14 : 6;
      if (x < xa - 1 || x > xz + 1) continue;
      if (rows) { const [by, bh] = itemBox(lane, it); if (y < by || y > by + bh) continue; } // (fixed lanes: only its own row. rt-ui7)
      let mode = xz - xa < edge * 3 ? 'move' : x - xa < edge ? 'trim_start' : xz - x < edge ? 'trim_end' : 'move';
      // (the top corners: the fade handles, where each fade ends; the nearer one when both are in reach)
      if (xz - xa >= 30 && y - itemBox(lane, it)[0] < 12) { // (its own row's top, on a lower fixed lane too. rt-c5)
        const din = Math.abs(x - xOf(it.p + (it.fi || 0))), dout = Math.abs(x - xOf(it.p + it.l - (it.fo || 0))), reach = touch ? 14 : 7;
        if (Math.min(din, dout) <= reach) mode = din <= dout ? 'fade_in' : 'fade_out';
      }
      return { lane, idx: j, it, mode };
    }
    return null;
  }
  function markerAt(x, y, touch) {
    if (!head || y < 15 || y > TOP || x < HEAD()) return null;
    let best = null, bd = touch ? 14 : 8;
    for (const m of arr(head.markers)) if (m.i != null && m.e == null && Math.abs(xOf(m.p) - x) < bd) { bd = Math.abs(xOf(m.p) - x); best = m; }
    return best || arr(head.markers).find((m) => m.i != null && m.e != null && x >= xOf(m.p) && x <= xOf(m.e)) || null;
  }
  function select(h, m) {
    selI = h ? { lane: h.lane, idx: h.idx, p: h.it.p, l: h.it.l } : null;
    selM = m ? { i: m.i, r: m.e != null, p: m.p } : null;
    if ((h || m) && X.autoClear) X.autoClear(); // (an envelope point selected before isn't what Delete takes now)
    edBar(); dirty = true; draw();
  }

  // drawing (from drawSong): the moved item, the selection, a marker where it's going
  function edItems(g, first, last) {
    if (ovr && ovr.tolane >= first && ovr.tolane <= last) {
      let it = ovr.shift ? Object.assign({}, ovr.it, { p: ovr.it.p + ovr.shift }) : ovr.it;
      if (ovr.fade) it = Object.assign({}, it, ovr.fade === 'fade_in' ? { fi: ovr.to } : { fo: ovr.to });
      const [y, h] = itemBox(ovr.tolane, it);
      drawItem(g, it, head.tracks[ovr.tolane] || {}, y, h, ovr.a, ovr.z);
    }
    const it = selItem(), s = ovr ? { lane: ovr.tolane, a: ovr.a, z: ovr.z, it: ovr.it } : it ? { lane: selI.lane, a: it.p, z: it.p + it.l, it } : null;
    if (!s || s.lane < first || s.lane > last) return;
    // (REAPER's look for a selected item: lit up, with a light frame, rather than an outline in the accent colour. rt-c5)
    const [by, bh] = itemBox(s.lane, s.it), sx = xOf(s.a) + 1, sw = Math.max(2, xOf(s.z) - xOf(s.a) - 2);
    g.fillStyle = C.text; g.globalAlpha = 0.14; g.fillRect(sx, by, sw, bh);
    g.globalAlpha = 1; g.strokeStyle = C.text; g.lineWidth = 1.5;
    g.strokeRect(sx, by + 0.75, sw, bh - 1.5);
    g.lineWidth = 1;
  }
  function edMarker(m) {
    return ovrM && m.i === ovrM.i && (m.e != null) === ovrM.r ? Object.assign({}, m, { p: ovrM.to, e: m.e != null ? m.e + ovrM.to - m.p : m.e }) : m;
  }
  function edMarkSel(g) {
    const m0 = markerOf(selM);
    if (!m0) return;
    const m = edMarker(m0), x = xOf(m.p);
    g.strokeStyle = C.accent; g.lineWidth = 2;
    if (m.e != null) g.strokeRect(Math.max(HEAD(), x), 17, Math.max(2, xOf(m.e) - Math.max(HEAD(), x)), 15); else g.strokeRect(x - 3, 16, 8, 17);
    g.lineWidth = 1;
  }

  // sending, and hearing back
  function edit(o, keys) {
    if (!editing) { say(VIEW_SAY); return; }
    const id = 'e' + Date.now().toString(36) + (seq++);
    pend = { id, keys, until: performance.now() + 4000, sel: pend ? pend.sel : selI && Object.assign({}, selI), selM: pend ? pend.selM : selM && Object.assign({}, selM) };
    act({ edit: Object.assign({ id }, o) }).catch(() => snapBack('couldn’t reach Live sync'));
  }
  function snapBack(why) {
    if (pend) { selI = pend.sel; selM = pend.selM; }
    pend = null; ovr = ovrM = null;
    if (why) say('Not changed: ' + why + '.');
    edBar(); dirty = true; draw();
  }
  function reselect() {
    if (selI && lanes[selI.lane]) {
      const list = lanes[selI.lane], j = list.findIndex((it) => Math.abs(it.p - selI.p) < 0.002 && Math.abs(it.l - selI.l) < 0.002);
      if (j >= 0) selI.idx = j; else if (!pend) selI = null;
    } else if (selI && !pend) selI = null;
    if (selM && !pend) { const m = markerOf(selM); if (m) selM.p = m.p; else selM = null; }
  }
  function edTake(t, song) {
    const r = t.dawedit;
    if (sendPend && r && r.id === sendPend.id) { sendPend = null; if (r.why) { say('Not changed: ' + r.why + '.'); renderSends(true); } } // (a send edit's answer)
    if (pend && r && r.id === pend.id) { if (r.why) { snapBack(r.why); return; } if (r.ask) say('Asked ' + r.ask + ' for it (they claimed it): your edit waits for their answer, and goes back if they keep it.'); }
    // (the change is back once the topics it touched arrive: the item's chunk, or the header for a marker)
    if (pend && pend.keys.some((k) => k in t)) { pend = null; ovr = ovrM = null; dirty = true; }
    if (song || !pend) reselect();
    edBar();
  }
  setInterval(() => { if (pend && performance.now() > pend.until) { pend = null; ovr = ovrM = null; reselect(); edBar(); dirty = true; draw(); } }, 1000);
  function edBar() {
    const it = selItem(), m = markerOf(selM), ok = engine && !!head, ed = ok && editing; // (View: only what changes nothing. rt-ui7)
    for (const b of [bSplit, bMute, colIn, bNoCol]) b.disabled = !(ed && it);
    bName.disabled = !(ed && m);
    bDel.disabled = !(ed && (it || m));
    bSends.disabled = !(ok && it);
    for (const s of [fadeIn, fadeOut]) s.disabled = !(ed && it);
    fadeIn.value = String(it && it.fi ? it.fis || 0 : 0);
    fadeOut.value = String(it && it.fo ? it.fos || 0 : 0);
    bPiano.disabled = !(ok && it && it.x && X.openMidi);
    bAddM.disabled = bAddR.disabled = !ed;
    bMute.textContent = it && it.m ? 'Unmute' : 'Mute';
    if (it && it.c) colIn.value = it.c;
    const tr = it && head.tracks[selI.lane];
    esel.textContent = it ? (tr && tr.n ? tr.n + ': ' : '') + (it.n || 'item') : m ? (m.e != null ? 'Region ' : 'Marker ') + (m.n || '') :
      !editing ? (roWhy() || 'View') + ': ' + (matchMedia('(pointer: coarse)').matches ? 'tap' : 'click') + ' to select, drag to scroll' + (roWhy() ? '' : ' · Edit to change things')
        : matchMedia('(pointer: coarse)').matches ? 'Tap to select · hold for more' : 'Click to select, drag to move';
  }
  const itemOp = (op, more) => { const it = selItem(); if (it) edit(Object.assign({ op }, ref(selI), more), [keyOf(selI.lane)]); };
  // Delete: the selected item (its chunk comes back without it) or marker or region (the header does)
  function doDelete() {
    if (pend || !editing) return;
    const it = selItem(), m = markerOf(selM);
    if (it) itemOp('delete');
    else if (m) edit({ op: 'delete_marker', i: m.i, r: m.e != null, p: m.p }, ['daw']);
  }
  bDel.addEventListener('click', doDelete);
  document.addEventListener('keydown', (e) => { // (not in a box, and not while the piano roll is open: it has the keys then)
    if (!onSong || !editing || (e.key !== 'Delete' && e.key !== 'Backspace') || !(selI || selM)) return;
    if (/^(INPUT|SELECT|TEXTAREA)$/.test((e.target && e.target.tagName) || '')) return;
    const pr = document.querySelector('.proll');
    if (pr && !pr.hidden) return;
    e.preventDefault();
    doDelete();
  });
  fadeIn.addEventListener('change', () => itemOp('fade', { side: 'in', shape: +fadeIn.value }));
  fadeOut.addEventListener('change', () => itemOp('fade', { side: 'out', shape: +fadeOut.value }));
  bSplit.addEventListener('click', () => itemOp('split'));
  bMute.addEventListener('click', () => { const it = selItem(); if (it) itemOp('mute', { on: !it.m }); });
  colIn.addEventListener('change', () => itemOp('colour', { c: colIn.value }));
  bNoCol.addEventListener('click', () => itemOp('colour', { c: '' }));
  function addMarker(at, region) {
    const it = selItem();
    const a = region && it ? it.p : at, z = region && it ? it.p + it.l : null;
    let to = z;
    if (region && z == null) { const i = barAt(a); to = a + (i >= 0 ? barLen(i) : 2); }
    edit(region ? { op: 'add_marker', at: a, to, region: true, name: '' } : { op: 'add_marker', at: a, name: '' }, ['daw']);
  }
  bAddM.addEventListener('click', () => addMarker(cursorNow(), false));
  bAddR.addEventListener('click', () => addMarker(cursorNow(), true));
  function rename() {
    const m = markerOf(selM);
    if (!m) return;
    const n = prompt(m.e != null ? 'Region name' : 'Marker name', m.n || '');
    if (n != null && n !== (m.n || '')) edit({ op: 'rename_marker', i: m.i, r: m.e != null, p: m.p, name: n }, ['daw']);
  }
  bName.addEventListener('click', rename);
  bSends.addEventListener('click', () => { if (selI) openSends(selI.lane); });
  bPiano.addEventListener('click', () => { const it = selItem(); if (it && it.x && X.openMidi) X.openMidi({ lane: selI.lane, idx: selI.idx, it }); });

  // the menu (a long press, or right-click): what fits what's under the point
  function closeMenu() { menu.hidden = true; }
  function openMenu(x, y) {
    const touch = matchMedia('(pointer: coarse)').matches, m = markerAt(x, y, touch), h = m ? null : itemAt(x, y, touch);
    select(h, m);
    menu.replaceChildren();
    const add = (text, fn) => { const b = mk('button', '', text); b.type = 'button'; b.setAttribute('role', 'menuitem'); b.addEventListener('click', () => { closeMenu(); fn(); }); menu.append(b); };
    if (!editing) { if (h && h.it.x && X.openMidi) add('Piano roll', () => X.openMidi(h)); } // (View: only what changes nothing)
    else if (X.autoMenu && X.autoMenu(x, y, add)) { /* (in an automation lane: autolanes.js's entries) */ }
    else if (h) {
      if (h.it.x && X.openMidi) add('Piano roll', () => X.openMidi(h));
      add('Split at cursor', () => itemOp('split'));
      add(h.it.m ? 'Unmute' : 'Mute', () => itemOp('mute', { on: !h.it.m }));
      add('Colour…', () => colIn.click());
      if (h.it.c) add('No colour', () => itemOp('colour', { c: '' }));
      add('Region over it', () => addMarker(h.it.p, true));
      add('Delete', doDelete);
    } else if (m) { add('Rename…', rename); add('Delete', doDelete); }
    else if (head && x >= HEAD()) { const t = snapT(timeAt(x)); add('Marker here', () => addMarker(t, false)); add('Region here (a bar)', () => addMarker(t, true)); }
    else if (head && y >= TOP) { const i = trackAt(y); if (i >= 0 && i < head.tracks.length) add('Sends…', () => openSends(i)); } // (a track's name)
    if (!menu.childElementCount) return;
    add('Close', () => {});
    menu.hidden = false;
    menu.style.left = Math.max(4, Math.min(x, W - menu.offsetWidth - 4)) + 'px';
    menu.style.top = Math.max(4, Math.min(y, H - menu.offsetHeight - 4)) + 'px';
  }
  cv.addEventListener('contextmenu', (e) => { e.preventDefault(); openMenu(e.offsetX, e.offsetY); });
  document.addEventListener('pointerdown', (e) => { if (!menu.hidden && !menu.contains(e.target) && e.target !== cv) closeMenu(); });

  // the pointer (from the canvas' own handlers above)
  function edDown(e) {
    closeMenu();
    clearTimeout(lp); lp = null; lpFired = false; grab = null;
    if (pts.size !== 1 || !head) return;
    const x = e.offsetX, y = e.offsetY, touch = e.pointerType !== 'mouse';
    if (touch) lp = setTimeout(() => { lp = null; lpFired = true; grab = null; openMenu(x, y); }, 550);
    if (e.button > 0) return; // (right button: the menu)
    if (!editing) return; // (View: a click selects, when it's let go; a drag scrolls)
    if (X.autoDown && X.autoDown(e, touch)) { grab = { kind: 'auto' }; if (selI || selM) select(null, null); return; } // (an envelope point)
    const m = markerAt(x, y, touch), h = m ? null : itemAt(x, y, touch);
    const mine = (h && selI && selI.lane === h.lane && selI.idx === h.idx) || (m && selM && selM.i === m.i && selM.r === (m.e != null));
    if (touch && !mine) return; // (a phone: only what's selected moves; anything else pans)
    if (m) grab = { kind: 'marker', m, t0: timeAt(x) };
    else if (h) grab = { kind: 'item', h, t0: timeAt(x), y };
    if (grab && !touch) select(h, m);
  }
  function edMove(e) {
    if (moved && lp) { clearTimeout(lp); lp = null; }
    if (!grab || pts.size !== 1) return false;
    if (!moved) return true;
    if (grab.kind === 'auto') { X.autoMove(e); return true; }
    const dt = timeAt(e.offsetX) - grab.t0;
    if (grab.kind === 'marker') ovrM = { i: grab.m.i, r: grab.m.e != null, to: snapT(grab.m.p + dt) };
    else {
      const { lane, idx, it, mode } = grab.h, end = it.p + it.l;
      if (mode === 'move') {
        const to = snapT(it.p + dt), tolane = clamp(trackAt(e.offsetY), 0, head.tracks.length - 1);
        ovr = { lane, idx, it, a: to, z: to + it.l, shift: to - it.p, tolane, to };
      } else if (mode === 'fade_in' || mode === 'fade_out') {
        const other = (mode === 'fade_in' ? it.fo : it.fi) || 0, t = snapT(timeAt(e.offsetX));
        ovr = { lane, idx, it, a: it.p, z: end, shift: 0, tolane: lane, to: clamp(mode === 'fade_in' ? t - it.p : end - t, 0, Math.max(0, it.l - other)), fade: mode };
      } else if (mode === 'trim_start') {
        const to = Math.min(snapT(it.p + dt), end - 0.01);
        ovr = { lane, idx, it, a: to, z: end, shift: 0, tolane: lane, to };
      } else {
        const to = Math.max(snapT(end + dt), it.p + 0.01);
        ovr = { lane, idx, it, a: it.p, z: to, shift: 0, tolane: lane, to };
      }
    }
    dirty = true; draw();
    return true;
  }
  function edUp(e, was) {
    clearTimeout(lp); lp = null;
    if (lpFired) { lpFired = false; grab = null; return true; }
    const g = grab;
    grab = null;
    if (g && g.kind === 'auto' && moved) { X.autoUp(e, e.type === 'pointerup'); return true; } // (an envelope point dragged: autolanes.js sends it)
    if (g && moved) {
      if (e.type !== 'pointerup') { ovr = ovrM = null; dirty = true; draw(); return true; }
      if (g.kind === 'marker') {
        if (!ovrM || Math.abs(ovrM.to - g.m.p) < 1e-4) { ovrM = null; dirty = true; draw(); return true; }
        edit({ op: 'move_marker', i: g.m.i, r: g.m.e != null, p: g.m.p, to: ovrM.to }, ['daw']);
        return true;
      }
      if (g.h.mode === 'fade_in' || g.h.mode === 'fade_out') { // (a fade handle dragged: its new length from the item's edge)
        const h = g.h, o = ovr, inn = h.mode === 'fade_in';
        if (!o || !o.fade || Math.abs(o.to - ((inn ? h.it.fi : h.it.fo) || 0)) < 1e-3) { ovr = null; dirty = true; draw(); return true; }
        edit(Object.assign({ op: 'fade', side: inn ? 'in' : 'out', len: o.to }, ref({ lane: h.lane, idx: h.idx, p: h.it.p, l: h.it.l })), [keyOf(h.lane)]);
        return true;
      }
      const h = g.h, o = ovr, from = h.mode === 'trim_end' ? h.it.p + h.it.l : h.it.p;
      if (!o || (Math.abs(o.to - from) < 1e-4 && o.tolane === h.lane)) { ovr = null; dirty = true; draw(); return true; }
      const body = Object.assign({ op: h.mode, to: o.to }, ref({ lane: h.lane, idx: h.idx, p: h.it.p, l: h.it.l }));
      if (o.tolane !== h.lane) body.tolane = o.tolane;
      edit(body, [keyOf(h.lane), keyOf(o.tolane)]);
      selI = { lane: o.tolane, idx: -1, p: o.a, l: o.z - o.a };
      return true;
    }
    if (was && !moved && pts.size === 0 && e.type === 'pointerup') {
      const touch = e.pointerType !== 'mouse', m = markerAt(e.offsetX, e.offsetY, touch);
      // (a track's name: its automation lanes open or close; in the lanes: a point selected, autolanes.js)
      if (e.offsetX < HEAD() && e.offsetY > TOP) { const i = trackAt(e.offsetY); if (X.header && head && i >= 0 && i < head.tracks.length) X.header(i); return false; }
      if (X.autoTap && X.autoTap(e.offsetX, e.offsetY, touch)) { if (selI || selM) select(null, null); return false; }
      select(m ? null : itemAt(e.offsetX, e.offsetY, touch), m);
    }
    return false;
  }
  function edHover(e) {
    if (e.pointerType !== 'mouse') return;
    const h = !markerAt(e.offsetX, e.offsetY, false) && itemAt(e.offsetX, e.offsetY, false);
    cv.style.cursor = h ? (h.mode === 'move' ? 'move' : 'ew-resize') : markerAt(e.offsetX, e.offsetY, false) ? 'pointer' : '';
  }
  edBar();

  // ---- sends (rt-p14): a panel over the arrange view with the sends of one track: level, pan, mute, remove, and a list to add one --------
  // Opened from the edit row (the selected item's track) or the menu on a track's name. Live sync publishes the dawsend topic only while it's open
  // (a look every 10 s, as the piano roll's and the lanes'); each change is one edit (`send`) it checks as the Mixer checks a send: against the
  // track it goes to. The panel isn't rebuilt under a hand on a slider: its values update in place, and an answer that refuses puts them back.
  let sendLane = -1, sendPend = null, sendSig = '';
  const sbox = mk('div', 'dsends'), sTitle = mk('span', 'stitle'), sClose = eb('Close', 'Close the sends'), sList = mk('div', 'slist'), sSel = mk('select', 'eshape');
  const sAddB = eb('Add send', 'Send this track’s sound to the track picked');
  sbox.hidden = true;
  sbox.setAttribute('role', 'region');
  sbox.setAttribute('aria-label', 'Sends');
  sSel.setAttribute('aria-label', 'Track to send to');
  const sHead = mk('div', 'shead'), sAdd = mk('div', 'sadd');
  sHead.append(sTitle, sClose);
  sAdd.append(sSel, sAddB);
  sbox.append(sHead, sList, sAdd);
  wrap.append(sbox);
  const dbOf = (v) => (v > 0.0005 ? 20 * Math.log10(v) : -Infinity);
  const dbText = (v) => (v > 0.0005 ? (dbOf(v) > 0.05 ? '+' : '') + dbOf(v).toFixed(1) + ' dB' : '-inf');
  const panText = (p) => (Math.abs(p) < 0.005 ? 'centre' : Math.round(Math.abs(p) * 100) + '% ' + (p < 0 ? 'left' : 'right'));
  const sendPos = (v) => clamp(v > 0.0005 ? Math.round(dbOf(v) * 10) : -600, -600, 120);
  const sendVal = (pos) => (pos <= -600 ? 0 : Math.pow(10, pos / 200));
  function sendEdit(o) {
    if (!editing) { say(VIEW_SAY); return; }
    const id = 's' + Date.now().toString(36) + (seq++);
    sendPend = { id, until: performance.now() + 4000 };
    act({ send: Object.assign({ id, lane: sendLane }, o) }).catch(() => { sendPend = null; say('Not changed: couldn’t reach Live sync.'); renderSends(true); });
  }
  function lookSends() { if (sendLane >= 0 && onSong && !document.hidden) act({ look: { send: sendLane } }).catch(() => {}); }
  setInterval(lookSends, 10000);
  setInterval(() => { if (sendPend && performance.now() > sendPend.until) { sendPend = null; renderSends(true); } }, 1000);
  document.addEventListener('visibilitychange', lookSends);
  function openSends(lane) {
    if (!head || lane < 0 || lane >= head.tracks.length) return;
    sendLane = lane; sendSig = '';
    sbox.hidden = false;
    renderSends(true);
    lookSends();
  }
  function closeSends() { if (sendLane < 0) return; sendLane = -1; sbox.hidden = true; act({ look: { send: false } }).catch(() => {}); }
  sClose.addEventListener('click', closeSends);
  sAddB.addEventListener('click', () => { if (sSel.value !== '') sendEdit({ op: 'add', to: +sSel.value }); });
  function renderSends(force) {
    if (sendLane < 0) return;
    if (!head || sendLane >= head.tracks.length) { closeSends(); return; }
    const tr = head.tracks[sendLane], d = T.dawsend && T.dawsend.key === head.key && T.dawsend.lane === sendLane ? T.dawsend : null;
    sTitle.textContent = 'Sends from ' + (tr.n || 'track ' + (sendLane + 1));
    const want = head.tracks.map((x, i) => i + '=' + (x.n || '')).join('\n');
    if (sSel.dataset.sig !== want + '#' + sendLane) { // (the tracks it can send to: all but itself)
      sSel.dataset.sig = want + '#' + sendLane;
      sSel.replaceChildren();
      head.tracks.forEach((x, i) => { if (i !== sendLane) { const o = mk('option', '', x.n || 'Track ' + (i + 1)); o.value = String(i); sSel.append(o); } });
    }
    sAddB.disabled = !engine || !sSel.options.length || !editing;
    if (!d) { if (sendSig !== 'wait') { sendSig = 'wait'; sList.replaceChildren(mk('div', 'dim', 'Loading the sends…')); } return; }
    const list = arr(d.sends), sig = list.map((s) => s.i + ':' + s.to + ':' + s.n).join('|') + '#' + sendLane;
    if (force || sig !== sendSig) { // (the sends changed shape, or a refusal: build the rows afresh)
      sendSig = sig;
      sList.replaceChildren();
      if (!list.length) sList.append(mk('div', 'dim', 'No sends yet: pick a track below.'));
      for (const s of list) {
        const row = mk('div', 'srow'), nm = mk('span', 'sname', '→ ' + (s.n || 'track ' + (s.to + 1)));
        const mu = mk('input'), lv = mk('input'), lt = mk('span', 'sval'), pn = mk('input'), pt = mk('span', 'sval'), rm = eb('Remove', 'Remove this send');
        mu.type = 'checkbox'; mu.title = 'Mute this send'; mu.setAttribute('aria-label', 'Mute send to ' + s.n);
        lv.type = 'range'; lv.min = '-600'; lv.max = '120'; lv.step = '5'; lv.title = 'Level, -60 to +12 dB (the far left is off)'; lv.setAttribute('aria-label', 'Level of the send to ' + s.n);
        pn.type = 'range'; pn.min = '-100'; pn.max = '100'; pn.step = '1'; pn.title = 'Pan'; pn.setAttribute('aria-label', 'Pan of the send to ' + s.n);
        const at = { i: s.i, to: s.to };
        mu.addEventListener('change', () => sendEdit(Object.assign({ op: 'mute', on: mu.checked }, at)));
        lv.addEventListener('input', () => { lt.textContent = dbText(sendVal(+lv.value)); });
        lv.addEventListener('change', () => sendEdit(Object.assign({ op: 'vol', v: sendVal(+lv.value) }, at)));
        pn.addEventListener('input', () => { pt.textContent = panText(+pn.value / 100); });
        pn.addEventListener('change', () => sendEdit(Object.assign({ op: 'pan', p: +pn.value / 100 }, at)));
        rm.addEventListener('click', () => sendEdit(Object.assign({ op: 'remove' }, at)));
        const m = mk('label', 'smute'); m.append(mu, document.createTextNode(' Mute'));
        for (const el of [mu, lv, pn]) hold(el);
        for (const el of [mu, lv, pn, rm]) el.disabled = !editing; // (View: read only. rt-ui7)
        row.append(nm, m, lv, lt, pn, pt, rm);
        row.__s = { s, mu, lv, lt, pn, pt };
        sList.append(row);
      }
    }
    for (const row of sList.children) { // (the values, unless a hand is on that control)
      const r = row.__s;
      if (!r) continue;
      const v = list.find((x) => x.i === r.s.i);
      if (!v) continue;
      if (!handOn(r.lv)) { r.lv.value = String(sendPos(v.v)); r.lt.textContent = dbText(v.v); }
      if (!handOn(r.pn)) { r.pn.value = String(Math.round(v.p * 100)); r.pt.textContent = panText(v.p); }
      if (!handOn(r.mu)) r.mu.checked = !!v.m;
    }
  }
  // A hand on a send control: pressed now, or moved (pointer or keys) under HAND_MS ago. Not focus: a range input keeps it after a drag, and
  // the last-moved slider never followed REAPER again (rt-r2: -32 dB on the page, 0 dB then -3 dB in REAPER). rt-fix7
  const HAND_MS = 1500;
  function hold(el) {
    el.addEventListener('pointerdown', () => {
      el.__down = true;
      const up = () => { el.__down = false; el.__t = performance.now(); window.removeEventListener('pointerup', up); window.removeEventListener('pointercancel', up); };
      window.addEventListener('pointerup', up);
      window.addEventListener('pointercancel', up);
    });
    el.addEventListener('input', () => { el.__t = performance.now(); });
  }
  function handOn(el) { return !!el.__down || performance.now() - (el.__t || -Infinity) < HAND_MS; }

  // ---- View / Edit (rt-ui7, docs/rt/ui-web-plan.md 2.6 and James's decision 3): the switch at the left of the bar. View: a click selects, a
  // drag scrolls, the wheel zooms, a double-click opens the piano roll to look; nothing is sent. Edit: the bar and the arrange get an orange
  // frame and "Editing: changes go to everyone", and edits go with `edit: true` (act, above). Back to View each time the Project tab opens
  // (from another tab, a pop-out opening, the project coming back) and after EDIT_IDLE_MS without an edit. One state for the whole page: the
  // Mixer (mixer.js) shows the same switch through ssDaw.modeSwitch and asks ssDaw.editing().
  const VIEW_SAY = 'View: nothing changes from here. Switch to Edit, top left, to change things.';
  const modes = [], editFns = [];
  const EDIT_TITLE = 'Change the project from here: your edits go to everyone. Back to View after 5 minutes without an edit, and each time the Project tab opens';
  // Why this computer may change nothing at all in the room (the topic's ro: lib/dawview.lua edit_refusal, "View only: Bo is in control"):
  // Edit is greyed with it. Each edit is still checked by Live sync as before; this only says so up front. rt-c5
  function roWhy() { return (head && head.ro) || ''; } // (a declaration: edBar asks it while the page is being set up)
  function paintMode(m) {
    m.v.setAttribute('aria-pressed', String(!editing));
    m.e.setAttribute('aria-pressed', String(editing));
    m.note.hidden = !editing;
    const why = roWhy();
    m.e.disabled = !!why;
    m.e.title = why ? why + ': Edit is off here' : EDIT_TITLE;
    m.why.textContent = why;
    m.why.hidden = !why || editing;
    if (m.host) m.host.classList.toggle('ssediting', editing);
  }
  function roCheck() {
    for (const m of modes) paintMode(m);
    if (editing && roWhy()) setEdit(false, 'Back to View: ' + roWhy() + '.');
  }
  function modeSwitch(host) {
    const box = mk('div', 'dmode'), v = mk('button', 'dmv', 'View'), e = mk('button', 'dme', 'Edit'), note = mk('span', 'dmnote', 'Editing: changes go to everyone');
    const why = mk('span', 'dmwhy dim');
    box.setAttribute('role', 'group');
    box.setAttribute('aria-label', 'View or edit the project');
    v.type = e.type = 'button';
    v.title = 'Look around: a click selects, a drag scrolls, the wheel zooms; nothing changes';
    e.title = EDIT_TITLE;
    v.addEventListener('click', () => setEdit(false));
    e.addEventListener('click', () => setEdit(true));
    note.setAttribute('role', 'status');
    box.append(v, e, note, why);
    const m = { v, e, note, why, host };
    modes.push(m);
    paintMode(m);
    return box;
  }
  function setEdit(on, why) {
    on = !!on;
    if (on && roWhy()) { on = false; why = why || roWhy() + ': Edit is off here.'; } // (greyed: rt-c5)
    if (on) editAt = performance.now();
    if (on !== editing) {
      editing = on;
      if (!on) { grab = null; if (!pend) ovr = ovrM = null; closeMenu(); }
      for (const m of modes) paintMode(m);
      for (const f of editFns) try { f(on); } catch (e) { console.error(e); }
      edBar(); renderSends(true); dirty = true; draw();
    }
    if (why) say(why);
  }
  setInterval(() => { if (editing && performance.now() - editAt > window.ssDaw.EDIT_IDLE_MS) setEdit(false, 'Back to View: 5 minutes without an edit.'); }, 1000);
  let routeTab = '';
  addEventListener('ss-route', (e) => { const t = String(e.detail || '').split('/')[0]; if (t !== 'project' || routeTab !== 'project') setEdit(false); routeTab = t; });
  q('.dbar').prepend(modeSwitch(page));

  // ---- for stage 3's pages: the piano roll (pianoroll.js) and the automation lanes (autolanes.js) fill X and read the view through this --
  window.ssDaw = { X, act, say, snapT, where, barAt, sigAt, barLen, laneY, trackAt, timeAt, xOf, cursorNow, playPos, page, wrap,
    get head() { return head; }, get lanes() { return lanes; }, get engine() { return engine; }, get cur() { return cur; },
    onSong: () => onSong, view: () => ({ x0, pps, W, H, y0, HEAD: HEAD(), TOP, LANE: LANE() }), colours: () => { colours(); return C; },
    redraw: () => { layout(); clampView(); dirty = true; draw(); edBar(); },
    // (rt-ui7: each track's lane height; View / Edit for the piano roll, the lanes and the Mixer; edited() for an edit sent another way)
    laneH, editing: () => editing, setEdit, onEdit: (f) => { editFns.push(f); }, modeSwitch, edited: () => { editAt = performance.now(); },
    fadeGain, tfmt, // (rt-c5: fade shapes and the ruler's time formats, for tests)
    VIEW_SAY, EDIT_IDLE_MS: 5 * 60 * 1000 };
  if (window.ssVideo) window.ssVideo.onFrame(() => { if (onSong) { dirty = true; draw(); } }); // (a video item's frames came: video.js, rt-video2)

  setInterval(() => { if (sayUntil && performance.now() > sayUntil) { sayUntil = 0; draw(); } }, 1000);
  ssTabs.sub('project', 'arrange', 'Arrange', page, showPage); // (the Edit switch goes back to View on the tab's route: ss-route, above)
})();
