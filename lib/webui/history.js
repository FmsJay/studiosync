// StudioSync's History page: the song's life as a time lapse, like the map replay at the end of a game of Civ. Tracks appear, items land, get
// moved and trimmed, regions form; each change lights up in the colour of who made it, or of its kind (takes, edits, mix moves, MIDI, tempo
// and markers), with filters; Play, speed and a scrubber over the song's working time, its sessions as a strip; then a summary: who did what,
// takes per person, the busiest days, how the song's length and track count grew. Reads the "hist" topic (lib/webhistory.lua: at most a few
// hundred frames, each only what changed in it, built only while a page shows this, which it says every 10 s). Read only: the page sends
// nothing but "I'm looking", and nothing here changes the project. Names go in as text, never HTML. GPL-3.0-or-later. (James, rt)
'use strict';
(() => {
  if (!window.ssTabs) return;
  const mk = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const arr = (x) => (Array.isArray(x) ? x : []);
  const SVG = 'http://www.w3.org/2000/svg';
  const svg = (tag, attrs) => { const e = document.createElementNS(SVG, tag); for (const k in attrs || {}) e.setAttribute(k, attrs[k]); return e; };
  const KINDS = ['Takes', 'Edits', 'Mix moves', 'MIDI', 'Tempo and markers'];
  const KIND_ONE = ['take', 'edit', 'mix move', 'MIDI edit', 'tempo or marker change'];
  const SPEEDS = [0.5, 1, 2, 4, 8, 16];
  const FPS = 8;        // frames a second at 1x (a few hundred frames: under a minute)
  const GLOW = 4;       // frames a change stays lit
  const FADE = 4;       // frames a deleted item's ghost lasts
  // (people without a picked colour: the categorical order after the five kinds' hues, in a fixed order, never cycled into a kind's)
  const SPARE = ['#008300', '#8e5bd6', '#7a7a80', '#b0412e', '#2a9cb0', '#a8781a'];
  const mmss = (s) => { s = Math.max(0, Math.round(s)); const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60; return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(r).padStart(2, '0'); };
  const dayOf = (t) => { const d = new Date(t * 1000); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); };
  const when = (t) => new Date(t * 1000).toLocaleString([], { weekday: 'short', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });
  const dateShort = (t) => new Date(t * 1000).toLocaleDateString([], { month: 'short', day: 'numeric' });
  const plural = (n, one, many) => n + ' ' + (n === 1 ? one : (many || one + 's'));

  // ---- the page -------------------------------------------------------------------------------------------------------------------------
  const page = mk('section', 'history');
  page.setAttribute('aria-label', 'History');
  const said = mk('p', 'hssaid');
  said.setAttribute('role', 'status');
  const play = mk('button', 'hsplay', 'Play');
  play.type = 'button';
  play.setAttribute('aria-pressed', 'false');
  const speedSel = mk('select');
  speedSel.setAttribute('aria-label', 'Speed');
  for (const s of SPEEDS) { const o = mk('option', '', s + '×'); o.value = String(s); if (s === 2) o.selected = true; speedSel.append(o); }
  const whenL = mk('span', 'hswhen');
  const ctl = mk('div', 'hsctl');
  ctl.append(play, speedSel, whenL);
  const byBox = mk('span', 'hsby');
  byBox.setAttribute('role', 'group');
  byBox.setAttribute('aria-label', 'Colour by');
  const byWho = mk('button', '', 'By person'), byKind = mk('button', '', 'By kind');
  for (const b of [byWho, byKind]) { b.type = 'button'; byBox.append(b); }
  const chips = mk('span', 'hslegend');
  const legend = mk('div', 'hslegend');
  legend.append(byBox, chips);
  const stage = mk('div', 'hsstage');
  const cv = mk('canvas', 'hscanvas');
  cv.setAttribute('role', 'img');
  stage.append(cv);
  const count = mk('div', 'hscount');
  count.setAttribute('aria-live', 'off');
  const strip = mk('canvas', 'hsstrip');
  strip.setAttribute('aria-hidden', 'true');
  const range = mk('input', 'hsrange');
  range.type = 'range';
  range.min = '0';
  range.setAttribute('aria-label', 'Point in the project’s history');
  const sessH = mk('h3', '', 'Sessions');
  const sess = mk('div', 'hssess');
  const sumH = mk('h2', '', 'Summary');
  const sum = mk('div', 'hssum');
  page.append(mk('h2', '', 'History'),
    mk('p', 'dim hsnote', 'The project’s life as a time lapse: every track, take and edit as it happened. Watching changes nothing; Restore below asks first.'),
    said, ctl, legend, stage, count, strip, range, sessH, sess, sumH, sum);

  // ---- state ------------------------------------------------------------------------------------------------------------------------------
  let H = null, F = [], stats = [], cols = [], places = [];
  let by = 'who';
  try { if (localStorage.getItem('ss-hist-by') === 'kind') by = 'kind'; } catch (e) {}
  const hideU = new Set(), hideK = new Set();
  let st;
  function reset() { st = { f: -1, tracks: new Map(), items: new Map(), gone: new Map(), mix: new Map(), plays: new Map(), regions: [], order: null, marks: [], tempo: [], tl: -99 }; }
  reset();
  function apply(i) {
    const fr = F[i];
    for (const x of arr(fr.ta)) st.tracks.set(x, i);
    for (const x of arr(fr.tg)) st.tracks.delete(x);
    for (const x of arr(fr.g)) { const it = st.items.get(x); if (it) { st.gone.set(x, { a: it.a, f: i }); st.items.delete(x); } }
    for (const x of arr(fr.i)) { st.items.set(x[0], { a: x, f: i }); st.gone.delete(x[0]); }
    for (const x of arr(fr.m)) st.mix.set(x[0], { u: x[1], k: x[2], f: i });
    for (const x of arr(fr.p)) { if (x[1]) st.plays.set(x[0], String(x[1]).split(',')); else st.plays.delete(x[0]); }
    if (fr.r) st.regions = arr(fr.r);
    // (rt-history2: the lanes' order, markers and tempo map as they stood; a timeline change lights the ruler)
    if (fr.o) st.order = arr(fr.o);
    if (fr.mk) st.marks = arr(fr.mk);
    if (fr.tp) st.tempo = arr(fr.tp);
    if (fr.r || fr.mk || fr.tp) st.tl = i;
    st.f = i;
  }
  function seek(i) {
    i = Math.max(-1, Math.min(F.length - 1, Math.floor(i)));
    if (i < st.f) reset();
    while (st.f < i) apply(st.f + 1);
  }
  // (an item in a fixed lane that doesn't play is hidden, as REAPER and the Song page show it: a comp's other takes)
  const plays = (a) => { const p = st.plays.get(a[1]); return !p || !(a[6] >= 0) || p[a[6]] !== '0'; };
  // (rt-p6: a lane that plays together with the others (C_LANEPLAYS 2: a comp's pieces) is a comp area: its items are drawn dashed and counted.
  // rt-p1b: a piece whose change names the lane it came from (a[7], the sync core's from_lane) is one too, and is labelled "from lane N";
  // older changes don't say, and their pieces show as before)
  const src = (a) => (Number.isInteger(a[7]) && a[7] >= 0 ? a[7] : -1);
  const comp = (a) => { if (src(a) >= 0) return true; const p = st.plays.get(a[1]); return !!p && a[6] >= 0 && p[a[6]] === '2'; };
  const songLen = () => { let m = 0; for (const it of st.items.values()) if (plays(it.a)) m = Math.max(m, it.a[2] + it.a[3]); return m; };
  const compNow = () => { let n = 0; for (const it of st.items.values()) if (comp(it.a) && st.tracks.has(it.a[1])) n++; return n; };
  const itemsNow = () => { let n = 0; for (const it of st.items.values()) if (plays(it.a) && st.tracks.has(it.a[1])) n++; return n; };
  const colourOf = (u, k) => (by === 'kind' ? kindCols[k] : cols[u]) || '#888';
  const shows = (u, k) => !hideU.has(u) && !hideK.has(k);
  let kindCols = [];
  function themeCols() {
    const cs = getComputedStyle(document.documentElement);
    kindCols = [0, 1, 2, 3, 4].map((k) => cs.getPropertyValue('--hk' + k).trim() || SPARE[k]);
    return { panel: cs.getPropertyValue('--panel').trim(), line: cs.getPropertyValue('--line').trim(), text: cs.getPropertyValue('--text').trim(),
      dim: cs.getPropertyValue('--dim').trim(), accent: cs.getPropertyValue('--accent').trim(), bg: cs.getPropertyValue('--bg').trim() };
  }

  // ---- drawing: the arrange view as it stood --------------------------------------------------------------------------------------------
  function fit(c) {
    const r = c.getBoundingClientRect(), d = window.devicePixelRatio || 1;
    const w = Math.max(1, Math.round(r.width * d)), h = Math.max(1, Math.round(r.height * d));
    if (c.width !== w || c.height !== h) { c.width = w; c.height = h; }
    const g = c.getContext('2d');
    g.setTransform(d, 0, 0, d, 0, 0);
    return { g, w: r.width, h: r.height };
  }
  function draw(frac) {
    if (!shown) return;
    const C = themeCols();
    const { g, w, h } = fit(cv);
    g.clearRect(0, 0, w, h);
    if (!H || !F.length) {
      g.fillStyle = C.dim; g.font = '14px system-ui, sans-serif'; g.textAlign = 'center';
      g.fillText(H ? 'No changes recorded in this room yet.' : 'Asking Live sync…', w / 2, h / 2);
      return;
    }
    const age = (f) => st.f - f + (frac || 0);
    const LW = Math.min(130, Math.max(64, w * 0.2)), RH = 20, R = w - 8;
    const maxLen = Math.max(30, ...stats.map((s) => s.len));
    const X = (p) => LW + (p / maxLen) * (R - LW);
    // lanes: the tracks alive then, in their order then (a move shows when it happened); without one, the song's order today
    const oi = new Map(arr(st.order).map((t, i) => [t, i]));
    const rank = (t) => (oi.has(t) ? oi.get(t) : 1e6 + (places[t] ?? 1e9 + t));
    const lanes = [...st.tracks.keys()].sort((a, z) => rank(a) - rank(z));
    const row = new Map(lanes.map((t, i) => [t, i]));
    const lh = Math.max(4, Math.min(28, (h - RH - 6) / Math.max(1, lanes.length)));
    const Y = (i) => RH + 3 + i * lh;
    // a grid line every so many seconds, the ruler's times
    const step = [5, 10, 15, 30, 60, 120, 300, 600].find((s) => (s / maxLen) * (R - LW) >= 60) || 600;
    g.font = '11px system-ui, sans-serif'; g.textAlign = 'left'; g.textBaseline = 'middle';
    for (let s = 0; s <= maxLen; s += step) {
      const x = X(s);
      g.fillStyle = C.line; g.fillRect(Math.round(x), RH, 1, h - RH);
      g.fillStyle = C.dim; g.fillText(mmss(s), x + 3, 7);
    }
    // regions, as they stood
    for (const r of st.regions) {
      const x = X(r[0]), x2 = X(r[1]);
      g.fillStyle = C.accent; g.globalAlpha = 0.18; g.fillRect(x, 13, Math.max(2, x2 - x), RH - 13);
      g.globalAlpha = 0.06; g.fillRect(x, RH, Math.max(2, x2 - x), h - RH);
      g.globalAlpha = 1; g.fillStyle = C.text;
      g.save(); g.beginPath(); g.rect(x, 12, Math.max(2, x2 - x), RH - 12); g.clip(); g.fillText(r[2] || '', x + 3, 16.5); g.restore();
    }
    // markers as flags on the ruler (a name on a plate over the times), the tempo where it changes just under the ruler; a timeline change
    // lights the ruler up
    if (age(st.tl) < GLOW && age(st.tl) >= 0 && shows(-1, 4)) { g.fillStyle = kindCols[4] || C.accent; g.globalAlpha = 0.35 * (1 - age(st.tl) / GLOW); g.fillRect(LW, 0, R - LW, RH); g.globalAlpha = 1; }
    g.font = '10px system-ui, sans-serif';
    const plate = (text, x, y, col) => {
      const wd = Math.min(90, g.measureText(text).width + 6);
      g.fillStyle = C.panel || C.bg; g.globalAlpha = 0.9; g.fillRect(x, y - 6, wd, 12); g.globalAlpha = 1;
      g.save(); g.beginPath(); g.rect(x, y - 6, wd, 12); g.clip(); g.fillStyle = col; g.fillText(text, x + 3, y); g.restore();
    };
    for (const m of st.marks) {
      const x = X(m[0]);
      if (x < LW || x > R) continue;
      g.fillStyle = C.text; g.fillRect(Math.round(x), 0, 1, RH);
      g.beginPath(); g.moveTo(x, 0); g.lineTo(x + 5, 3); g.lineTo(x, 6); g.fill();
      if (m[1]) plate(m[1], x + 6, 6, C.text);
    }
    st.tempo.forEach((m, i) => {
      const x = X(m[0]);
      if (x > R || (i > 0 && st.tempo[i - 1][1] === m[1] && st.tempo[i - 1][2] === m[2])) return;
      if (i > 0) { g.fillStyle = C.dim; g.fillRect(Math.round(x), RH, 1, 6); }
      plate('♩ ' + Math.round(m[1] * 10) / 10 + (m[2] ? '  ' + m[2] + '/' + m[3] : ''), Math.max(LW, x) + 2, RH + 8, C.dim);
    });
    g.font = '11px system-ui, sans-serif';
    // lane names; a new track and a mix move light up its name
    g.textBaseline = 'middle';
    g.font = (lh >= 14 ? 12 : Math.max(8, lh - 2)) + 'px system-ui, sans-serif';
    for (const [t, i] of row) {
      const y = Y(i);
      if (i % 2) { g.fillStyle = C.line; g.globalAlpha = 0.35; g.fillRect(0, y, w, lh); g.globalAlpha = 1; }
      const born = age(st.tracks.get(t)), mx = st.mix.get(t);
      if (born < GLOW && born >= 0) { g.fillStyle = C.accent; g.globalAlpha = 0.5 * (1 - born / GLOW); g.fillRect(0, y, LW - 4, lh); g.globalAlpha = 1; }
      if (mx && age(mx.f) < GLOW && shows(mx.u, mx.k)) {
        g.fillStyle = colourOf(mx.u, mx.k); g.globalAlpha = 1 - age(mx.f) / GLOW; g.fillRect(0, y + 1, 4, lh - 2); g.globalAlpha = 1;
      }
      if (lh >= 8) { g.fillStyle = C.text; g.save(); g.beginPath(); g.rect(6, y, LW - 12, lh); g.clip(); g.fillText(H.tracks[t] ? H.tracks[t][0] || '(unnamed)' : '?', 7, y + lh / 2); g.restore(); }
    }
    g.fillStyle = C.line; g.fillRect(LW - 2, RH, 1, h - RH);
    // items: settled ones in their colour, those just touched lit, deleted ones fading out
    const pad = lh > 8 ? 2 : 1;
    const lit = [];
    for (const it of st.items.values()) {
      const a = it.a, i = row.get(a[1]);
      if (i == null || !plays(a)) continue;
      const on = shows(a[4], a[5]);
      const x = X(a[2]), wd = Math.max(2, X(a[2] + a[3]) - x), y = Y(i) + pad, ht = lh - pad * 2;
      g.fillStyle = on ? colourOf(a[4], a[5]) : C.dim;
      g.globalAlpha = on ? 0.78 : 0.14;
      g.fillRect(x, y, wd, ht);
      if (on && comp(a)) { g.save(); g.globalAlpha = 0.9; g.strokeStyle = C.text; g.setLineDash([2, 2]); g.lineWidth = 1; g.strokeRect(x + 0.5, y + 0.5, Math.max(1, wd - 1), Math.max(1, ht - 1)); g.restore(); }
      if (on && src(a) >= 0 && ht >= 10 && wd >= 24) {
        g.save(); g.beginPath(); g.rect(x, y, wd, ht); g.clip(); g.globalAlpha = 1; g.fillStyle = C.text; g.textAlign = 'left'; g.textBaseline = 'middle';
        g.font = Math.min(11, ht - 2) + 'px system-ui, sans-serif'; g.fillText((wd >= 70 ? 'from lane ' : 'L') + (src(a) + 1), x + 3, y + ht / 2); g.restore();
      }
      if (on && age(it.f) < GLOW) lit.push([x, y, wd, ht, 1 - age(it.f) / GLOW]);
    }
    g.globalAlpha = 1;
    g.strokeStyle = C.text;
    for (const [x, y, wd, ht, p] of lit) { g.globalAlpha = p; g.lineWidth = 1 + 2 * p; g.strokeRect(x - 1, y - 1, wd + 2, ht + 2); }
    g.setLineDash([3, 3]); g.lineWidth = 1;
    for (const [iid, it] of st.gone) {
      const a = it.a, i = row.get(a[1]), p = age(it.f);
      if (p >= FADE) { st.gone.delete(iid); continue; }
      if (i == null || !shows(a[4], a[5]) || !plays(a)) continue;
      g.globalAlpha = 1 - p / FADE; g.strokeStyle = C.dim;
      g.strokeRect(X(a[2]), Y(i) + pad, Math.max(2, X(a[2] + a[3]) - X(a[2])), lh - pad * 2);
    }
    g.setLineDash([]); g.globalAlpha = 1;
    if (!lanes.length) { g.fillStyle = C.dim; g.textAlign = 'center'; g.fillText('Before the first track', (LW + R) / 2, h / 2); }
    // where the preview playing is (histhear.js): the song's time, on the lapse at the point it plays
    if (ph && ph.pos >= 0) {
      const x = Math.min(R, X(ph.pos));
      g.fillStyle = C.accent; g.fillRect(Math.round(x) - 1, 0, 2, h);
      g.textAlign = 'left'; g.fillStyle = C.text; g.font = '11px system-ui, sans-serif';
      g.fillText(mmss(ph.pos), Math.min(x + 4, R - 30), RH + 22);
    }
    // (the drawing layer: each drawing from the moment it was drawn, on its track and time. draw.js, rt-draw)
    if (window.ssDrawLayer) window.ssDrawLayer.hist(g, { t: F[st.f] ? F[st.f].t : 0, last: st.f >= F.length - 1, X, Y, lh, row, places, clip: [LW, RH, R - LW, h - RH] });
    drawStrip(C);
  }
  // the strip under it: how busy each frame was, sessions shaded in turn, saved versions as ticks, where the lapse is now
  function drawStrip(C) {
    const { g, w, h } = fit(strip);
    g.clearRect(0, 0, w, h);
    if (!F.length) return;
    const bw = w / F.length;
    const maxN = Math.max(1, ...F.map((f) => f.n));
    for (let i = 0; i < F.length; i++) {
      const bh = Math.max(1, (F[i].n / maxN) * (h - 10));
      g.fillStyle = (F[i].s % 2) ? C.dim : C.accent;
      g.globalAlpha = i <= st.f ? 0.85 : 0.3;
      g.fillRect(i * bw, h - bh, Math.max(1, bw - (bw > 3 ? 1 : 0)), bh);
    }
    g.globalAlpha = 1; g.fillStyle = C.text;
    for (const v of arr(H.versions)) {
      const i = frameAt(v[0]);
      const x = (i + 0.5) * bw;
      g.beginPath(); g.moveTo(x - 4, 0); g.lineTo(x + 4, 0); g.lineTo(x, 6); g.fill();
    }
    if (st.f >= 0) { g.fillStyle = C.text; g.fillRect(Math.min(w - 2, (st.f + 1) * bw - 1), 0, 2, h); }
  }
  const frameAt = (t) => { let lo = 0, hi = F.length - 1; while (lo < hi) { const m = (lo + hi) >> 1; if (F[m].t < t) lo = m + 1; else hi = m; } return lo; };

  // (the point shown, for the hear-it-as-it-was panel: histhear.js; and where its preview plays: playhead(seconds | null, at) where `at`
  // is the point the preview is of (the lapse goes there as it starts) or 'end' for today's)
  let ph = null;
  const frameOf = (t) => { let k = -1; for (let i = 0; i < F.length; i++) { if (F[i].t <= t) k = i; else break; } return k; };
  function playhead(pos, at) {
    ph = pos == null ? null : { pos: Number(pos) || 0 };
    if (at != null && F.length) { const i = at === 'end' ? F.length - 1 : frameOf(Number(at)); if (i !== st.f) { setPlaying(false); seek(i); label(); } }
    if (shown && !playing) draw(0);
  }
  window.ssHistory = { page, range, playhead, point: () => (st.f >= 0 && F[st.f] ? { t: F[st.f].t, when: when(F[st.f].t) } : null) };
  function label() {
    dispatchEvent(new CustomEvent('ss-hist-point'));
    const s = stats[st.f];
    range.value = String(Math.max(0, st.f));
    count.replaceChildren();
    const add = (k, v) => { const x = mk('span', '', k + ' '); x.append(mk('b', '', v)); count.append(x); };
    if (!s) { whenL.textContent = F.length ? 'Before it began' : ''; return; }
    const fr = F[st.f], S = arr(H.sessions);
    whenL.textContent = when(fr.t) + ' · session ' + (fr.s + 1) + ' of ' + S.length;
    add('Tracks', String(s.nt)); add('Items', String(s.ni)); if (s.nc) add('Comp pieces', String(s.nc)); add('Length', mmss(s.len)); add('Changes', s.done + ' of ' + H.changes);
    const tp = arr(st.tempo);
    if (tp.length) add('Tempo', Math.round(tp[0][1] * 10) / 10 + (tp.length > 1 ? ' to ' + Math.round(tp[tp.length - 1][1] * 10) / 10 : '') + ' bpm');
    cv.setAttribute('aria-label', 'The arrangement on ' + when(fr.t) + ': ' + plural(s.nt, 'track') + ', ' + plural(s.ni, 'item') + ', ' + mmss(s.len) + ' long');
    for (const b of sess.children) {
      const cur = Number(b.dataset.s) === fr.s;
      if (cur && b.getAttribute('aria-current') !== 'true') sess.scrollLeft = b.offsetLeft - sess.offsetLeft - 8; // (the strip follows the lapse, the page doesn't jump)
      b.setAttribute('aria-current', String(cur));
    }
  }

  // ---- playback --------------------------------------------------------------------------------------------------------------------------
  let playing = false, acc = 0, lastTs = 0;
  function setPlaying(on) {
    playing = on && F.length > 0;
    play.textContent = playing ? 'Pause' : 'Play';
    play.setAttribute('aria-pressed', String(playing));
    if (playing) { lastTs = 0; acc = 0; requestAnimationFrame(loop); }
    else draw(0);
  }
  function loop(ts) {
    if (!playing) return;
    const dt = lastTs ? Math.min(0.25, (ts - lastTs) / 1000) : 0;
    lastTs = ts;
    acc += dt * FPS * Number(speedSel.value);
    let moved = false;
    while (acc >= 1 && st.f < F.length - 1) { apply(st.f + 1); acc -= 1; moved = true; }
    if (moved) label();
    if (st.f >= F.length - 1) { draw(0); setPlaying(false); return; }
    draw(Math.min(acc, 1));
    if (shown && !document.hidden) requestAnimationFrame(loop); else setPlaying(false);
  }
  play.addEventListener('click', () => {
    if (!playing && st.f >= F.length - 1) { reset(); label(); } // (from the start again)
    setPlaying(!playing);
  });
  function jump(i) { setPlaying(false); seek(i); label(); draw(0); }
  range.addEventListener('input', () => jump(Number(range.value)));
  let dragging = false;
  const stripSeek = (e) => { const r = strip.getBoundingClientRect(); jump(((e.clientX - r.left) / r.width) * F.length); };
  strip.addEventListener('pointerdown', (e) => { if (!F.length) return; dragging = true; strip.setPointerCapture(e.pointerId); stripSeek(e); });
  strip.addEventListener('pointermove', (e) => { if (dragging) stripSeek(e); });
  strip.addEventListener('pointerup', () => { dragging = false; });
  cv.addEventListener('keydown', (e) => {
    if (e.key === ' ') { e.preventDefault(); play.click(); }
    else if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') { e.preventDefault(); jump(st.f + (e.key === 'ArrowRight' ? 1 : -1) * (e.shiftKey ? 10 : 1)); }
  });
  cv.tabIndex = 0;

  // ---- colour by, filters ----------------------------------------------------------------------------------------------------------------
  function setBy(b) {
    by = b;
    try { localStorage.setItem('ss-hist-by', b); } catch (e) {}
    byWho.setAttribute('aria-pressed', String(b === 'who'));
    byKind.setAttribute('aria-pressed', String(b === 'kind'));
    buildChips();
    draw(0);
  }
  byWho.addEventListener('click', () => setBy('who'));
  byKind.addEventListener('click', () => setBy('kind'));
  // (the legend is the filter: a chip per person or kind, press to hide or show; the other set's filters stay as they were)
  function buildChips() {
    chips.replaceChildren();
    if (!H) return;
    themeCols();
    const list = by === 'kind' ? KINDS.map((n, k) => [n, kindCols[k], hideK, k]) : arr(H.users).map((n, u) => [n, cols[u], hideU, u]);
    for (const [name, c, set, id] of list) {
      const b = mk('button', 'hschip');
      b.type = 'button';
      b.style.setProperty('--c', c);
      b.append(mk('i'), document.createTextNode(name));
      b.setAttribute('aria-pressed', String(!set.has(id)));
      b.title = (set.has(id) ? 'Show ' : 'Hide ') + name;
      b.addEventListener('click', () => { if (set.has(id)) set.delete(id); else set.add(id); buildChips(); draw(0); });
      chips.append(b);
    }
    const hidden = by === 'kind' ? hideU.size : hideK.size;
    if (hidden) chips.append(mk('span', 'dim', '(' + plural(hidden, by === 'kind' ? 'person' : 'kind', by === 'kind' ? 'people' : 'kinds') + ' hidden)'));
  }

  // ---- sessions ----------------------------------------------------------------------------------------------------------------------------
  function buildSessions() {
    sess.replaceChildren();
    const S = arr(H.sessions);
    sessH.hidden = !S.length;
    S.forEach((s, i) => {
      const b = mk('button', '', dateShort(s.a) + ' · ' + mmss(Math.max(60, s.z - s.a)).replace(/:\d\d$/, '') + (s.z - s.a >= 3600 ? ' h' : ' min'));
      b.type = 'button';
      b.dataset.s = String(i);
      b.append(mk('span', '', plural(s.n, 'change') + ' · ' + arr(s.u).map((u) => H.users[u]).join(', ')));
      b.title = when(s.a) + ' to ' + when(s.z);
      b.addEventListener('click', () => { jump(Math.min(F.length - 1, s.f)); if (!playing) setPlaying(true); });
      sess.append(b);
    });
  }

  // ---- the summary --------------------------------------------------------------------------------------------------------------------------
  function bars(title, note, rows, total) {
    const fig = mk('figure', 'hschart');
    fig.append(mk('h3', '', title));
    if (note) fig.append(mk('p', 'dim', note));
    for (const r of rows) {
      const line = mk('div', 'hsrow');
      const nm = mk('span', 'hsname');
      nm.style.setProperty('--c', r.c);
      nm.append(mk('i'), mk('span', '', r.name));
      const bar = mk('span', 'hsbar');
      for (const seg of r.segs) {
        if (!seg.v) continue;
        const i = mk('i');
        i.style.setProperty('--c', seg.c);
        i.style.width = (seg.v / Math.max(1, total)) * 100 + '%';
        i.title = r.name + ': ' + seg.t;
        bar.append(i);
      }
      line.append(nm, bar, mk('span', 'hsval', String(r.total)));
      fig.append(line);
    }
    return fig;
  }
  function lineChart(title, ys, fmt) {
    const fig = mk('figure', 'hschart');
    fig.append(mk('h3', '', title));
    const W = 600, Hh = 120, n = ys.length, max = Math.max(1, ...ys);
    const s = svg('svg', { viewBox: '0 0 ' + W + ' ' + Hh, preserveAspectRatio: 'none', role: 'img',
      'aria-label': title + ': from ' + fmt(ys[0] || 0) + ' to ' + fmt(ys[n - 1] || 0) + ', at most ' + fmt(max) });
    const px = (i) => (n > 1 ? (i / (n - 1)) * W : 0), py = (v) => Hh - 4 - (v / max) * (Hh - 8);
    for (const q of [0.5, 1]) s.append(svg('line', { class: 'gr', x1: 0, x2: W, y1: py(max * q), y2: py(max * q) }));
    let d = '';
    ys.forEach((v, i) => { d += (i ? 'L' : 'M') + px(i).toFixed(1) + ' ' + py(v).toFixed(1); });
    s.append(svg('path', { class: 'ar', d: d + 'L' + W + ' ' + Hh + 'L0 ' + Hh + 'Z' }), svg('path', { class: 'ln', d }));
    const xh = svg('line', { class: 'xh', y1: 0, y2: Hh, x1: 0, x2: 0, visibility: 'hidden' });
    s.append(xh);
    const tip = mk('div', 'hstip');
    tip.hidden = true;
    const top = mk('div', 'hsaxis');
    top.append(mk('span', '', fmt(max) + ' at most'));
    const axis = mk('div', 'hsaxis');
    axis.append(mk('span', '', F.length ? dateShort(F[0].t) : ''), mk('span', '', F.length ? dateShort(F[F.length - 1].t) : ''));
    fig.append(top, s, axis, tip);
    const at = (e) => { const r = s.getBoundingClientRect(); return Math.max(0, Math.min(n - 1, Math.round(((e.clientX - r.left) / r.width) * (n - 1)))); };
    s.addEventListener('pointermove', (e) => {
      if (!n) return;
      const i = at(e), r = s.getBoundingClientRect(), fr = fig.getBoundingClientRect();
      xh.setAttribute('x1', px(i)); xh.setAttribute('x2', px(i)); xh.setAttribute('visibility', 'visible');
      tip.hidden = false;
      tip.textContent = fmt(ys[i]) + ' · ' + when(F[i].t);
      tip.style.left = (r.left - fr.left + (px(i) / W) * r.width) + 'px';
      tip.style.top = (r.top - fr.top + (py(ys[i]) / Hh) * r.height) + 'px';
    });
    s.addEventListener('pointerleave', () => { tip.hidden = true; xh.setAttribute('visibility', 'hidden'); });
    s.addEventListener('click', (e) => { if (n) jump(at(e)); });
    return fig;
  }
  function buildSummary() {
    sum.replaceChildren();
    if (!H || !F.length) { sumH.hidden = true; return; }
    sumH.hidden = false;
    themeCols();
    const who = arr(H.who), users = arr(H.users), S = arr(H.sessions), days = arr(H.days), last = stats[stats.length - 1];
    const takes = who.reduce((a, w) => a + (w[0] || 0), 0);
    const tiles = mk('div', 'hstiles');
    const tile = (v, k) => { const t = mk('div', 'hstile'); t.append(mk('b', '', v), mk('span', '', k)); tiles.append(t); };
    tile(String(S.length), S.length === 1 ? 'session' : 'sessions');
    tile(String(days.length), days.length === 1 ? 'day worked on' : 'days worked on');
    tile(String(H.changes), 'changes');
    tile(String(takes), takes === 1 ? 'take' : 'takes');
    tile(String(last.nt), last.nt === 1 ? 'track now' : 'tracks now');
    tile(String(last.ni), last.ni === 1 ? 'item now' : 'items now');
    tile(mmss(last.len), 'long now');
    sum.append(tiles);
    const grid = mk('div', 'hsgrid');
    // who did what: each person's changes by kind
    const totals = who.map((w) => w.slice(0, 5).reduce((a, x) => a + x, 0));
    const order = users.map((_, u) => u).filter((u) => totals[u] > 0).sort((a, z) => totals[z] - totals[a]);
    grid.append(bars('Who did what', 'Changes by kind: takes, edits, mix moves, MIDI, tempo and markers.',
      order.map((u) => ({ name: users[u], c: cols[u], total: totals[u],
        segs: [0, 1, 2, 3, 4].map((k) => ({ v: who[u][k], c: kindCols[k], t: plural(who[u][k], KIND_ONE[k], k === 2 ? 'mix moves' : k === 3 ? 'MIDI edits' : k === 4 ? 'tempo or marker changes' : null) })) })),
      Math.max(1, ...totals)));
    const tk = users.map((_, u) => u).filter((u) => who[u][0] > 0).sort((a, z) => who[z][0] - who[a][0]);
    const tfig = bars('Takes per person', tk.length ? null : 'No recorded takes yet.', tk.map((u) => ({ name: users[u], c: cols[u], total: who[u][0],
      segs: [{ v: who[u][0], c: cols[u], t: plural(who[u][0], 'take') }] })), Math.max(1, ...tk.map((u) => who[u][0])));
    grid.append(tfig);
    // the busiest days
    const dfig = mk('figure', 'hschart');
    const top3 = days.slice().sort((a, z) => z[1] - a[1]).slice(0, 3).map((d) => d[0]);
    dfig.append(mk('h3', '', 'Busiest days'), mk('p', 'dim', top3.length ? 'Most changes on ' + top3.join(', ') + '.' : ''));
    const cols3 = mk('div', 'hsdays');
    const dmax = Math.max(1, ...days.map((d) => d[1]));
    for (const [d, n] of days) {
      const b = mk('button');
      b.type = 'button';
      b.style.height = Math.max(3, (n / dmax) * 100) + '%';
      b.title = d + ': ' + plural(n, 'change');
      b.setAttribute('aria-label', d + ': ' + plural(n, 'change'));
      if (top3.includes(d)) { b.classList.add('top'); b.append(mk('em', '', d.slice(5))); }
      b.addEventListener('click', () => { let i = -1; F.forEach((f, j) => { if (dayOf(f.t) <= d) i = j; }); jump(i); });
      cols3.append(b);
    }
    const dax = mk('div', 'hsaxis');
    dax.append(mk('span', '', days.length ? days[0][0] : ''), mk('span', '', days.length ? days[days.length - 1][0] : ''));
    dfig.append(cols3, dax);
    grid.append(dfig);
    // how it grew (two charts, one scale each)
    grid.append(lineChart('Project length', stats.map((s) => s.len), mmss), lineChart('Tracks', stats.map((s) => s.nt), (v) => String(v)));
    sum.append(grid);
    // the numbers as a table
    const det = mk('details', 'hstable');
    det.append(mk('summary', '', 'Show as a table'));
    const wrap = mk('div', 'wrap'), tbl = mk('table'), hr = mk('tr');
    for (const c of ['Person', ...KINDS, 'Tracks added', 'Notes', 'First', 'Last']) hr.append(mk('th', '', c));
    tbl.append(hr);
    for (const u of users.map((_, i) => i)) {
      const w = who[u], tr = mk('tr');
      tr.append(mk('td', '', users[u]));
      for (let k = 0; k < 7; k++) tr.append(mk('td', '', String(w[k] || 0)));
      tr.append(mk('td', '', w[7] ? dayOf(w[7]) : ''), mk('td', '', w[8] ? dayOf(w[8]) : ''));
      tbl.append(tr);
    }
    wrap.append(tbl);
    det.append(wrap);
    sum.append(det);
  }

  // ---- a new hist from Live sync ------------------------------------------------------------------------------------------------------------
  function take(h) {
    const atEnd = !H || st.f >= F.length - 1, was = st.f;
    H = h;
    F = arr(h.frames);
    cols = arr(h.users).map((_, u) => (h.cols || [])[u] || SPARE[u % SPARE.length]);
    places = arr(h.tracks).map((t) => (t[1] >= 0 ? t[1] : null));
    // per frame: tracks, items, the song's length, changes so far (one pass; a few hundred frames)
    reset();
    stats = [];
    let done = 0;
    for (let i = 0; i < F.length; i++) { apply(i); done += F[i].n; stats.push({ nt: st.tracks.size, ni: itemsNow(), nc: compNow(), len: songLen(), done }); }
    reset();
    seek(atEnd ? F.length - 1 : Math.min(was, F.length - 1));
    range.max = String(Math.max(0, F.length - 1));
    const rd = h.read || {}, ln = h.lengths || {};
    said.textContent = !rd.done ? 'Reading the room’s history: ' + (rd.got || 0) + ' of ' + (rd.of || '?') + ' changes so far.'
      : (ln.need && ln.have < ln.need) ? 'Reading item lengths: ' + ln.have + ' of ' + ln.need + ' (items not read yet show their last known length).' : '';
    buildChips();
    buildSessions();
    buildSummary();
    label();
    draw(0);
  }

  let shown = false, last = null;
  const want = (on) => { if (on !== false && !(shown && !document.hidden)) return; ssTabs.act('history', { want: on !== false }).catch(() => {}); };
  setInterval(want, 10000);
  document.addEventListener('visibilitychange', () => { if (shown) want(!document.hidden); });
  function onState() {
    const T = ssTabs.topics;
    if (!shown || !T.hist || T.hist === last) return;
    last = T.hist;
    take(T.hist);
  }
  ssTabs.add('history', 'History', page, (on) => {
    shown = on;
    want(on);
    if (!on) { setPlaying(false); return; }
    setBy(by);
    last = null;
    onState();
    draw(0);
  });
  addEventListener('ss-state', onState);
  addEventListener('ss-tabs', onState);
  addEventListener('resize', () => { if (shown && !playing) draw(0); });
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => { if (shown) { buildChips(); buildSummary(); draw(0); } });
  new MutationObserver(() => { if (shown) { buildChips(); buildSummary(); draw(0); } }).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });
})();

