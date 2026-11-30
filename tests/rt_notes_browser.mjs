// The web view's notes (rt-notes: WP2 of docs/rt/rt-parity.md, lib/webui/notes.js, lib/webnotes.lua), driven in headless Chromium against a
// stand-in server:
//   node tests/rt_notes_browser.mjs          (not part of tests/run.py: it needs Chrome or Edge; prints "ok" last, or FAIL and a non-zero exit)
// The harness is tests/rt_ui10b_browser.mjs's: the real lib/webui/index.html and every page file, stand-in topics over /api/events, the actions
// the page POSTs recorded. Checks: every note kind renders (the strip's first ones, the bell's list with all of them and its count) and each
// button sends { kind, id, answer } on the "notes" action; Make this my project asks first; Undo / Redo and Sync and exit in the top bar and
// Sync and exit's box; a toast shows and goes; the REAPER window's strip counts the notes; another device sees the notes with no buttons and no
// Undo. Nothing reaches REAPER or the network; no camera or microphone is opened.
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
const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-notes-chrome-'));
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

const B = (a, label, off) => (off ? { a, label, off: true } : { a, label });
const NOTES = [
  { kind: 'local', id: 'undo:77', text: 'Undo: Bee’s Keys? It goes to everyone.', till: now() + 25, buttons: [B('yes', 'Yes'), B('no', 'No')] },
  { kind: 'claim', id: 'q1', text: 'Bo wants to edit Bass', till: now() + 25, buttons: [B('release', 'Release'), B('keep', 'Keep')] },
  { kind: 'try', id: '42', text: 'Bo asks to try your Pro-Q 3 on this computer', buttons: [B('allow', 'Allow'), B('deny', 'Deny')] },
  { kind: 'claimwait', id: 'Ann:Keys', text: 'Asked Ann for Keys: your edit waits for their answer', till: now() + 10 },
  { kind: 'join', id: 'DEV1chilio', text: 'Ann’s PC’s computer wants to join Chilio.', more: 'Syncthing device DEV1AAA, from x.',
    buttons: [B('let', 'Let Ann’s PC in'), B('guest', 'Guest until tomorrow'), B('skip', 'Not my collaborator')] },
  { kind: 'suggest', id: 's1', text: 'Bo’s edit touches your parts: 1 change on Bass', buttons: [B('accept', 'Accept'), B('decline', 'Decline')] },
  { kind: 'putback', id: '1800000000', text: 'your edit to Drums was put back', buttons: [B('ok', 'OK'), B('claim', 'Claim Drums'), B('mine', 'Use mine', true)] },
  { kind: 'suggestwait', id: 's2', text: 'Waiting on Ann: 1 new on Keys', buttons: [B('withdraw', 'Withdraw')] },
  { kind: 'print', id: 'print', text: 'Bass’s print failed', buttons: [B('ok', 'OK'), B('retry', 'Try again')] },
  { kind: 'double', id: 'recording', text: 'Recording your part in full quality', buttons: [B('press', 'Add it now')] },
  { kind: 'copied', id: 'S', text: 'This is a backup or autosave of ‘S’, not your project for it.', buttons: [B('mine', 'Make this my project')], ask: 'Sync this copy as your project for ‘S’?' },
  { kind: 'removed', id: 'removed', text: 'You were taken out of Chilio.' },
];
const ANSWERABLE = NOTES.filter((n) => n.buttons).length;
const PROJECT = { engine: true, topics: { env: { v: 1, studio: 'Chilio', front: { name: 'S.rpp', project: 'S', room: 'main', live: true, shared: true } },
  presence: { song: 'S', room: 'main', driver: 'James', people: [{ user: 'James', me: true, armed: [] }], claims: [] },
  notes: { notes: NOTES, undo: true } } };

