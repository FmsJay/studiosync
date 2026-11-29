// The Studio tab's Projects leftovers (rt-wp79: WP7 of docs/rt/rt-parity.md, lib/webui/home.js, lib/weblobby.lua), driven in headless Chromium
// against a stand-in server:
//   node tests/rt_wp7_browser.mjs          (not part of tests/run.py: it needs Chrome or Edge; prints "ok" last, or FAIL and a non-zero exit)
// The harness is tests/rt_people_browser.mjs's: the real lib/webui/index.html and every page file, stand-in topics over /api/events, the actions
// the page POSTs recorded. Checks: New from template, Keep every project, Open a room (the project you're in too), Delete my local copy (a
// project, a folder's), Remove this folder (asks first), a delete running with Stop; another device gets none of these but Open a room.
// Nothing reaches REAPER or the network; no camera or microphone is opened.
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
const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-wp7-chrome-'));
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


const LOBBY = { me: 'James', current: 'chilio-1', studios: [{ id: 'chilio-1', name: 'Chilio', role: 'owner', current: true, projects: 3, people: ['James'] }],
  templates: ['Band setup', 'Drums only'], keep_all: true };
const HOME = { me: 'James', studio: 'Chilio', song: 'Night Drive', folders: ['Demos', 'Empty'], stages: [], online: [],
  projects: [{ name: 'Cross Test', folder: 'Demos', full: true, rooms: 2, roomnames: ['main', 'alt'], online: [] },
    { name: 'Night Drive', folder: 'Demos', full: true, current: true, rooms: 2, roomnames: ['main', 'b-side'], online: [] },
    { name: 'Solo', rooms: 1, online: [] }] };
const BASE = { engine: true, topics: { env: { v: 1, studio: 'Chilio', studios: [{ name: 'Chilio', role: 'owner' }] }, presence: { people: [], claims: [] },
  home: HOME, lobby: LOBBY } };
const lobbyActs = () => actions.filter((a) => a.topic === 'home' && a.lobby).map((a) => a.lobby);
const lastLobby = (k) => lobbyActs().filter((l) => k in l).pop();
const card = (name) => 'Array.from(document.querySelectorAll(".hproj")).find((li) => li.querySelector(".hpname").textContent === ' + q(name) + ')';
const inCard = (name, sel) => ev('(() => { const c = ' + card(name) + '; return c ? Array.from(c.querySelectorAll(' + q(sel) + ')).map((b) => b.textContent + (b.disabled ? " (off)" : "")) : null; })()');
const clickIn = (name, sel, label) => ev('(() => { const c = ' + card(name) + '; const b = c && Array.from(c.querySelectorAll(' + q(sel) + ')).find((x) => x.textContent === ' + q(label) + '); if (!b) return false; b.click(); return true; })()');
const view = async (v) => { await ev('document.querySelector(".hseg button[data-view=' + v + ']").click(); 1'); await sleep(200); };
const CROSS = 'Looking at "Cross Test"';

