// Chat and History leftovers in the web view (rt-chathist: WP5 of docs/rt/rt-parity.md), driven in headless Chromium against a stand-in server:
//   node tests/rt_chathist_browser.mjs      (not part of tests/run.py: it needs Chrome or Edge; prints "ok" last, or FAIL and a non-zero exit)
// The harness is tests/rt_notes_browser.mjs's: the real lib/webui/index.html and every page file, stand-in topics over /api/events, the actions
// the page POSTs recorded. Checks: Chat's Everyone filter, Note at cursor / on the selected take, Like, a note's resolved tick and Go (chat.js);
// History's Open in side room / Fork from here, Since I was last here, the last session, client review links (history.js); Rooms' Bring into
// ticks and Send selected's count (rooms.js); Who's away (play.js, decision D9); and on another device none of the actions that change
// anything. Nothing reaches REAPER or the network; no camera or microphone is opened.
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
const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-chathist-chrome-'));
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

const ISO = (ago) => new Date(Date.now() - ago * 1000).toISOString().replace(/\.\d+Z$/, 'Z');
const T = (ago) => Math.floor(Date.now() / 1000) - ago;
const ENV = { v: 1, studio: 'Chilio', computer: 'James', user: 'James', front: { name: 'S.rpp', project: 'S', room: 'main', live: true, shared: true } };
const PRESENCE = { song: 'S', room: 'main', driver: 'James', mode: 'everyone', people: [{ user: 'James', me: true, armed: [] }, { user: 'Bo', armed: [] }], claims: [], granted: [] };
const SESSION = { me: 'James', role: 'owner', mode: 'everyone', modes: [{ id: 'everyone', name: 'Open', tip: 'b' }], may_set: true, driver: 'James', driving: true, take: 'x',
  claims: [], sel: { tracks: [], regions: [] }, people: { Bo: { role: 'member', key: 'Bo', can: {} } }, ideas: [], offline: [{ user: 'Zed', ago: 600 }, { user: 'Ann', ago: 7200 }] };
const CHAT = { scope: 'song', msgs: [{ id: 'm1', user: 'James', text: 'from me', time: ISO(300) }, { id: 'm2', user: 'Bo', text: 'from Bo', time: ISO(200) }], todo: [], links: [] };
const INDEX = { me: 'James', people: ['Bo'], convs: [], total: 0, mentions: 0, only: '' };
const NOTESN = { song: 'S', room: 'main', sel: { track: 'Bass', bar: '3' }, notes: [
  { id: 'n1', type: 'note', user: 'Bo', text: 'louder vox', track: 'Vox', pos: 83.4, time: ISO(100) },
  { id: 'n2', type: 'note', user: 'Bo', text: 'done one', pos: 10, time: ISO(90), resolved: true },
  { id: 'l1', type: 'like', user: 'Bo', track: 'Bass', time: ISO(80) }],
  draws: [{ id: 'Bo-20261129-101500-1', user: 'Bo', kind: 'arrow', pos: 42.5, time: ISO(70) }, { id: 'Bo-20261129-101600-2', user: 'Bo', kind: 'text', text: 'big here', pos: 8, time: ISO(60) },
    { id: 'Ann-20261129-101700-3', user: 'James', kind: 'pen', mixer: true, time: ISO(50) }] };
const HCH = { key: 'S/main', kinds: ['Every kind', 'Items'], f: {}, driver: true, since: T(3600), users: ['Bo'], tracks: ['Bass'], tracks_now: [],
  rows: [{ id: 'e1', t: T(50), who: 'Bo', words: 'item Bass', undo: true }],
  versions: [{ file: 'v1.rpp', t: T(500), label: 'chorus', by: 'Bo' }], kept: [],
  recap: { t: T(86400), by: 'Bo', lines: ['Bo recorded 2 takes', '  on Bass', 'James moved the chorus'] } };
