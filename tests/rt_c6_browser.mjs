// rt-c6 (docs/rt/rt-c6.md; package C6 of docs/rt/remaining-2026-11-29.md), driven in headless Chromium against a stand-in server:
//   node tests/rt_c6_browser.mjs          (not part of tests/run.py: it needs Chrome or Edge; prints "ok" last, or FAIL and a non-zero exit)
// The harness is tests/rt_notes_browser.mjs's (the real lib/webui/index.html and page files, stand-in topics over /api/events, the actions the
// page POSTs recorded). Checks: eight pages of one browser (iframes of a blank page: one origin, one Web Lock, one channel) share ONE event
// stream (Chromium keeps six connections to a host: a seventh page used to hang), every page gets each change, the page holding the stream
// closing hands it to another, a page opened later is told everything so far, pop-outs stop at seven pages; the pill reads env.front.live;
// View only on the top bar on every tab and on the strip; the strip names the first note that needs you (a screen-control ask, the delete ask,
// a Try ask) and a screen-control note's Allow; a nav with pop opens that page in its own window; Chat with no project open (the studio's
// chat only); Try a bandmate's from another device (knobs and asks, no Try, Add, Print or Stop). Nothing reaches REAPER or the network; no
// camera or microphone is opened.
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', 'lib', 'webui');
const CHROMES = ['C:/Program Files/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  '/usr/bin/google-chrome', '/usr/bin/chromium', '/usr/bin/chromium-browser', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'];
const chrome = CHROMES.find((p) => fs.existsSync(p));
if (!chrome) { console.log('note: no Chrome or Edge here, so the page checks were not run'); console.log('ok'); process.exit(0); }

// ---- the stand-in server ------------------------------------------------------------------------------------------------------------------
let state = { engine: false, topics: {} };
const clients = new Set();
const actions = [];
const types = { '.js': 'text/javascript', '.css': 'text/css', '.html': 'text/html', '.svg': 'image/svg+xml', '.png': 'image/png' };
const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x');
  if (u.pathname === '/c6frames.html') { res.setHeader('Content-Type', 'text/html'); return res.end('<!doctype html><title>frames</title><body></body>'); }
  if (u.pathname === '/api/state') { res.setHeader('Content-Type', 'application/json'); return res.end(JSON.stringify(state)); }
  if (u.pathname === '/api/events') {
    res.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-cache' });
    res.write('data: ' + JSON.stringify(state) + '\n\n');
    clients.add(res);
    req.on('close', () => clients.delete(res));
    return;
  }
  if (u.pathname === '/api/action') {
    let b = '';
    req.on('data', (c) => { b += c; });
    req.on('end', () => { try { actions.push(JSON.parse(b)); } catch (e) { actions.push({ bad: b }); } res.setHeader('Content-Type', 'application/json'); res.end('{}'); });
    return;
  }
  const f = path.join(root, u.pathname === '/' ? 'index.html' : path.basename(u.pathname));
  if (fs.existsSync(f)) { res.setHeader('Content-Type', types[path.extname(f)] || 'application/octet-stream'); return res.end(fs.readFileSync(f)); }
  res.statusCode = 404; res.end();
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const port0 = server.address().port;
const LOCAL = 'http://127.0.0.1:' + port0 + '/', REMOTE = 'http://studio.test:' + port0 + '/';
// what a computer would publish next (the changed topics only, as the extension sends them)
const push = async (s) => {
  state = { engine: 'engine' in s ? s.engine : state.engine, topics: Object.assign({}, state.topics, s.topics || {}) };
  for (const c of clients) c.write('data: ' + JSON.stringify({ engine: state.engine, topics: s.topics || {} }) + '\n\n');
  await sleep(250);
};

// ---- Chrome over the DevTools protocol (Node's own WebSocket, no packages) -----------------------------------------------------------------
const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-c6-chrome-'));
const proc = spawn(chrome, ['--headless=new', '--remote-debugging-port=0', '--user-data-dir=' + prof, '--no-first-run', '--no-default-browser-check',
  '--disable-extensions', '--window-size=1100,720', '--host-resolver-rules=MAP studio.test 127.0.0.1', 'about:blank'], { stdio: 'ignore' });