// ---- this computer ----------------------------------------------------------------------------------------------------------------------------
state = JSON.parse(JSON.stringify(BASE));
await open(LOCAL + '#studio/overview');
ok(await until(() => sent((a) => a.topic === 'home' && a.want)), 'the Studio tab wants Home');
await view('recent');
// New from template
ok(await visible('.htmpl') && await ev('Array.from(document.querySelectorAll(".htmpl option")).map((o) => o.value).join(",")') === ',Band setup,Drums only', 'New from template lists the studio’s templates');
clear();
await ev('const s = document.querySelector(".htmpl"); s.value = "Drums only"; s.dispatchEvent(new Event("change")); 1');
ok(await until(() => lastLobby('template')) && lastLobby('template').template === 'Drums only', 'picking one sends it');
ok(await ev('document.querySelector(".htmpl").value') === '', 'and the list goes back to its first line');
// Keep every project
ok(await visible('.hkeepall') && await ev('document.querySelector(".hkeepall input").checked'), 'Keep every project, ticked as this computer has it');
clear();
await click('.hkeepall input');
ok(await until(() => lastLobby('keep_all')) && lastLobby('keep_all').keep_all === false, 'unticking sends off');
await push({ topics: { lobby: Object.assign({}, LOBBY, { keep_all: undefined }) } });
ok(!(await ev('document.querySelector(".hkeepall input").checked')), 'the lobby saying off unticks it');
clear();
await click('.hkeepall input');
ok(await until(() => lastLobby('keep_all')) && lastLobby('keep_all').keep_all === true, 'ticking sends on');
// Open a room: every room but main on another project; on the project you're in, every room but the one you're in
const xrooms = await inCard('Cross Test', '.hroom');
ok(JSON.stringify(xrooms) === '["Open room alt"]', 'Cross Test: Open room alt, not main (Open goes there): ' + JSON.stringify(xrooms));
ok(JSON.stringify(await inCard('Night Drive', '.hroom')) === '["Open room b-side"]', 'the project you’re in: its other room too');
clear();
await clickIn('Cross Test', '.hroom', 'Open room alt');
ok(await until(() => sent((a) => a.topic === 'home' && a.open && a.open.song === 'Cross Test' && a.open.room === 'alt')), 'Open room sends the project and the room (webhome.open)');
// Delete my local copy
ok(JSON.stringify(await inCard('Solo', '.hdelcopy')) === '["Only its listing is here (off)"]', 'only its listing here: greyed');
clear();
await clickIn('Cross Test', '.hdelcopy', 'Delete my local copy…');
ok(await until(() => lastLobby('local_delete')) && lastLobby('local_delete').local_delete.song === 'Cross Test', 'Delete my local copy sends the project');
// the Folders view: a folder's copies, and an empty folder's Remove
await view('folders');
ok(await ev('!!document.querySelector(".hfolderhead[data-folder=Demos] .hdelcopy") && !document.querySelector(".hfolderhead[data-folder=Demos] .hrmfolder")'), 'Demos: Delete my local copies, no Remove (it has projects)');
ok(await visible('.hfolderhead[data-folder=Empty] .hrmfolder'), 'an empty folder shows, with Remove this folder');
clear();
await click('.hfolderhead[data-folder=Demos] .hdelcopy');
ok(await until(() => lastLobby('local_delete')) && lastLobby('local_delete').local_delete.folder === 'Demos', 'a folder’s copies: its name');
clear();
await ev('window.confirm = () => false; 1');
await click('.hfolderhead[data-folder=Empty] .hrmfolder');
await sleep(400);
ok(!lastLobby('rmfolder'), 'Remove this folder: No sends nothing');
await ev('window.confirm = () => true; 1');
await click('.hfolderhead[data-folder=Empty] .hrmfolder');
ok(await until(() => lastLobby('rmfolder')) && lastLobby('rmfolder').rmfolder === 'Empty' && lastLobby('rmfolder').sure === true, 'Yes: the folder, sure');
await ev('document.querySelector(".hpsearch").value = "cross"; document.querySelector(".hpsearch").dispatchEvent(new Event("input")); 1');
ok(!(await ev('!!document.querySelector(".hfolderhead[data-folder=Empty]")')), 'searching: empty folders hide');
await ev('document.querySelector(".hpsearch").value = ""; document.querySelector(".hpsearch").dispatchEvent(new Event("input")); 1');
// a delete running: its words and Stop
await push({ topics: { lobby: Object.assign({}, LOBBY, { copy: { words: CROSS } }) } });
ok(await visible('.hcopy') && (await text('.hcopy')).includes(CROSS) && (await text('.hcopy')).includes('REAPER asks'), 'a delete running: what it’s doing');
clear();
await click('.hcopy button');
ok(await until(() => lastLobby('local_stop')) && lastLobby('local_stop').local_stop === true, 'Stop');
await push({ topics: { lobby: LOBBY } });
ok(!(await visible('.hcopy')), 'done: the line goes');

// ---- another device: none of these ----------------------------------------------------------------------------------------------------------
state = JSON.parse(JSON.stringify(BASE));
state.topics.lobby = Object.assign({}, LOBBY, { copy: { words: CROSS } });
await open(REMOTE + '#studio/overview');
await view('folders');
ok(!(await visible('.htmpl')) && !(await visible('.hkeepall')), 'another device: no New from template, no Keep every project');
ok(await ev('!document.querySelector(".hdelcopy, .hrmfolder")'), 'no Delete my local copy, no Remove this folder');
ok(await visible('.hcopy') && !(await ev('!!document.querySelector(".hcopy button")')), 'a delete running shows, without Stop');
ok(JSON.stringify(await inCard('Cross Test', '.hroom')) === '["Open room alt"]', 'Open a room stays (opening, as Open, works from any page)');

ok(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''));
console.log(fails ? 'FAIL ' + fails : 'ok');
await done(fails ? 1 : 0);