const HMIX = { key: 'S/main', mixes: [{ name: 'mix1.wav', who: 'James', t: T(100) }], stems: [], ab: {},
  review: { cloud: 'Drive', links: [{ name: 'S - mix1.wav', mix: 'mix1.wav', by: 'James', mine: true, from: 'version 1' }, { name: 'S - old.wav', mix: 'old.wav', by: 'Bo', from: 'from side' }] } };
const CHANGES = [{ id: 'T-9', words: 'new track Pad' }, { id: 'I-1', words: 'item Bass' }, { id: 'I-2', words: 'item Keys' }];
const ROOMS = { room: 'idea', parent: 'main', invites: [], rooms: [{ name: 'main', main: true, came: 'main room', people: [] }, { name: 'idea', here: true, came: 'side room of main', people: [] }],
  archived: [], parent_driver: 'James', may_bring: true, sel: 3, merge: { parent: 'main', room: 'idea', bring: 3, clash: 0, tracks: [], changes: CHANGES } };
const STATE = { engine: true, topics: { env: ENV, presence: PRESENCE, session: SESSION, chat: CHAT, chat_index: INDEX, chat_notes: NOTESN, hchanges: HCH, hmixes: HMIX, rooms: ROOMS,
  profiles: { me: 'James', people: {} } } };
const press = (scope, label) => ev('(() => { const b = [...document.querySelectorAll(' + q(scope + ' button') + ')].find((x) => x.textContent === ' + q(label) + ' && !x.hidden && x.offsetParent); if (!b || b.disabled) return false; b.click(); return true; })()');
const has = (scope, label) => ev('[...document.querySelectorAll(' + q(scope + ' button') + ')].some((x) => x.textContent === ' + q(label) + ' && !x.hidden && !!x.offsetParent)');
const same = (a, o) => Object.keys(o).every((k) => JSON.stringify(a[k]) === JSON.stringify(o[k]));
const chatSent = (o) => sent((a) => a.topic === 'chat' && same(a, o));
const histSent = (key, o) => sent((a) => a.topic === 'history' && a[key] && same(a[key], o));
const roomSent = (o) => sent((a) => a.topic === 'session' && a.rooms && same(a.rooms, o));
const setSel = (sel, v) => ev('(() => { const s = document.querySelector(' + q(sel) + '); s.value = ' + q(v) + '; s.dispatchEvent(new Event("change")); return 1; })()');
const routeIs = async (r) => { for (let t = 0; t < 3000; t += 100) { if (await ev('ssTabs.route()') === r) return true; await sleep(100); } return false; };
const inLi = (list, words, sel) => ev('(() => { const li = [...document.querySelectorAll(' + q(list + ' li') + ')].find((l) => l.textContent.includes(' + q(words) + ')); const e = li && li.querySelector(' + q(sel) + '); if (!e) return false; e.click(); return true; })()');