// History > Changes, Versions and Mixes (rt-ui3: docs/rt/ui-web-plan.md 2.5): the panel's Restore and Mixes pages for any page. Changes: every
// change newest first with filters; open one for Go to it, Undo this change, Restore to here (the whole project, or chosen tracks). Versions:
// Save this version, the saved versions (Restore to one), Open it as it was before StudioSync, kept automation. Mixes: render, stems, the idle
// computers, credits, template, a copy outside, A/B. Reads "hchanges" (lib/webrestore.lua) and "hmixes" (lib/webmixes.lua); asks with
// { topic: "history", changes | mixes }. Nothing that changes the project goes on one press: Live sync answers with what would change, shown
// here, and only "Yes" sends it on (with the ask's id and confirm), on a phone too. What opens or plays in REAPER shows only on this computer.
// Names go in as text, never HTML. GPL-3.0-or-later. (James, rt-ui3)
(() => {
  if (!window.ssTabs) return;
  const mk = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const btn = (text, cls) => { const b = mk('button', cls, text); b.type = 'button'; return b; };
  const arr = (x) => (Array.isArray(x) ? x : []);
  const when = (t) => (t ? new Date(t * 1000).toLocaleString([], { weekday: 'short', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' }) : '');
  const mmss = (s) => { s = Math.max(0, Math.round(s || 0)); return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0'); };
  const HERE = !window.ssEnv || window.ssEnv.where !== 'remote'; // (in REAPER or a browser on this computer: what opens or plays in REAPER)
  const saids = [];
  const said = () => { const p = mk('p', 'hcsaid'); p.setAttribute('role', 'status'); saids.push(p); return p; };
  const act = (o) => ssTabs.act('history', o).catch(() => { for (const p of saids) p.textContent = 'Live sync didn’t answer: is it running?'; });
  const ch = (o) => act({ changes: o });
  let M = {}, X = {}, shownC = false, shownV = false, shownM = false;

  // ---- the confirm: what would change, from Live sync, under the row it's for -------------------------------------------------------------
  const ask = mk('div', 'hcask');
  ask.setAttribute('role', 'alertdialog');
  ask.setAttribute('aria-label', 'Are you sure?');
  ask.hidden = true;
  const askWords = mk('p');
  const yes = btn('Yes, do it', 'hcyes'), no = btn('Not now');
  ask.append(askWords, yes, no);
  let asked = null, lastAsk = null; // (what this page asked for, and the last ask shown: a stale one never shows)
  function askFor(o, under) { asked = o; ask.hidden = true; under.append(ask); ch(o); }
  yes.addEventListener('click', () => { const a = M.ask; ask.hidden = true; if (a) ch({ yes: a.id, confirm: true }); });
  no.addEventListener('click', () => { ask.hidden = true; asked = null; });
  function showAsk() {
    const a = M.ask;
    if (a && asked && a.id !== lastAsk) { lastAsk = a.id; asked = null; askWords.textContent = a.words || ''; yes.disabled = !a.n; ask.hidden = false; yes.focus(); }
    if (!a) ask.hidden = true;
  }
  // chosen tracks for a restore: a checkbox each, from the project now
  function trackPicker(go) {
    const box = mk('div', 'hctracks');
    for (const [oid, name] of arr(M.tracks_now)) {
      const l = mk('label', 'hhtrack'), c = mk('input');
      c.type = 'checkbox'; c.value = oid;
      l.append(c, document.createTextNode(' ' + (name || '(unnamed)')));
      box.append(l);
    }
    const check = btn('Check what changes');
    check.addEventListener('click', () => {
      const tracks = [...box.querySelectorAll('input:checked')].map((i) => i.value);
      if (!tracks.length) { cSaid.textContent = vSaid.textContent = 'Tick the tracks to put back first.'; return; }
      go(tracks);
    });
    box.append(check);
    return box;
  }
  // a row's restores: the whole project, or chosen tracks, to here (o: { to: change id } or { file: saved version })
  function restoreButtons(row, o, old) {
    const whole = btn('Restore the whole project to here'), some = btn('Restore chosen tracks to here…');
    whole.disabled = some.disabled = !!old;
    if (!M.driver) { whole.disabled = true; whole.title = 'Only the person in control can restore the whole project: ask them, or take control.'; }
    if (old) whole.title = some.title = 'This version is older than every change kept in History, so it can’t be rebuilt from it.';
    whole.addEventListener('click', () => askFor({ restore: o }, row));
    some.addEventListener('click', () => {
      const was = row.querySelector('.hctracks');
      if (was) { was.remove(); return; }
      row.append(trackPicker((tracks) => askFor({ restore: Object.assign({ tracks }, o) }, row)));
    });
    return [whole, some];
  }
  // a row's Open in side room / Fork from here (o as restoreButtons'): a new room put back to that point, nobody's work touched. It opens in
  // REAPER, so only on this computer (rt-chathist)
  function openButtons(o, old) {
    if (!HERE) return [];
    const look = btn('Open in side room'), fork = btn('Fork from here…');
    look.title = 'Opens the project as it was then in a new side room, to check it’s the right one. Nothing changes for anyone else.';
    fork.title = 'A fork of the project as it was then: a side room of its own to try another arrangement. It shares the recordings (nothing copied); bring back what works from Rooms, or adopt it.';
    look.disabled = fork.disabled = !!old;
    look.addEventListener('click', () => ch({ open: o }));
    fork.addEventListener('click', () => { const n = prompt('Name of the fork'); if (n && n.trim()) ch({ open: Object.assign({ fork: n.trim() }, o) }); });
    return [look, fork];
  }
  function options(sel, list, first, cur) {
    const sig = JSON.stringify(list);
    if (sel.dataset.sig !== sig) {
      sel.dataset.sig = sig;
      sel.replaceChildren(...[first, ...list].map(([v, t]) => { const o = mk('option', '', t); o.value = String(v); return o; }));
    }
    sel.value = String(cur);
  }
  // (the confirm stays under the row it's for when the list is drawn again: shown, or waiting for Live sync's answer)
  const keepAsk = (page) => (!ask.hidden || !!asked) && page.contains(ask);

  // ---- Changes --------------------------------------------------------------------------------------------------------------------------
  const cPage = mk('section', 'sspage hchanges');
  cPage.setAttribute('aria-label', 'Changes');
  const fWho = mk('select'), fKind = mk('select'), fTrack = mk('select'), fText = mk('input');
  fWho.setAttribute('aria-label', 'Only this person’s changes');
  fKind.setAttribute('aria-label', 'Only this kind of change');
  fTrack.setAttribute('aria-label', 'Only changes on this track');
  fText.type = 'search'; fText.placeholder = 'words in it'; fText.maxLength = 80;
  fText.setAttribute('aria-label', 'Only changes with these words');
  const fClear = btn('Clear filters');
  fClear.hidden = true;
  const fSince = mk('input'), fSinceL = mk('label', 'hhopt');
  fSince.type = 'checkbox';
  fSinceL.append(fSince, document.createTextNode(' Since I was last here'));
  fSinceL.title = 'Only what the others changed since this computer last had this room open';
  const filters = mk('div', 'hcfilters');
  filters.append(fWho, fKind, fTrack, fText, fSinceL, fClear);
  const cWarm = mk('p', 'dim'), cList = mk('ul', 'hclist'), cMore = mk('p', 'dim');
  const cSaid = said();
  cPage.append(mk('h2', '', 'Changes'), mk('p', 'dim hsnote', 'Every change, newest first. Click one to undo it or restore to it: that goes to the others as a new change, so it can be taken back the same way.'),
    filters, cSaid, cWarm, cList, cMore);
  let F = { who: '', kind: 1, track: '', text: '' };
  const want = () => { if ((shownC || shownV) && !document.hidden) ch({ want: true, filter: F }); };
  function setFilter() {
    F = { who: fWho.value, kind: parseInt(fKind.value, 10) || 1, track: fTrack.value, text: fText.value.trim(), since: fSince.checked || undefined };
    fClear.hidden = !(F.who || F.kind > 1 || F.track || F.text || F.since); want();
    drawChanges(); // (the since grouping follows the box at once, before Live sync's answer)
  }
  for (const s of [fWho, fKind, fTrack, fSince]) s.addEventListener('change', setFilter);
  let tTimer = 0;
  fText.addEventListener('input', () => { clearTimeout(tTimer); tTimer = setTimeout(setFilter, 400); });
  fClear.addEventListener('click', () => { fWho.value = ''; fKind.value = '1'; fTrack.value = ''; fText.value = ''; fSince.checked = false; setFilter(); });
  let openRow = null; // (the change whose options show: one at a time, by its id)
  function changeRow(r, keep) {
    const li = mk('li', 'hcrow' + (r.tint ? ' hc' + r.tint : ''));
    const head = btn('', 'hchead');
    head.setAttribute('aria-expanded', String(openRow === r.id));
    head.append(mk('span', 'hctime', when(r.t)), mk('b', '', (r.who || '?') + ': '), mk('span', '', r.words + (r.n ? ' (' + r.n + ' changes at that moment, undone together)' : '')));
    head.addEventListener('click', () => { openRow = openRow === r.id ? null : r.id; drawChanges(); });
    li.append(head);
    if (openRow === r.id) {
      const row = mk('div', 'hcopts');
      if (HERE && r.undo) { const go = btn('Go to it'); go.title = 'Selects what this changed in REAPER, scrolls to it and flashes it.'; go.addEventListener('click', () => ch({ go: r.id })); row.append(go); }
      const undo = btn('Undo this change');
      undo.disabled = !r.undo;
      undo.title = r.undo ? 'Undo only this change (and what was made with it). Everything else stays.' : 'This kind of change (tempo, a handover, a note) isn’t undone on its own: restore the whole project to here instead.';
      undo.addEventListener('click', () => askFor({ undo: r.id }, row));
      row.append(undo, ...restoreButtons(row, { to: r.id }), ...openButtons({ to: r.id }));
      if (keep) row.append(ask);
      li.append(row);
    }
    return li;
  }
  function drawChanges() {
    if (!shownC) return;
    options(fWho, arr(M.users).map((u) => [u, u]), ['', 'Everyone'], F.who);
    options(fKind, arr(M.kinds).slice(1).map((k, i) => [i + 2, k]), [1, arr(M.kinds)[0] || 'Every kind'], F.kind);
    options(fTrack, arr(M.tracks).map((t) => [t, t]), ['', 'Every track'], F.track);
    fSince.disabled = !M.since && !F.since;
    fSinceL.title = M.since ? 'Only what the others changed since this computer last had this room open (' + when(M.since) + ')' : 'This computer hasn’t had this room open before.';
    cWarm.textContent = M.warm ? 'Reading the history: ' + (M.warm.read || 0) + ' of ' + (M.warm.total || '?') + ' changes…' : '';
    const keep = keepAsk(cPage);
    if (F.since && arr(M.rows).length) { // (since I was last here: grouped by person, the one with the newest change first, as the panel's away list. rt-c7)
      const by = new Map();
      for (const r of arr(M.rows)) { const w = r.who || '?'; if (!by.has(w)) by.set(w, []); by.get(w).push(r); }
      const out = [];
      for (const [w, rs] of by) {
        out.push(mk('li', 'hcgroup', w + ': ' + rs.length + (rs.length === 1 ? ' change' : ' changes')));
        for (const r of rs) out.push(changeRow(r, keep));
      }
      cList.replaceChildren(...out);
    } else cList.replaceChildren(...arr(M.rows).map((r) => changeRow(r, keep)));
    const filtered = F.who || F.kind > 1 || F.track || F.text || F.since;
    cMore.textContent = M.more ? M.more + ' older change(s) match too: narrow the filters to see them.'
      : (!M.warm && !arr(M.rows).length ? (filtered ? 'Nothing matches.' : 'Nothing has happened in this room yet: every change anyone makes shows here, with a way back.') : '');
    cSaid.textContent = M.said || '';
  }

  // ---- Versions -------------------------------------------------------------------------------------------------------------------------
  const vPage = mk('section', 'sspage hversions');
  vPage.setAttribute('aria-label', 'Versions');
  const vName = mk('input'), vKeep = mk('input'), vSave = btn('Save this version', 'hcyes');
  vName.type = 'text'; vName.maxLength = 80; vName.placeholder = 'name this version (e.g. “chorus with double guitars”)';
  vName.setAttribute('aria-label', 'Name of the version');
  vKeep.type = 'checkbox';
  const vKeepL = mk('label', 'hhopt');
  vKeepL.append(vKeep, document.createTextNode(' Save permanently'));
  vKeepL.title = 'Never trimmed, and the project goes to your cloud drive too if you use it.';
  const vRow = mk('div', 'hcfilters');
  vRow.append(vName, vSave, vKeepL);
  const vBefore = btn('Open it as it was before StudioSync');
  vBefore.title = 'Opens the copy saved when this project was first published, in a new tab in REAPER (it isn’t shared).';
  vBefore.hidden = true;
  const vList = mk('ul', 'hclist'), kBox = mk('div', 'hckept');
  const vSaid = said();
  const vRecap = mk('details', 'hcrecap'); // (the last session in a few lines: lib/recap.lua)
  vRecap.hidden = true;
  vPage.append(mk('h2', '', 'Versions'), vRecap, vRow, vSaid, vBefore, vList, mk('p', 'dim', 'Render, stems, credits, templates and A/B: Mixes.'), kBox);
  vSave.addEventListener('click', () => { ch({ save: { label: vName.value.trim(), keep: vKeep.checked } }); vName.value = ''; });
  vBefore.addEventListener('click', () => ch({ before: true }));
  let openVer = null;
  function drawVersions() {
    if (!shownV) return;
    vBefore.hidden = !(HERE && M.before);
    const rc = M.recap;
    vRecap.hidden = !rc;
    if (rc && vRecap.dataset.sig !== JSON.stringify(rc)) {
      vRecap.dataset.sig = JSON.stringify(rc);
      const ul = mk('ul');
      for (const l of arr(rc.lines)) { const li = mk('li', String(l).startsWith('  ') ? 'hcsub' : '', String(l).trim()); ul.append(li); }
      vRecap.replaceChildren(mk('summary', '', 'Last session: ' + when(rc.t) + ' (as ' + (rc.by || '?') + ' saw it)'), ul);
    }
    const keep = keepAsk(vPage);
    vList.replaceChildren(...arr(M.versions).map((v) => {
      const li = mk('li', 'hcrow' + (v.keep ? ' hcback' : ''));
      const head = btn('', 'hchead');
      head.setAttribute('aria-expanded', String(openVer === v.file));
      head.append(mk('span', 'hctime', when(v.t)), mk('b', '', (v.by || '?') + ': '),
        mk('span', '', (v.label || v.file) + (v.keep ? ' (kept)' : '') + (v.behind ? ' · saved while still catching up: restores by time' : '') + (v.takes ? ' · ' + v.takes + ' takes' : '')));
      head.addEventListener('click', () => { openVer = openVer === v.file ? null : v.file; drawVersions(); });
      li.append(head);
      if (openVer === v.file) {
        const row = mk('div', 'hcopts');
        row.append(...restoreButtons(row, { file: v.file }, v.old), ...openButtons({ file: v.file }, v.old));
        if (keep && ask.parentNode !== vPage) row.append(ask);
        li.append(row);
      }
      return li;
    }));
    if (!arr(M.versions).length) vList.append(mk('li', 'dim', 'None yet. Every handover saves one by itself.'));
    kBox.replaceChildren();
    if (arr(M.kept).length) {
      kBox.append(mk('h3', '', 'Kept automation'), mk('p', 'dim', 'Automation of yours that wasn’t sent (it wasn’t yours to change then).'));
      for (const k of M.kept) {
        const row = mk('div', 'hcopts');
        const back = btn('Put mine back'), go = btn('Let it go');
        back.disabled = !k.here;
        back.title = k.here ? 'Puts your automation back on the track; if it’s yours to change now, it goes to the others like any change.' : 'Its track isn’t in this project.';
        back.addEventListener('click', () => ch({ putback: k.id }));
        go.addEventListener('click', () => askFor({ letgo: k.id }, vPage)); // (under the list: these rows are drawn again on every update)
        row.append(mk('span', '', k.name + ' · ' + when(k.t) + (k.back ? ' · put back' : '')), back, go);
        kBox.append(row);
      }
    }
    vSaid.textContent = M.said || '';
  }

  // ---- Mixes ----------------------------------------------------------------------------------------------------------------------------
  const mPage = mk('section', 'sspage hmixes');
  mPage.setAttribute('aria-label', 'Mixes');
  const mx = (o) => act({ mixes: o });
  const bRender = btn('Render current mix'), bStems = btn('Export stems'), bDry = btn('Dry stems');
  bRender.title = 'Opens REAPER’s Render window set up for the studio: the whole project as your master has it, 24-bit WAV, with a safety limiter, into the shared folder’s mixes/.';
  bStems.title = 'Opens REAPER’s Render window set up for stems: one file per shared track, all starting together, into the shared folder’s stems/.';
  bDry.title = 'The same, without each track’s effects (instruments still play): what a mixer usually asks for.';
  const bTrack = btn('Render stems: each track'), bFolder = btn('each folder'), bHub = btn('Render mix on the hub');
  const selBox = mk('input'), selL = mk('label', 'hhopt');
  selBox.type = 'checkbox';
  selL.append(selBox, document.createTextNode(' Time selection only'));
  const bLine = mk('p', 'dim');
  const bCredits = btn('Credits draft'), tName = mk('input'), bTemplate = btn('Save as studio template'), bCopy = btn('Save a copy outside the studio');
  const wavBox = mk('input'), wavL = mk('label', 'hhopt');
  tName.type = 'text'; tName.maxLength = 80; tName.placeholder = 'template name';
  tName.setAttribute('aria-label', 'Template name');
  wavBox.type = 'checkbox';
  wavL.append(wavBox, document.createTextNode(' With WAV files'));
  bCredits.title = 'Who started which tracks, recorded which takes and made which changes: a draft to agree the splits on, written to the shared folder (credits.txt).';
  bTemplate.title = 'This project’s tracks, routing, plug-ins, colours and tempo, without its recordings: everyone in the studio can start a new project from it.';
  bCopy.title = 'A plain REAPER project in a folder you pick, with every file it uses, that opens anywhere with no StudioSync. Nothing in the studio changes.';
  const abA = mk('select'), abB = mk('select'), playA = btn('Play A'), playB = btn('Play B'), abStop = btn('Stop'), abPos = mk('span', 'hswhen');
  abA.setAttribute('aria-label', 'Mix A');
  abB.setAttribute('aria-label', 'Mix B');
  const abNote = mk('p', 'dim'), mList = mk('ul', 'hclist'), sList = mk('ul', 'hclist');
  const mSaid = said();
  const row = (here, ...els) => { const d = mk('div', 'hcfilters'); d.append(...els); if (here && !HERE) d.hidden = true; return d; };
  const abBox = row(true, abA, abB, playA, playB, abStop, abPos);
  // client review links (lib/review.lua, the panel's Mixes): a folder in the studio's cloud copy with a mix, the band's notes and a comments
  // file; its comments come into Notes. Made and looked at on this computer (rt-chathist)
  const rvMix = mk('select'), rvMake = btn('Make a client link'), rvNote = mk('p', 'dim'), rvList = mk('ul', 'hclist');
  rvMix.setAttribute('aria-label', 'The mix the client hears');
  rvMake.title = 'A folder in the studio’s cloud copy with this mix, the band’s notes and a comments file, for someone outside the studio to listen and comment. You share that folder from the cloud service; their comments come into Notes here.';
  const rvBox = row(true, rvMix, rvMake);
  rvMake.addEventListener('click', () => { if (rvMix.value) mx({ review: { make: rvMix.value } }); else mSaid.textContent = 'Pick the mix the client hears.'; });
  mPage.append(mk('h2', '', 'Mixes'), mSaid, row(true, bRender, bStems, bDry),
    mk('h3', '', 'On the idle computers'), mk('p', 'dim hsnote', 'Each in a hidden background REAPER, never in anyone’s working session, never while they record, into the shared folder.'),
    row(false, bTrack, bFolder, bHub, selL), bLine,
    mk('h3', '', 'Finishing up'), row(false, bCredits, tName, bTemplate), row(true, bCopy, wavL),
    mk('h3', '', 'Compare two mixes (A/B)'), abNote, abBox,
    mk('h3', '', 'Client review links'), rvNote, rvBox, rvList,
    mk('h3', '', 'Every mix'), mList, mk('h3', '', 'Stems'), sList);
  bRender.addEventListener('click', () => mx({ render: true }));
  bStems.addEventListener('click', () => mx({ stems: { dry: false } }));
  bDry.addEventListener('click', () => mx({ stems: { dry: true } }));
  for (const [b, what] of [[bTrack, 'track'], [bFolder, 'folder'], [bHub, 'mix']]) b.addEventListener('click', () => mx({ bounce: { what, sel: selBox.checked } }));
  bCredits.addEventListener('click', () => mx({ credits: true }));
  bTemplate.addEventListener('click', () => { if (!tName.value.trim()) { mSaid.textContent = 'Give the template a name.'; return; } mx({ template: { name: tName.value.trim() } }); });
  bCopy.addEventListener('click', () => mx({ copy: { wav: wavBox.checked } }));
  playA.addEventListener('click', () => mx({ ab: { play: 'a', a: abA.value, b: abB.value } }));
  playB.addEventListener('click', () => mx({ ab: { play: 'b', a: abA.value, b: abB.value } }));
  abStop.addEventListener('click', () => mx({ ab: { stop: true } }));
  function drawMixes() {
    if (!shownM) return;
    const mixes = arr(X.mixes), ab = X.ab || {};
    for (const [sel, cur, dflt] of [[abA, ab.a, mixes[1]], [abB, ab.b, mixes[0]]]) options(sel, mixes.map((m) => [m.name, m.name]), ['', '(pick a mix)'], sel.value || cur || (dflt && dflt.name) || '');
    abBox.hidden = !(HERE && X.sws && mixes.length >= 2);
    abNote.textContent = !HERE ? 'A/B plays through REAPER on the studio’s computer: compare there.' : !X.sws ? 'Comparing mixes needs SWS (Extensions > ReaPack, or sws-extension.org).'
      : mixes.length < 2 ? 'Render the mix at least twice (Render current mix) to compare two.' : 'Each plays at the same loudness, from where the other was, through REAPER.';
    playA.setAttribute('aria-pressed', String(ab.play === 'a' && !!ab.on));
    playB.setAttribute('aria-pressed', String(ab.play === 'b' && !!ab.on));
    abPos.textContent = ab.play ? mmss(ab.pos) + (ab.len ? ' / ' + mmss(ab.len) : '') : '';
    bLine.textContent = X.bounce || '';
    const rv = X.review || {};
    options(rvMix, mixes.map((m) => [m.name, m.name]), ['', '(the mix the client hears)'], rvMix.value || '');
    rvBox.hidden = !(HERE && rv.cloud && mixes.length);
    rvNote.textContent = !HERE ? 'Client links are made and checked on the studio’s computer.' : !X.review ? '' : !rv.cloud ? 'A client link lives in the studio’s cloud folder, and this computer has none (Settings > Options).'
      : !mixes.length ? 'No mixes yet: Render current mix first.' : '';
    rvList.replaceChildren(...arr(rv.links).map((l) => {
      const li = mk('li', 'hcrow');
      li.append(mk('span', '', l.mix + ', by ' + l.by + ', ' + l.from + ' '));
      if (HERE) {
        const of = btn('Open folder'), look = btn('Look for comments');
        of.addEventListener('click', () => mx({ review: { open: l.name } }));
        look.disabled = !l.mine;
        look.title = l.mine ? 'Brings the client’s new comments into Notes' : l.by + ' made this link: their StudioSync brings its comments in.';
        look.addEventListener('click', () => mx({ review: { check: l.name } }));
        li.append(of, look);
      }
      return li;
    }));
    if (X.review && !arr(rv.links).length) rvList.append(mk('li', 'dim', 'None yet.'));
    const line = (r) => { const li = mk('li', 'hcrow'); li.append(mk('span', 'hctime', when(r.t)), mk('b', '', (r.who || '?') + ': '), mk('span', '', r.name)); return li; };
    mList.replaceChildren(...(mixes.length ? mixes.map(line) : [mk('li', 'dim', 'No mixes yet.')]));
    sList.replaceChildren(...(arr(X.stems).length ? X.stems.map(line) : [mk('li', 'dim', 'No stems yet.')]));
    mSaid.textContent = X.said || '';
  }

  // ---- the topics, and saying "I'm looking" ------------------------------------------------------------------------------------------------
  const wantM = () => { if (shownM && !document.hidden) mx({ want: true }); };
  setInterval(() => { want(); wantM(); }, 10000);
  document.addEventListener('visibilitychange', () => { want(); wantM(); });
  // the Project page's Restore this… (or a REAPER action) names a saved version: its row opens here, once per nav, fresh ones only (as tabs.js's)
  let navSeen = null;
  function navVersion(n) {
    if (!n || n.id === navSeen || typeof n.version !== 'string') return;
    navSeen = n.id;
    const E = window.ssEnv || {};
    if (E.where !== 'reaper' || E.pop || Math.abs(Date.now() / 1000 - n.at) > 5) return;
    openVer = n.version;
    drawVersions();
    const row = [...vList.querySelectorAll('.hchead')].find((h) => h.getAttribute('aria-expanded') === 'true');
    if (row) row.scrollIntoView({ block: 'center' });
  }
  function onState() {
    const T = ssTabs.topics;
    navVersion(T.nav);
    if (T.hchanges && T.hchanges !== M) { M = T.hchanges; drawChanges(); drawVersions(); showAsk(); }
    if (T.hmixes && T.hmixes !== X) { X = T.hmixes; drawMixes(); }
  }
  addEventListener('ss-state', onState);
  addEventListener('ss-tabs', onState);
  onState(); // (a snapshot that came before this file ran: tabs.js kept it)
  ssTabs.sub('history', 'changes', 'Changes', cPage, (on) => { shownC = on; if (on) { want(); drawChanges(); } else if (!shownV) ch({ want: false }); });
  ssTabs.sub('history', 'versions', 'Versions', vPage, (on) => { shownV = on; if (on) { want(); drawVersions(); } else if (!shownC) ch({ want: false }); });
  ssTabs.sub('history', 'mixes', 'Mixes', mPage, (on) => { shownM = on; if (on) { wantM(); drawMixes(); } else mx({ want: false }); });
})();