// ---- this computer: every kind renders and answers ------------------------------------------------------------------------------------------
state = { engine: false, topics: {} };
await open(LOCAL + '#session/here');
await push(PROJECT);
ok(await visible('.ssnotes'), 'the strip shows under the top bar');
ok(await ev('document.querySelectorAll(".ssnotes .ssnote").length') === 2, 'the strip: the first two that need an answer');
ok((await text('.ssnotes .ssnote[data-kind="local"]')).includes('Undo: Bee’s Keys?') && /\(\d+ s\)/.test(await text('.ssnotes .ssnote[data-kind="local"]')), 'Undo’s ask first, with its seconds');
ok(await text('.ssnotes .ssnotemoreb') === (NOTES.length - 2) + ' more', 'and “N more” for the rest');
ok(await text('.ssbellcount') === String(ANSWERABLE) && await visible('.ssbellcount'), 'the bell counts the notes that need an answer (' + await text('.ssbellcount') + ')');
await click('.ssnotes .ssnotemoreb');
ok(await visible('.ssnotelist'), '“N more” opens the bell’s list');
const kinds = await ev('[...document.querySelectorAll(".ssnotelist .ssnote")].map((l) => l.dataset.kind).join(",")');
ok(kinds === NOTES.map((n) => n.kind).join(','), 'the list has every kind, in order (' + kinds + ')');
for (const n of NOTES) {
  const sel = '.ssnotelist .ssnote[data-kind="' + n.kind + '"]';
  ok((await text(sel)).includes(n.text), n.kind + ': its words');
  const labels = await ev('[...document.querySelectorAll(' + q(sel + ' button') + ')].map((b) => b.textContent).join("|")');
  ok(labels === (n.buttons || []).map((b) => b.label).join('|'), n.kind + ': its buttons (' + labels + ')');
}
ok((await text('.ssnotelist .ssnote[data-kind="join"]')).includes('Syncthing device DEV1AAA'), 'a note’s small print');
ok(await ev('document.querySelector(".ssnotelist .ssnote[data-kind=putback] button[data-a=mine]").disabled'), 'Use mine greyed when the server says it’s theirs');
// (each button: the list is drawn again from the topic, so each click finds its button afresh)
for (const n of NOTES) {
  for (const b of n.buttons || []) {
    if (b.off || (n.kind === 'copied' && b.a === 'mine')) continue;
    clear();
    await push({ topics: { notes: { notes: NOTES, undo: true, v: Math.random() } } });
    if (await ev('document.querySelector(".ssnotelist").hidden')) await click('.ssbell');
    await click('.ssnotelist .ssnote[data-kind="' + n.kind + '"] button[data-a="' + b.a + '"]');
    ok(await until(() => noteSent(n.kind, n.id, b.a)), n.kind + ' · ' + b.label + ': sends { kind, id, answer: ' + b.a + ' }');
  }
}
clear();
await ev('window.confirm = () => false; 1');
if (await ev('document.querySelector(".ssnotelist").hidden')) await click('.ssbell');
await click('.ssnotelist .ssnote[data-kind="copied"] button[data-a="mine"]');
await sleep(400);
ok(!sent((a) => a.topic === 'notes' && a.kind === 'copied'), 'Make this my project: No to the question sends nothing');
await ev('window.confirm = () => true; 1');
await click('.ssnotelist .ssnote[data-kind="copied"] button[data-a="mine"]');
ok(await until(() => noteSent('copied', 'S', 'mine', { sure: true })), 'Yes: sent with sure');
await ev('document.body.click(); 1');
ok(!(await visible('.ssnotelist')), 'a click elsewhere closes the list');
// (the strip's own buttons answer too)
clear();
await click('.ssnotes .ssnote[data-kind="claim"] button[data-a="release"]');
ok(await until(() => noteSent('claim', 'q1', 'release')), 'the strip’s Release sends the answer');