// ---- Chat on this computer ----------------------------------------------------------------------------------------------------------------
state = JSON.parse(JSON.stringify(STATE));
await open(LOCAL + '#chat');
ok(await visible('.conly') && await ev('[...document.querySelectorAll(".conly option")].map((o) => o.textContent).join("|")') === 'Everyone|only James|only Bo', 'the Everyone box: everyone, you, the studio');
ok((await text('#msgs')).includes('from me') && (await text('#msgs')).includes('from Bo'), 'everyone’s messages');
clear();
await setSel('.conly', 'Bo');
ok(await until(() => chatSent({ only: 'Bo' })), 'only Bo: sent to REAPER (its own filter, the panel’s too)');
ok(!(await text('#msgs')).includes('from me') && (await text('#msgs')).includes('from Bo'), 'and only Bo’s show at once');
await push({ topics: { chat_index: Object.assign({}, INDEX, { only: 'Bo' }) } });
ok(await ev('document.querySelector(".conly").value') === 'Bo' && !(await text('#msgs')).includes('from me'), 'REAPER says only Bo: kept');
await push({ topics: { chat_index: Object.assign({}, INDEX, { v: 1 }) } });
ok((await text('#msgs')).includes('from me') && await ev('document.querySelector(".conly").value') === '', 'REAPER says everyone (the panel’s box changed it): everyone');
// All: the notes form, the ticks and Go
await press('.ckinds', 'All');
ok(await visible('.cnoteform'), 'All on This project: the notes form');
ok(await has('.cnoteform', 'Note on selected take') && !(await ev('[...document.querySelectorAll(".cnoteform button")].find((b) => b.textContent === "Like selected take").disabled')), 'a take selected: Note on selected take, Like on');
ok((await text('.cnotesel')).includes('Bass, bar 3'), 'which take: ' + await text('.cnotesel'));
clear();
await ev('(() => { document.querySelector(".cnoteform input").value = "try the chorus up"; document.querySelector(".cnoteform").requestSubmit(); return 1; })()');
ok(await until(() => chatSent({ mark: { kind: 'note', text: 'try the chorus up' } })), 'Note on selected take sends { mark: note }');
await press('.cnoteform', 'Like selected take');
ok(await until(() => chatSent({ mark: { kind: 'like' } })), 'Like sends { mark: like }');
const all = await text('.clist.call');
ok(all.includes('louder vox · Vox (at 1:23.4)') && all.includes('liked a take on Bass'), 'the notes and likes still read as before');
ok(await ev('[...document.querySelectorAll(".clist.call li")].find((l) => l.textContent.includes("done one")).classList.contains("cresolved")'), 'a resolved note greyed');
clear();
await inLi('.clist.call', 'louder vox', 'input[type=checkbox]');
ok(await until(() => chatSent({ resolve: 'n1', on: true })), 'the tick sends { resolve, on }');
await inLi('.clist.call', 'louder vox', '.cgo');
ok(await until(() => chatSent({ go: 'n1' })), 'Go sends { go }');
await inLi('.clist.call', 'liked a take', '.cgo');
ok(await until(() => chatSent({ go: 'l1' })) && !(await inLi('.clist.call', 'liked a take', 'input[type=checkbox]')), 'a like: Go, no tick');
// drawings in All, with Go when on the timeline (rt-c7)
ok(all.includes('arrow drawing (at 0:42.5)') && all.includes('text: big here (at 0:08.0)') && all.includes('pen drawing on the Mixer'), 'the room’s drawings in All');
clear();
await inLi('.clist.call', 'arrow drawing', '.cgo');
ok(await until(() => chatSent({ go_draw: 'Bo-20261129-101500-1' })), 'a drawing’s Go sends { go_draw }');
ok(!(await inLi('.clist.call', 'on the Mixer', '.cgo')), 'a Mixer drawing: no Go');
await setSel('.conly', 'Bo');
ok(!(await text('.clist.call')).includes('on the Mixer') && (await text('.clist.call')).includes('arrow drawing'), 'the Everyone box filters drawings too');
await setSel('.conly', '');
await push({ topics: { chat_notes: Object.assign({}, NOTESN, { sel: null }) } });
ok(await has('.cnoteform', 'Note at cursor') && await ev('[...document.querySelectorAll(".cnoteform button")].find((b) => b.textContent === "Like selected take").disabled'), 'no take: Note at cursor, Like greyed');
await ev('document.querySelector(".cchip[data-scope=band]").click(); 1');
await sleep(300);
ok(!(await visible('.cnoteform')), 'Studio: no notes form (notes belong to a room)');

