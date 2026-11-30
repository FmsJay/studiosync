// StudioSync's web UI: the state from /api/events (Server-Sent Events; /api/state every 2 s where there's no EventSource), handed to the
// other files as an 'ss-state' event (chat.js sends the chat to /api/action). Everything a bandmate wrote goes in as text (textContent),
// never as HTML. GPL-3.0-or-later.
'use strict';
const $ = (id) => document.getElementById(id);
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };

// (the header's own parts, light / dark, Dock / Undock and Studio > Project > Room, are shell.js's: rt-ui1)
function conn(text, cls) { const c = $('conn'); c.textContent = text; c.className = 'conn ' + (cls || ''); }
function mmss(s) { const m = Math.floor(s / 60), r = Math.floor(s % 60); return m + ':' + String(r).padStart(2, '0'); }

// (Who's here, the claims and the asks on them are Session's now: play.js draws them from the presence and session topics. rt-ui6)

// (the chat itself, its scopes, to-dos and links: chat.js)
// The pill: "live" only while a Live sync answers for the project in front (env.front.live); with no studio project in front Autostart
// answers the page (rt-ui2's lobby), and that's no sync. (rt-c6)
let frontLive = null;
function pillOf(engine, live) {
  if (!engine) return ['Live sync isn’t running', 'bad'];
  return live === false ? ['Sync off: no studio project open here', ''] : ['live', 'ok'];
}
function show(s) {
  if (!s) return;
  const t = s.topics || {};
  if ('env' in t) frontLive = !!(t.env && t.env.front && t.env.front.live);
  const p = pillOf(s.engine, frontLive);
  conn(p[0], p[1]);
  dispatchEvent(new CustomEvent('ss-state', { detail: s })); // (call.js, daw.js, tabs.js and the pages read the same snapshot; after the first, the stream sends only changed topics)
}

// One event stream per browser (rt-c6, docs/rt/rt-c6.md). Chromium keeps at most six connections to a host, and a page holding its own stream
// made a seventh page of one browser hang (rt-ui9, rt-uifix1). So this browser's pages elect one with a Web Lock (held while that page lives):
// it keeps the stream, merges what comes (all) and hands each message to the others over a BroadcastChannel; a page that arrives asks it for
// everything so far ("hi"). When that page goes its lock passes to another, which opens the stream afresh (the server's first message is
// everything). A page that hears nothing from it for SOLO_AFTER (a frozen page) opens a stream of its own. No Web Locks or BroadcastChannel:
// a stream per page, as before.
const ssStream = window.ssStream = { shared: false, leader: false, own: false, n: 0 };
if (window.EventSource && window.BroadcastChannel && navigator.locks && typeof navigator.locks.request === 'function') {
  ssStream.shared = true;
  const SOLO_AFTER = 25000, PING_EVERY = 8000;
  const ch = new BroadcastChannel('studiosync-events'), pid = Math.random().toString(36).slice(2);
  let es = null, all = null, heard = Date.now();
  const merge = (s) => {
    if (!all || !s.delta) all = { engine: !!s.engine, topics: {} };
    if ('engine' in s) all.engine = !!s.engine;
    Object.assign(all.topics, s.topics || {});
  };
  const open = () => {
    if (es) return;
    ssStream.own = true;
    es = new EventSource('api/events');
    es.onmessage = (e) => {
      let s;
      try { s = JSON.parse(e.data); } catch (err) { return; }
      if (!s || typeof s !== 'object') return;
      ssStream.n++;
      merge(s);
      if (ssStream.leader) ch.postMessage({ t: 's', s });
      show(s);
    };
    es.onerror = () => { conn('reconnecting', 'bad'); if (ssStream.leader) ch.postMessage({ t: 'c' }); };
  };
  ch.onmessage = (e) => {
    const m = e.data;
    if (!m || typeof m !== 'object') return;
    if (m.t === 'hi' || m.t === 'ping') {
      if (ssStream.leader && typeof m.pid === 'string') ch.postMessage(m.t === 'hi' && all ? { t: 's', s: all, to: m.pid } : { t: 'pong', to: m.pid });
      return;
    }
    if (m.to != null && m.to !== pid) return;
    heard = Date.now();
    if (es) return; // (on a stream of its own: the channel's copy would only repeat it)
    if (m.t === 's' && m.s && typeof m.s === 'object') { ssStream.n++; show(m.s); } else if (m.t === 'c') conn('reconnecting', 'bad');
  };
  // (the lock's promise never settles: the lock is this page's until it goes, then the next page waiting gets it)
  navigator.locks.request('studiosync-events', () => new Promise(() => { ssStream.leader = true; open(); })).catch(() => { ssStream.shared = false; open(); });
  ch.postMessage({ t: 'hi', pid });
  // shortcut: a page that went solo stays solo until it's reloaded; one stream again would need it to give its stream up when the old page answers.
  setInterval(() => {
    if (es) return;
    if (Date.now() - heard > SOLO_AFTER) { open(); return; }
    ch.postMessage({ t: 'ping', pid });
  }, PING_EVERY);
} else if (window.EventSource) {
  ssStream.own = true;
  const es = new EventSource('api/events');
  es.onmessage = (e) => { try { ssStream.n++; show(JSON.parse(e.data)); } catch (err) {} };
  es.onerror = () => conn('reconnecting', 'bad');
} else {
  const poll = () => fetch('api/state').then((r) => r.json()).then(show).catch(() => conn('offline', 'bad')).finally(() => setTimeout(poll, 2000));
  poll();
}

// Docked in REAPER (extension/webui_dock.cpp: WebView2 on Windows, WKWebView on macOS). The view takes REAPER's keys while it has focus, so
// the ones the page doesn't use go back to REAPER's shortcuts: outside a text field every key but Tab (and Enter on a button); inside one,
// only Ctrl/Cmd/Alt combinations that aren't editing, and F-keys. Esc leaves the field. (Dock / Undock and the window's other messages:
// shell.js, rt-ui1.) In a browser none of this exists. (James, rt)
const host = (window.chrome && window.chrome.webview) || (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.studiosync);
if (host) {
  const send = (m) => { try { host.postMessage(m); } catch (e) {} };
  const EDIT = new Set(['a', 'c', 'v', 'x', 'z', 'y', 'arrowleft', 'arrowright', 'arrowup', 'arrowdown', 'home', 'end', 'backspace', 'delete']);
  addEventListener('keydown', (e) => {
    if (e.defaultPrevented || e.isComposing || !e.keyCode || ['Shift', 'Control', 'Alt', 'Meta'].includes(e.key)) return;
    const t = e.target, typing = t && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName));
    const mod = e.ctrlKey || e.metaKey || e.altKey, fkey = /^F\d+$/.test(e.key);
    if (typing) {
      if (e.key === 'Escape') { t.blur(); e.preventDefault(); return; }
      if (!fkey && (!mod || EDIT.has(e.key.toLowerCase()))) return;
    } else if (e.key === 'Tab' || (e.key === 'Enter' && t && t.tagName === 'BUTTON')) return;
    e.preventDefault(); // (so Space doesn't also press the focused button or scroll the list)
    send('key:' + e.keyCode + ':' + ((e.shiftKey ? 1 : 0) | (e.ctrlKey ? 2 : 0) | (e.altKey ? 4 : 0) | (e.metaKey ? 8 : 0)));
  });
}