let fails = 0;
const done = async (code) => { try { proc.kill(); } catch (e) {} for (const c of clients) c.end(); server.close(); await new Promise((r) => setTimeout(r, 300)); try { fs.rmSync(prof, { recursive: true, force: true }); } catch (e) {} process.exit(code); };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
process.on('uncaughtException', (e) => { console.log('FAIL the driver stopped: ' + (e && e.message)); done(1); });
let port = 0;
for (let i = 0; i < 100 && !port; i++) { await sleep(100); try { port = parseInt(fs.readFileSync(path.join(prof, 'DevToolsActivePort'), 'utf8').split('\n')[0], 10); } catch (e) {} }
if (!port) { console.log('FAIL Chrome did not start'); await done(1); }
const targets = await (await fetch('http://127.0.0.1:' + port + '/json/list')).json();
const ws = new WebSocket(targets.find((t) => t.type === 'page').webSocketDebuggerUrl);
await new Promise((r) => { ws.onopen = r; });
let nid = 0;
const wait = new Map();
const errors = [];
ws.onmessage = (m) => {
  const d = JSON.parse(m.data);
  if (d.id && wait.has(d.id)) { wait.get(d.id)(d); wait.delete(d.id); }
  else if (d.method === 'Runtime.exceptionThrown') errors.push(d.params.exceptionDetails.exception ? d.params.exceptionDetails.exception.description : d.params.exceptionDetails.text);
  else if (d.method === 'Runtime.consoleAPICalled' && d.params.type === 'error') errors.push(d.params.args.map((a) => a.value || a.description).join(' '));
};
const cdp = (method, params = {}) => new Promise((r) => { const id = ++nid; wait.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
const ev = async (js) => {
  const r = await cdp('Runtime.evaluate', { expression: js, awaitPromise: true, returnByValue: true });
  if (r.result.exceptionDetails) throw new Error('page: ' + JSON.stringify(r.result.exceptionDetails.exception || r.result.exceptionDetails));
  return r.result.result.value;
};
const ok = (c, m) => { if (!c) { fails++; console.log('FAIL ' + m); } else console.log('  ok ' + m); };
await cdp('Runtime.enable');
await cdp('Page.enable');

// a fresh page: its size, a phone or not, in REAPER (a stand-in WebView2 channel recording what the page sends) or not, empty storage
let injected = null;
async function open(url, o = {}) {
  await cdp('Emulation.setDeviceMetricsOverride', { width: o.w || 1100, height: o.h || 720, deviceScaleFactor: 1, mobile: !!o.phone });
  await cdp('Emulation.setTouchEmulationEnabled', { enabled: !!o.phone });
  if (injected) await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: injected });
  injected = null;
  if (o.reaper) {
    injected = (await cdp('Page.addScriptToEvaluateOnNewDocument', { source:
      'window.__sent = []; window.__ls = []; window.chrome = window.chrome || {}; window.chrome.webview = { postMessage: (m) => window.__sent.push(m), ' +
      'addEventListener: (t, f) => { if (t === "message") window.__ls.push(f); } };' })).result.identifier;
  }
  await cdp('Page.navigate', { url: 'about:blank' }); // (a fresh document, not a hash change in the last one)
  for (let t = 0; t < 3000 && await ev('location.href') !== 'about:blank'; t += 50) await sleep(50);
  // (the last page's event streams ended here: Chrome kept old ones open at times, and at its six connections a host the next page's files waited, rt-ui10a)
  for (const c of clients) c.end();
  clients.clear();
  await cdp('Storage.clearDataForOrigin', { origin: new URL(url).origin, storageTypes: 'local_storage' });
  await cdp('Page.navigate', { url });
  // (until the shell has shown its first page and had the first state: a loaded machine takes longer than an idle one)
  for (let t = 0; t < 8000; t += 100) { await sleep(100); try { if (await ev('location.href === ' + JSON.stringify(url) + ' && !!(window.ssTabs && (ssTabs.route() || ssEnv.pop)) && document.readyState === "complete"')) break; } catch (e) {} }
  await sleep(400);
}
const now = () => Math.floor(Date.now() / 1000);
const until = async (f, ms = 20000) => { for (let t = 0; t < ms && !f(); t += 50) await sleep(50); return f(); }; // (a POST lands when it lands)
const q = (s) => JSON.stringify(s);
const sent = (pred) => actions.some(pred);
const clear = () => { actions.length = 0; };
const text = (sel) => ev('(() => { const e = document.querySelector(' + q(sel) + '); return e ? e.textContent : ""; })()');
const visible = (sel) => ev('(() => { const e = document.querySelector(' + q(sel) + '); return !!e && !e.hidden && e.getClientRects().length > 0; })()');
const click = (sel) => ev('(() => { const e = document.querySelector(' + q(sel) + '); if (!e) return false; e.click(); return true; })()');
const noteSent = (kind, id, answer, extra) => sent((a) => a.topic === 'notes' && a.kind === kind && (id === undefined || a.id === id) && a.answer === answer
  && (!extra || Object.keys(extra).every((k) => a[k] === extra[k])));