// ---- History on this computer -------------------------------------------------------------------------------------------------------------
await ev('location.hash = "#history/changes"; 1');
await sleep(400);
await push({ topics: { hchanges: Object.assign({}, HCH, { v: 1 }) } });
await ev('document.querySelector(".hchanges .hchead").click(); 1');
ok(await has('.hchanges', 'Open in side room') && await has('.hchanges', 'Fork from here…'), 'a change: Open in side room, Fork from here');
clear();
await press('.hchanges', 'Open in side room');
ok(await until(() => histSent('changes', { open: { to: 'e1' } })), 'Open in side room sends { open: { to } }');
await ev('window.prompt = () => "alt take"; 1');
await press('.hchanges', 'Fork from here…');
ok(await until(() => histSent('changes', { open: { fork: 'alt take', to: 'e1' } })), 'Fork from here asks a name and sends it');
await ev('window.prompt = () => null; 1');
clear();
await press('.hchanges', 'Fork from here…');
await sleep(300);
ok(!sent((a) => a.topic === 'history' && a.changes && a.changes.open), 'no name: nothing sent');
ok(!(await ev('document.querySelector(".hchanges .hcfilters input[type=checkbox]").disabled')), 'Since I was last here: on offer');
await ev('document.querySelector(".hchanges .hcfilters input[type=checkbox]").click(); 1');
ok(await until(() => sent((a) => a.topic === 'history' && a.changes && a.changes.want && a.changes.filter && a.changes.filter.since === true)), 'the since filter goes with I’m looking');
ok(await has('.hchanges .hcfilters', 'Clear filters'), 'and Clear filters shows');
// since I was last here: grouped by person (rt-c7)
await push({ topics: { hchanges: Object.assign({}, HCH, { rows: [{ id: 'e1', t: T(50), who: 'Bo', words: 'item Bass', undo: true }, { id: 'e2', t: T(60), who: 'Ann', words: 'track Keys', undo: true },
  { id: 'e3', t: T(70), who: 'Bo', words: 'item Vox', undo: true }], v: 5 }) } });
ok(await ev('[...document.querySelectorAll(".hchanges .hclist > li")].map((l) => l.classList.contains("hcgroup") ? "[" + l.textContent + "]" : l.querySelector(".hchead span:last-child").textContent).join("|")')
  === '[Bo: 2 changes]|item Bass|item Vox|[Ann: 1 change]|track Keys', 'grouped by person, newest person first');
await ev('document.querySelector(".hchanges .hcfilters input[type=checkbox]").click(); 1');
await sleep(200);
ok(await ev('document.querySelectorAll(".hchanges .hcgroup").length') === 0, 'the since filter off: a flat list again');
await push({ topics: { hchanges: Object.assign({}, HCH, { v: 6 }) } });
await ev('location.hash = "#history/versions"; 1');
await sleep(400);
ok(await visible('.hcrecap') && (await text('.hcrecap summary')).startsWith('Last session:') && (await text('.hcrecap summary')).includes('(as Bo saw it)'), 'the last session, folded: ' + await text('.hcrecap summary'));
ok(await ev('document.querySelectorAll(".hcrecap li").length') === 3 && await ev('document.querySelectorAll(".hcrecap li.hcsub").length') === 1, 'its lines, the sub-line indented');
await ev('document.querySelector(".hversions .hchead").click(); 1');
clear();
await press('.hversions', 'Open in side room');
ok(await until(() => histSent('changes', { open: { file: 'v1.rpp' } })), 'a version: Open in side room sends { open: { file } }');
await ev('location.hash = "#history/mixes"; 1');
await sleep(400);
await push({ topics: { hmixes: Object.assign({}, HMIX, { v: 1 }) } });
ok((await text('.hmixes')).includes('mix1.wav, by James, version 1') && (await text('.hmixes')).includes('old.wav, by Bo, from side'), 'the client links');
ok(await ev('[...document.querySelectorAll(".hmixes button")].filter((b) => b.textContent === "Look for comments").map((b) => b.disabled).join()') === 'false,true', 'Look for comments only on yours');
clear();
await ev('(() => { const s = [...document.querySelectorAll(".hmixes select")].find((x) => x.getAttribute("aria-label") === "The mix the client hears"); s.value = "mix1.wav"; return 1; })()');
await press('.hmixes', 'Make a client link');
ok(await until(() => histSent('mixes', { review: { make: 'mix1.wav' } })), 'Make a client link sends the mix');
await press('.hmixes', 'Open folder');
await press('.hmixes', 'Look for comments');
ok(await until(() => histSent('mixes', { review: { open: 'S - mix1.wav' } }) && histSent('mixes', { review: { check: 'S - mix1.wav' } })), 'Open folder and Look for comments');