// ---- the top bar: Undo / Redo, Sync and exit, and its box ------------------------------------------------------------------------------------
ok(await visible('.ssundo') && await visible('.ssredo') && await visible('.ssleaveb'), 'Undo, Redo and Sync and exit in the top bar with a project');
clear();
await click('.ssundo');
await click('.ssredo');
await click('.ssleaveb');
ok(await until(() => noteSent('undo', undefined, 'undo') && noteSent('undo', undefined, 'redo') && noteSent('leave', undefined, 'start')), 'they send undo, redo and start');
await push({ topics: { notes: { notes: [], undo: true, leave: { words: 'Sending your changes to the studio', secs: 4, buttons: ['Stop waiting', 'Cancel'] } } } });
ok(await visible('.ssleavebox') && (await text('.ssleavebox')).includes('Sending your changes to the studio…'), 'Sync and exit’s box: how far it is');
ok(await ev('document.querySelector(".ssleaveb").disabled'), 'and the top bar’s button waits meanwhile');
clear();
await click('.ssleavebox button[data-a="Stop waiting"]');
ok(await until(() => noteSent('leave', undefined, 'Stop waiting')), 'Stop waiting sends it');
await push({ topics: { notes: { notes: [], undo: true, leave: { finished: true, lines: ['Saved.', 'Everything is with Ann.'], shut: 'Safe to shut down.', buttons: ['Close this project', 'Quit REAPER', 'Stay'] } } } });
ok((await text('.ssleavebox')).includes('Everything is with Ann.') && (await text('.ssleavebox')).includes('Safe to shut down.'), 'finished: who has it, safe to shut down');
clear();
await click('.ssleavebox button[data-a="Stay"]');
ok(await until(() => noteSent('leave', undefined, 'Stay')), 'Stay sends it');
await push({ topics: { notes: { notes: [], undo: true } } });
ok(!(await visible('.ssleavebox')) && !(await visible('.ssnotes')) && !(await visible('.ssbellcount')), 'nothing left: no box, no strip, no count');

// ---- a toast ----------------------------------------------------------------------------------------------------------------------------------
await push({ topics: { notes: { notes: [], undo: true, toast: { id: 7, text: 'claimed Bass', at: now() } } } });
ok(await visible('.sstoast') && await text('.sstoast') === 'claimed Bass', 'a toast says what StudioSync just did');
await sleep(6400);
ok(!(await visible('.sstoast')), 'and goes after six seconds');
await push({ topics: { notes: { notes: [], undo: true, toast: { id: 7, text: 'claimed Bass', at: now() } } } });
ok(!(await visible('.sstoast')), 'the same toast isn’t said twice');
// (the computer's clock behind this browser's: the laptop's was 6.6 s behind the desktop's Chrome in the live checks, 0.66.6)
await push({ topics: { notes: { notes: [], undo: true, toast: { id: 8, text: 'from a computer whose clock is behind', at: now() - 120 } } } });
ok(await visible('.sstoast') && await text('.sstoast') === 'from a computer whose clock is behind', 'a toast shows whatever the serving computer’s clock says');

// ---- the REAPER window's strip counts them -------------------------------------------------------------------------------------------------
await push({ topics: { notes: { notes: NOTES, undo: true } } });
const words = await ev('ssShell.words()');
// (since rt-c6 it names the first one in its own words, and how many more)
ok(words.words.includes(NOTES[0].text + ' (+' + (ANSWERABLE - 1) + ' more)') && words.count >= ANSWERABLE, 'the strip’s words: “' + words.words + '”');

// ---- no project: no Undo or Sync and exit; the notes that need none still show ------------------------------------------------------------------
await push({ engine: false, topics: { env: { v: 1, studio: 'Chilio' }, presence: null, notes: { notes: [NOTES[4]] } } });
ok(!(await visible('.ssundo')) && !(await visible('.ssleaveb')), 'no project: no Undo, Redo or Sync and exit');
ok(await visible('.ssnotes .ssnote[data-kind="join"]'), 'Let <device> in still shows (Autostart’s)');

// ---- another device on the tailnet: the notes, no buttons, no Undo ----------------------------------------------------------------------------
state = { engine: true, topics: Object.assign({}, PROJECT.topics) };
await open(REMOTE + '#session/here');
ok(await visible('.ssnotes'), 'another device: the strip shows');
ok(await ev('document.querySelectorAll(".ssnotes button[data-a]").length') === 0, 'with no answer buttons');
ok((await text('.ssnotes')).includes('Answer this in REAPER on the computer itself.'), 'saying where to answer');
ok(!(await visible('.ssundo')) && !(await visible('.ssleaveb')), 'and no Undo, Redo or Sync and exit');

ok(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''));
console.log(fails ? 'FAIL ' + fails : 'ok');
await done(fails ? 1 : 0);