const PROJECT = { engine: true, topics: { env: { v: 1, studio: 'Chilio', computer: 'James-Main', front: { name: 'S.rpp', project: 'S', room: 'main', live: true, shared: true } },
  presence: { song: 'S', room: 'main', driver: 'James', people: [{ user: 'James', me: true, armed: [] }], claims: [] }, notes: { notes: [], undo: true } } };
const streams = () => clients.size;
const tabs = () => ev('[...document.querySelectorAll("#sstabs .tab:not(.ssmore)")].filter((b) => !b.hidden).map((b) => b.textContent).join(",")');
// (a page condition, asked again until it holds)
const waitEv = async (js, ms = 8000) => { for (let t = 0; t < ms; t += 100) { if (await ev(js)) return true; await sleep(100); } return !!(await ev(js)); };
const fr = (i, js) => ev('(() => { const w = document.querySelectorAll("iframe")[' + i + '].contentWindow; return (' + js + ')(w); })()');
const nFrames = () => ev('document.querySelectorAll("iframe").length');

// ---- one event stream per browser: eight pages of one browser (Chromium keeps six connections to a host), one stream ------------------------
state = { engine: PROJECT.engine, topics: Object.assign({}, PROJECT.topics) };
await open(LOCAL + 'c6frames.html');
for (const c of clients) c.end();
clients.clear();
const ROUTES = ['?pop=chat', '?pop=project/mixer', '?pop=project/sheet', '?pop=project/beat', '?pop=plugins', '?pop=call', '', '#history'];
for (const r of ROUTES) {
  await ev('(async () => { const f = document.createElement("iframe"); f.src = "/" + ' + q(r) + '; f.width = 500; f.height = 400; document.body.append(f); ' +
    'await new Promise((res) => { f.onload = res; setTimeout(res, 20000); }); return 1; })()');
}
ok(await nFrames() === 8, 'eight pages of one browser are open (the seventh and eighth too)');
let loaded = 0;
for (let i = 0; i < 8; i++) if (await fr(i, '(w) => !!(w.ssTabs && w.ssStream && w.ssTabs.topics.env && w.ssTabs.topics.env.studio === "Chilio" && w.document.readyState === "complete")')) loaded++;
ok(loaded === 8, 'every one loaded and has the state (' + loaded + ' of 8)');
ok(await fr(7, '(w) => w.ssStream.shared'), 'the stream is shared (Web Locks and BroadcastChannel are here)');
const leaders = async () => { let n = 0; for (let i = 0; i < await nFrames(); i++) if (await fr(i, '(w) => w.ssStream.leader')) n++; return n; };
ok(await leaders() === 1, 'one page keeps the stream');
ok(streams() === 1, 'the server sees one event stream for eight pages (' + streams() + ')');
clear();
ok(await fr(7, '(w) => (async () => { const t = Date.now(); await w.ssTabs.act("health", { want: true }); return Date.now() - t < 3000; })()'), 'the eighth page works: an action goes through at once');
await push({ topics: { lvc6: { stamp: 1 } } });
let got = 0;
for (let i = 0; i < 8; i++) if (await fr(i, '(w) => !!(w.ssTabs.topics.lvc6 && w.ssTabs.topics.lvc6.stamp === 1)')) got++;
ok(got === 8, 'a change reaches every page (' + got + ' of 8)');
ok(await fr(6, '(w) => w.document.getElementById("conn").textContent') === 'live', 'the pill says live while a Live sync answers');
// the page with the stream closes: another takes it over, opens a stream of its own, and changes still reach everyone
let li = -1;
for (let i = 0; i < 8; i++) if (await fr(i, '(w) => w.ssStream.leader')) li = i;
await ev('document.querySelectorAll("iframe")[' + li + '].remove(); 1');
ok(await until(() => streams() === 1, 8000), 'its stream ended; one stream again (' + streams() + ')');
for (let t = 0; t < 8000 && await leaders() !== 1; t += 200) await sleep(200);
ok(await leaders() === 1, 'another page keeps the stream now');
await push({ topics: { lvc6: { stamp: 2 } } });
got = 0;
for (let i = 0; i < 7; i++) if (await fr(i, '(w) => !!(w.ssTabs.topics.lvc6 && w.ssTabs.topics.lvc6.stamp === 2)')) got++;
ok(got === 7, 'and changes reach the seven left (' + got + ' of 7)');
// a page that arrives late is told everything so far by the page with the stream (no stream of its own)
await push({ topics: { lvc6: { stamp: 3 } } });
await ev('(async () => { const f = document.createElement("iframe"); f.src = "/?pop=chat"; document.body.append(f); await new Promise((res) => { f.onload = res; setTimeout(res, 20000); }); return 1; })()');
ok(await waitEv('(() => { const w = document.querySelectorAll("iframe")[7].contentWindow; return !!(w.ssTabs && w.ssTabs.topics.lvc6 && w.ssTabs.topics.lvc6.stamp === 3); })()'),
  'a page opened later has everything so far');