// ---- History > Versions: Restore this… names the version (the nav topic, in REAPER's docked view; rt-c7) ------------------------------------
state = JSON.parse(JSON.stringify(STATE));
state.topics.hchanges.versions = [{ file: 'v1.json', t: T(500), label: 'chorus', by: 'Bo' }, { file: 'v2.json', t: T(400), label: 'verse', by: 'James' }];
await open(LOCAL + '?host=docked#history/changes', { reaper: true });
ok(await ev('ssEnv.where') === 'reaper', 'in REAPER’s docked view');
await push({ topics: { nav: { page: 'history', sub: 'versions', at: now(), id: 'nv1', version: 'v2.json', wake: true } } });
ok(await routeIs('history/versions'), 'the nav shows History > Versions');
const openRow = () => ev('(() => { const h = [...document.querySelectorAll(".hversions .hchead")].find((x) => x.getAttribute("aria-expanded") === "true"); return h ? h.textContent : ""; })()');
ok((await openRow()).includes('verse'), 'and that version’s row is open: ' + await openRow());
ok(await has('.hversions', 'Restore the whole project to here'), 'with its restores');
await ev('document.querySelectorAll(".hversions .hchead")[1].click(); 1');
await push({ topics: { nav: { page: 'history', sub: 'versions', at: now(), id: 'nv1', version: 'v2.json' }, hchanges: Object.assign({}, state.topics.hchanges, { v: 3 }) } });
ok(await ev('[...document.querySelectorAll(".hversions .hchead")].every((x) => x.getAttribute("aria-expanded") === "false")'), 'the same nav again: not reopened');
await push({ topics: { nav: { page: 'history', sub: 'versions', at: now() - 60, id: 'nv2', version: 'v1.json' } } });
ok(await ev('[...document.querySelectorAll(".hversions .hchead")].every((x) => x.getAttribute("aria-expanded") === "false")'), 'an old nav: nothing opened');
state = JSON.parse(JSON.stringify(STATE));
await open(LOCAL + '#chat');

// ---- Rooms: the count and the ticks -------------------------------------------------------------------------------------------------------
await ev('ssTabs.go("session/rooms"); 1');
await sleep(400);
await push({ topics: { rooms: Object.assign({}, ROOMS, { v: 1 }) } });
ok(await has('.prooms', 'Send selected (3) to main'), 'Send selected with its count');
await press('.prooms', 'Send selected (3) to main');
ok((await text('.prooms .pask')).includes('Send the 3 selected item(s)'), 'the ask says how many');
clear();
await ev('document.querySelector(".prooms .pask .pgo").click(); 1');
ok(await until(() => roomSent({ send: true })), 'Send');
ok(await ev('document.querySelectorAll(".prooms .pticks input[type=checkbox]").length') === 3 && await ev('[...document.querySelectorAll(".prooms .pticks input")].every((b) => b.checked)'), 'each change with a tick, all ticked');
clear();
await press('.prooms', 'Bring into main');
await ev('document.querySelector(".prooms .pask .pgo").click(); 1');
ok(await until(() => sent((a) => a.topic === 'session' && a.rooms && a.rooms.bring === true && a.rooms.pick === undefined)), 'all ticked: Bring into as before (no list)');
await ev('[...document.querySelectorAll(".prooms .pticks input")].find((b) => b.value === "I-2").click(); 1');
await push({ topics: { rooms: Object.assign({}, ROOMS, { v: 2 }) } });
ok(!(await ev('[...document.querySelectorAll(".prooms .pticks input")].find((b) => b.value === "I-2").checked')), 'an untick kept when the list is drawn again');
clear();
await press('.prooms', 'Bring into main');
ok((await text('.prooms .pask')).includes('Bring 2 change(s)'), 'the ask counts the ticked ones');
await ev('document.querySelector(".prooms .pask .pgo").click(); 1');
ok(await until(() => roomSent({ bring: true, pick: ['T-9', 'I-1'] })), 'only the ticked ones are sent');
await push({ topics: { rooms: Object.assign({}, ROOMS, { sel: 0, v: 3 }) } });
clear();
await press('.prooms', 'Send selected (0) to main');
await sleep(200);
ok((await text('.prooms .psaid')).startsWith('Select the items to send first') && !sent((a) => a.topic === 'session' && a.rooms && a.rooms.send), 'nothing selected: said, not sent');

