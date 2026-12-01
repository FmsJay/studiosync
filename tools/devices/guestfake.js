// tools/devices/guestfake.js: a fake microphone for StudioSync's guest page, and a driver that runs the page by itself (rt-l7,
// docs/rt/rt-l7.md). GPL-3.0-or-later. Injected before the page's own scripts (Playwright add_init_script). Test-only: never on a real page.
//  * getUserMedia never reaches a device: it answers a MediaStream made in the page's own AudioContext from what the page PLAYS (the
//    session mix, or the loopback test's clicks), through a 20 ms delay and a gain: a "cable from the output to the input" with nothing
//    physical in it. A request for video, or one before the page has an AudioContext, is refused (NotAllowedError).
//  * Nothing reaches the speaker: the guest worklet's connection to the destination goes through a gain of 0 instead.
//  * A tap on what the page plays: per block the level of window.__l7 hz (Goertzel) and the RMS, kept as the loudest per second.
//  * window.__l7.run(plan): Join, the loopback test, a take started once the host plays (it stops when the host stops, as the page does),
//    and a log of what the page shows, so the page can run while the phone is off the tailnet and nobody is attached to it.
//  window.__l7.dump() -> { log, hear, stats, gum, real_gum } (log rows: [ms since injected, what, value])
'use strict';
(() => {
  if (window.__l7) return;
  const L = { t0: Date.now(), log: [], hear: [], stats: null, gum: 0, loops: new Map(), hz: 1000, loopGain: 300, delay: 0.02, cur: null };
  window.__l7 = L;
  const log = (what, v) => { L.log.push([Date.now() - L.t0, what, v === undefined ? null : v]); if (L.log.length > 3000) L.log.splice(0, 1000); };
  const origConnect = AudioNode.prototype.connect;

  function loopFor(ctx) {
    let o = L.loops.get(ctx);
    if (o) return o;
    const d = ctx.createDelay(1); d.delayTime.value = L.delay;
    const g = ctx.createGain(); g.gain.value = L.loopGain;
    const dst = ctx.createMediaStreamDestination();
    origConnect.call(d, g); origConnect.call(g, dst);
    const mute = ctx.createGain(); mute.gain.value = 0;
    origConnect.call(mute, ctx.destination);
    const sp = ctx.createScriptProcessor(2048, 2, 1);
    sp.onaudioprocess = (e) => {
      const x = e.inputBuffer.getChannelData(0), n = x.length, w = 2 * Math.PI * L.hz / ctx.sampleRate, c = 2 * Math.cos(w);
      let s1 = 0, s2 = 0, ss = 0;
      for (let i = 0; i < n; i++) { const s0 = x[i] + c * s1 - s2; s2 = s1; s1 = s0; ss += x[i] * x[i]; }
      const amp = 2 * Math.sqrt(Math.max(0, s1 * s1 + s2 * s2 - c * s1 * s2)) / n;
      const sec = Math.floor((Date.now() - L.t0) / 1000), db = (v) => Math.round(20 * Math.log10(Math.max(v, 1e-9)) * 10) / 10;
      if (!L.cur || L.cur[0] !== sec) { if (L.cur) { L.hear.push(L.cur); if (L.hear.length > 1200) L.hear.splice(0, 300); } L.cur = [sec, -180, -180]; }
      L.cur[1] = Math.max(L.cur[1], db(amp)); L.cur[2] = Math.max(L.cur[2], db(Math.sqrt(ss / n)));
    };
    origConnect.call(sp, mute);
    o = { d, g, dst, mute, sp };
    L.loops.set(ctx, o);
    log('loop', { rate: ctx.sampleRate, gain: L.loopGain, delay: L.delay, hz: L.hz });
    return o;
  }
  if (navigator.mediaDevices) {
    navigator.mediaDevices.getUserMedia = async (c) => {
      L.gum++;
      log('getUserMedia', c && c.video ? 'video asked: refused' : 'audio: the fake cable');
      const ctx = window.ssGuest && window.ssGuest.S && window.ssGuest.S.ctx;
      if (!c || c.video || !c.audio || !ctx) throw new DOMException('rt-l7: no camera and no real microphone here', 'NotAllowedError');
      return loopFor(ctx).dst.stream;
    };
  }
  AudioNode.prototype.connect = function (dest, ...rest) {
    if (dest instanceof AudioDestinationNode && window.AudioWorkletNode && this instanceof AudioWorkletNode) {
      const o = loopFor(this.context);
      origConnect.call(this, o.d);
      origConnect.call(this, o.sp);
      return origConnect.call(this, o.mute); // (silent: nothing out of the phone's speaker)
    }
    return origConnect.call(this, dest, ...rest);
  };

  const $ = (id) => document.getElementById(id);
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  async function until(fn, ms, every = 250) {
    const end = Date.now() + ms;
    while (Date.now() < end) { try { const v = fn(); if (v) return v; } catch (e) { /* not yet */ } await sleep(every); }
    return null;
  }
  function watch() { // (every change of what the page shows, logged)
    for (const id of ['conn', 'msg', 'said', 'rt', 'pos']) {
      const el = $(id);
      if (!el) continue;
      let was = el.textContent;
      log(id, id === 'pos' ? undefined : was);
      new MutationObserver(() => { const t = el.textContent; if (t !== was) { was = t; if (id !== 'pos') log(id, t); } }).observe(el, { childList: true, characterData: true, subtree: true });
    }
    setInterval(() => {
      const S = window.ssGuest && window.ssGuest.S;
      if (S && S.node) S.node.port.postMessage({ stats: true });
    }, 2000);
  }
  function statsHook(S) {
    if (!S.node || S.node.__l7) return;
    S.node.__l7 = true;
    S.node.port.addEventListener('message', (e) => { if (e.data && e.data.stats) L.stats = Object.assign({ at: Date.now() - L.t0 }, e.data.stats); });
  }
  L.run = async (plan) => {
    plan = plan || {};
    L.plan = plan;
    if (plan.hz) L.hz = plan.hz;
    if (plan.loop_gain) L.loopGain = plan.loop_gain;
    if (plan.cable_s != null) L.delay = plan.cable_s;
    watch();
    log('armed', plan);
    await sleep((plan.delay_s || 0) * 1000);
    const S = window.ssGuest.S;
    log('online', navigator.onLine);
    $('join').click();
    log('join pressed');
    const live = await until(() => $('conn').textContent === 'live', (plan.live_s || 45) * 1000);
    log('live', !!live);
    if (!live) return log('stop', 'never live');
    statsHook(S);
    log('ctx', { state: S.ctx && S.ctx.state, rate: S.ctx && S.ctx.sampleRate, outlat: S.ctx && S.ctx.outputLatency });
    if (plan.loop_test) {
      $('test').click();
      await sleep(6000);
      log('round trip', $('rt').textContent);
    }
    log('ready to record');
    const playing = await until(() => S.topic && S.topic.playing, (plan.play_wait_s || 120) * 1000);
    if (!playing) return log('stop', 'the host never played');
    await sleep((plan.rec_after_s || 1) * 1000);
    $('rec').click();
    log('take started');
    const done = await until(() => !S.rec, (plan.take_max_s || 90) * 1000);
    log('take stopped', !!done);
    log('done');
  };
  L.dump = () => { const h = L.cur ? L.hear.concat([L.cur]) : L.hear; return { log: L.log, hear: h, stats: L.stats, gum: L.gum, now: Date.now() - L.t0 }; };
})();