ok(streams() === 1, 'still one stream');
// pop-outs: REAPER's limit (the main window and six) with a shared stream
ok(await fr(0, '(w) => w.ssTabs.room()') === false, 'eight pages open: no room for another window');
ok(await fr(0, '(w) => (w.document.getElementById("sspagelimit") || {}).textContent') === 'Close a popped-out window first: at most six at once.', 'and it says so');
await ev('(() => { const fs = document.querySelectorAll("iframe"); fs[fs.length - 1].remove(); return 1; })()');
await sleep(300);
// (a page that can't answer in time, hidden or busy, still counts: the browser's own list of held locks, not answers. c6 e2 in REAPER)
await fr(6, '(w) => { w.BroadcastChannel.prototype.postMessage = function () {}; return 1; }');
ok(await fr(0, '(w) => w.ssTabs.room()') === false, 'seven pages, one of them not answering: still no room');
await ev('(() => { const fs = document.querySelectorAll("iframe"); fs[fs.length - 1].remove(); return 1; })()');
await sleep(300);
ok(await fr(0, '(w) => w.ssTabs.room()') === true, 'six pages: room for a seventh');

// ---- the pill, View only on the top bar, the strip's words ---------------------------------------------------------------------------------
state = { engine: PROJECT.engine, topics: Object.assign({}, PROJECT.topics) };
await open(LOCAL + '#session/here');
ok(await text('#conn') === 'live', 'the pill: live with a Live sync answering');
await push({ topics: { env: { v: 1, studio: 'Chilio', computer: 'James-Main', front: { name: 'Untitled.rpp' } } } });
ok(await text('#conn') === 'Sync off: no studio project open here', 'no studio project in front (Autostart answers): ' + await text('#conn'));
ok((await ev('ssShell.words().words')).startsWith('Sync off'), 'and the strip says Sync off');
await push(PROJECT);
ok(await text('#conn') === 'live', 'live again');
ok(!(await visible('.ssviewonly')), 'no View only while you may edit');
await push({ topics: { session: { viewonly: 'driver', driver: 'Bo' }, presence: Object.assign({}, PROJECT.topics.presence, { driver: 'Bo' }) } });
ok(await visible('.ssviewonly') && await text('.ssviewonly') === 'View only: Bo is in control', 'View only on the top bar: ' + await text('.ssviewonly'));
ok((await ev('ssShell.words().words')).includes('View only: Bo is in control'), 'and on the strip');
await ev('ssTabs.go("project/mixer"); 1');
ok(await visible('.ssviewonly'), 'on every tab');
await push({ topics: { session: { viewonly: 'admins' } } });
ok(await text('.ssviewonly') === 'View only: admins only here', 'admins only: said so');
await push({ topics: { session: { viewonly: null } } });
ok(!(await visible('.ssviewonly')), 'gone when you may edit again');
// the strip names the first note that needs you: a screen-control ask, a Try ask, a claim ask, the delete and Undo asks
const CTL = { kind: 'ctl', id: 'ask-0001-abcd', text: 'Bo asks to control the window you’re sharing', buttons: [{ a: 'yes', label: 'Allow' }, { a: 'no', label: 'Deny' }] };
const TRY = { kind: 'try', id: '42', text: 'Bo asks to try your Pro-Q 3 on this computer', buttons: [{ a: 'allow', label: 'Allow' }, { a: 'deny', label: 'Deny' }] };
const DEL = { kind: 'local', id: 'delete:7', text: 'Delete 2 of the project’s 3 tracks for everyone?', till: now() + 25, buttons: [{ a: 'yes', label: 'Yes' }, { a: 'no', label: 'No' }] };
await push({ topics: { notes: { notes: [CTL], undo: true } } });
ok((await ev('ssShell.words().words')).includes('Bo asks to control the window you’re sharing') && (await ev('ssShell.words().count')) >= 1, 'the strip names a screen-control ask: “' + (await ev('ssShell.words().words')) + '”');
ok(await visible('.ssnotes .ssnote[data-kind="ctl"]'), 'it is on the notes strip under the top bar too');
clear();
await click('.ssnotes .ssnote[data-kind="ctl"] button[data-a="yes"]');
ok(await until(() => sent((a) => a.topic === 'notes' && a.kind === 'ctl' && a.id === 'ask-0001-abcd' && a.answer === 'yes')), 'Allow sends { kind: ctl, id, answer: yes }');
await push({ topics: { notes: { notes: [DEL, TRY, CTL], undo: true } } });
const w3 = await ev('ssShell.words().words');
ok(w3.includes('Delete 2 of the project’s 3 tracks for everyone?') && w3.includes('(+2 more)'), 'the first of three, and how many more: “' + w3 + '”');
await push({ topics: { notes: { notes: [TRY], undo: true } } });
ok((await ev('ssShell.words().words')).includes('Bo asks to try your Pro-Q 3'), 'a waiting Try ask is named');
await push({ topics: { notes: { notes: [], undo: true } } });
ok(!(await ev('ssShell.words().words')).includes('asks'), 'nothing waiting: no note in the words');