// ---- Who's away (D9) ----------------------------------------------------------------------------------------------------------------------
await ev('ssTabs.go("session/here"); 1');
await sleep(400);
await push({ topics: { session: Object.assign({}, SESSION, { v: 1 }) } });
ok(await visible('#paway') && (await text('#paway summary')) === 'Show who’s away (2)' && !(await ev('document.getElementById("paway").open')), 'a fold: Show who’s away (2), closed');
await ev('document.querySelector("#paway summary").click(); 1');
await sleep(150);
ok((await text('#paway')).includes('Zed · last here 10 min ago') && (await text('#paway')).includes('Ann · last here 2 h ago'), 'open: who, and when they were last here');
await push({ topics: { session: Object.assign({}, SESSION, { v: 2 }) } });
ok(await ev('document.getElementById("paway").open'), 'stays open when Who’s here is drawn again');
await push({ topics: { session: Object.assign({}, SESSION, { offline: [], v: 3 }) } });
ok(!(await visible('#paway')), 'nobody away: no fold');

// ---- another device: nothing that acts in REAPER or changes anything ---------------------------------------------------------------------
state = JSON.parse(JSON.stringify(STATE));
await open(REMOTE + '#chat');
await press('.ckinds', 'All');
ok(await visible('.cnoteform') && await ev('[...document.querySelectorAll(".cnoteform input, .cnoteform button")].every((x) => x.disabled)'), 'another device: the notes form disabled');
ok((await text('.cnotesel')).includes('on the computer itself'), 'saying where to add them');
ok(await ev('document.querySelectorAll(".clist.call .cgo").length') === 0 && await ev('[...document.querySelectorAll(".clist.call input[type=checkbox]")].every((b) => b.disabled)'), 'no Go, ticks disabled');
ok((await text('.clist.call')).includes('arrow drawing (at 0:42.5)'), 'the drawings listed, with no Go');
clear();
await setSel('.conly', 'Bo');
await sleep(300);
ok(!sent((a) => a.topic === 'chat' && 'only' in a) && !(await text('.clist.call')).includes('from me'), 'its Everyone box filters this device only, sending nothing');
await ev('location.hash = "#history/changes"; 1');
await sleep(400);
await push({ topics: { hchanges: Object.assign({}, HCH, { v: 9 }) } });
await ev('document.querySelector(".hchanges .hchead").click(); 1');
ok(!(await has('.hchanges', 'Open in side room')) && !(await has('.hchanges', 'Fork from here…')), 'no Open in side room or Fork from here');
await ev('location.hash = "#history/mixes"; 1');
await sleep(400);
await push({ topics: { hmixes: Object.assign({}, HMIX, { v: 9 }) } });
ok(!(await has('.hmixes', 'Make a client link')) && !(await has('.hmixes', 'Open folder')) && (await text('.hmixes')).includes('made and checked on the studio’s computer'), 'no client link buttons');
await ev('ssTabs.go("session/rooms"); 1');
await sleep(400);
await push({ topics: { rooms: Object.assign({}, ROOMS, { v: 9 }) } });
ok(await ev('document.querySelectorAll(".prooms .pticks input").length') === 0, 'no ticks: Bring into brings them all');

ok(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''));
console.log(fails ? 'FAIL ' + fails : 'ok');
await done(fails ? 1 : 0);