// ---- a nav that pops a page out (REAPER's docked view; the live checks use it) -----------------------------------------------------------------
state = { engine: PROJECT.engine, topics: Object.assign({}, PROJECT.topics) };
await open(LOCAL + '?host=docked#session/here', { reaper: true });
await ev('window.__opened = []; window.open = (u) => { window.__opened.push(u); return {}; }; 1');
await push({ topics: { nav: { page: 'chat', sub: 'chat', at: now(), id: 'pop1', pop: true } } });
ok(await waitEv('window.__opened.length === 1', 3000)
  && String(await ev('window.__opened[0]')).includes('?pop=chat%2Fchat'), 'a nav with pop opens that page in a window of its own: ' + await ev('window.__opened[0]'));
ok(await ev('ssTabs.route()') === 'session/here', 'and the docked view stays where it was');
await push({ topics: { nav: { page: 'history', at: now(), id: 'go1' } } });
ok(await waitEv('ssTabs.route().startsWith("history")', 3000), 'a nav without pop still shows the tab');
ok(await ev('window.__opened.length') === 1, 'without opening a window');

// ---- Chat with no project open (Autostart answers): the studio's chat ----------------------------------------------------------------------------
const LOBBY = { engine: true, topics: { env: { v: 1, studio: 'Chilio', computer: 'James-Main', front: { name: 'Untitled.rpp' } }, presence: { people: [], claims: [] },
  chat_index: { me: 'James', people: ['Bo'], total: 0, mentions: 0, convs: [{ scope: 'band', kind: 'here', name: 'Studio', n: 0, at: 0 }] },
  chat_band: { scope: 'band', msgs: [{ id: '20261130-101010-Bo-1', user: 'Bo', time: '2026-11-30T10:10:10Z', text: 'studio hello from Bo' }], todo: [], links: [] } } };
state = { engine: LOBBY.engine, topics: Object.assign({}, LOBBY.topics) };
await open(LOCAL + '#chat');
ok((await tabs()).includes('Chat') && !(await tabs()).includes('Project'), 'no project open: Chat shows (no Project tab): ' + await tabs());
ok(await ev('ssTabs.route()') === 'chat/chat', 'and opens');
const chips = await ev('[...document.querySelectorAll(".cchip[data-scope]")].map((b) => b.dataset.scope).join(",")');
ok(!chips.includes('song') && !chips.includes('room') && chips.includes('band'), 'Here lists the studio only, no This project or This room (' + chips + ')');
ok(await waitEv('document.getElementById("msgs").textContent.includes("studio hello from Bo")'), 'the studio’s chat shows');
ok(await until(() => sent((a) => a.topic === 'chat' && a.want === 'band')), 'and the page asks for it (want: band)');
clear();
await ev('(() => { document.getElementById("text").value = "hi studio"; document.getElementById("say").requestSubmit(); return 1; })()');
ok(await until(() => sent((a) => a.topic === 'chat' && a.scope === 'band' && a.text === 'hi studio')), 'a message goes to the studio’s chat');
ok(await ev('localStorage.getItem("ss-chat-scope")') !== 'band', 'not kept as your choice: This project comes back with a project');

// ---- Try a bandmate's from another device: the knobs and the asks, not Try, Add, Print or Stop ---------------------------------------------------
const TRYFX = { live: true, sel: 'Gtr', people: ['Bo'], q: 'pro', matches: [{ user: 'Bo', key: 'VST3: Pro-Q 3' }], matched: 1,
  tries: [{ id: 't1', fx: 'Pro-Q 3', user: 'Bo', track: 'Gtr', ok: true, text: 'running', token: 9, params: [{ i: 0, n: 'Gain', v: 0.5, s: '0 dB' }], total: 1, pages: 1, page: 0 }],
  asks: [{ user: 'Ann', key: 'VST: Valhalla', token: 5 }], uses: [], ended: [] };
state = { engine: true, topics: Object.assign({}, PROJECT.topics, { tryfx: TRYFX }) };
await open(REMOTE + '#plugins/try');
ok(await ev('ssEnv.where') === 'remote' && await ev('ssTabs.route()') === 'plugins/try', 'another device: Try a bandmate’s opens (' + await ev('ssTabs.route()') + ')');
ok(await visible('.tfknob input[type=range]'), 'with the knobs of what this computer tries');
const heads = await ev('[...document.querySelectorAll(".tftry .tfhead button")].map((b) => b.textContent).join("|")');
ok(heads === '', 'no Add to track, Print, Show its window or Stop there (' + heads + ')');
ok(!(await visible('.tfsearch')) && !(await ev('[...document.querySelectorAll(".tfitem button")].some((b) => b.textContent === "Try" && b.getClientRects().length)')), 'and no search to try one');
ok((await text('.tfaway')).includes('done in REAPER on James-Main'), 'it says where: ' + await text('.tfaway'));
ok(await ev('[...document.querySelectorAll(".tflist .tfitem.ask button")].map((b) => b.textContent).join("|")') === 'Allow|Deny', 'asks for this computer’s plug-ins: Allow / Deny');
clear();
await ev('(() => { const r = document.querySelector(".tfknob input[type=range]"); r.value = "0.8"; r.dispatchEvent(new Event("input")); return 1; })()');
ok(await until(() => sent((a) => a.topic === 'tryfx' && a.set && a.set.id === 't1' && a.set.p === 0 && Math.abs(a.set.v - 0.8) < 1e-9)), 'a knob turned from there is sent');
state = { engine: true, topics: Object.assign({}, PROJECT.topics, { tryfx: TRYFX }) };
await open(LOCAL + '#plugins/try');
ok((await ev('[...document.querySelectorAll(".tftry .tfhead button")].map((b) => b.textContent).join("|")')).includes('Stop') && await visible('.tfsearch'), 'on this computer: Add, Print, Stop and the search as before');

ok(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''));
console.log(fails ? 'FAIL ' + fails : 'ok');
await done(fails ? 1 : 0);
