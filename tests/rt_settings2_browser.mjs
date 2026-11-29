// Settings leftovers in the web view (rt-settings2: WP6 of docs/rt/rt-parity.md), driven in headless Chromium against a stand-in server:
//   node tests/rt_settings2_browser.mjs     (not part of tests/run.py: it needs Chrome or Edge; prints "ok" last, or FAIL and a non-zero exit)
// The harness is tests/rt_ui10b_browser.mjs's: the real lib/webui/index.html and every page file, stand-in topics over /api/events, the actions
// the page POSTs recorded. Checks: the new kinds of Settings row (words only, a button per choice, a secret typed and never shown back, a link, a
// Copy, a value that asks first with its own words, a button whose question's answer is what's sent); Keep selected tracks local as a button;
// the hub's own rule greying a row; Health's Log Clear, Get Tailscale and Prepare this project (scan, untick, Continue, done, Close), and no
// Prepare on another device. No real microphone, camera or network: nothing reaches REAPER.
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
const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-settings2-chrome-'));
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
const tabsShown = () => ev('[...document.querySelectorAll("#sstabs .tab:not(.ssmore)")].filter((b) => !b.hidden).map((b) => b.textContent).join(",")');
const list = () => ev('ssTabs.list()');
const okSubs = async (tab) => (await list()).find((t) => t.name === tab).subs.filter((s) => s.ok).map((s) => s.name).join(',');
const route = () => ev('ssTabs.route()');
const visible = (sel) => ev('(() => { const e = document.querySelector(' + JSON.stringify(sel) + '); return !!e && e.getClientRects().length > 0; })()');
const now = () => Math.floor(Date.now() / 1000);
const until = async (f, ms = 20000) => { for (let t = 0; t < ms && !f(); t += 50) await sleep(50); return f(); }; // (a POST lands when it lands)
const PROJECT = { engine: true, topics: { env: { v: 1, studio: 'Chilio', front: { name: 'Cross Test.rpp', project: 'Cross Test', room: 'main', live: true, shared: true } },
  presence: { song: 'Cross Test', room: 'main', driver: 'James-Main', people: [{ user: 'James-Main', me: true, armed: [] }], claims: [] } } };
const NOPROJECT = { engine: false, topics: { env: { v: 1 }, presence: null } };

const sent = (pred) => actions.some(pred);
const clear = () => { actions.length = 0; };
const shownRows = (sel = '.sstab[data-tab="health"] .health:not([hidden]) .hrows') => ev('[...document.querySelectorAll(' + JSON.stringify(sel + ' > li.hrow') + ')].map((l) => l.dataset.id).join(",")');
const click = (sel) => ev('(() => { const e = document.querySelector(' + JSON.stringify(sel) + '); if (!e) return false; e.click(); return true; })()');

const q = (s) => JSON.stringify(s);
const ENVC = Object.assign({}, PROJECT.topics.env, { computer: 'James-Main', user: 'James-Main', studios: [{ name: 'Chilio', role: 'owner' }, { name: 'Side', role: 'member' }] });
const page = (n) => '.sstab[data-tab="settings"] .ssset-' + n;
const setSent = (id, v, sure) => sent((a) => a.topic === 'settings' && a.set && a.set.id === id && a.set.value === v && (sure === undefined ? true : a.set.sure === sure));
const text = (sel) => ev('(() => { const e = document.querySelector(' + q(sel) + '); return e ? e.textContent : ""; })()');
const fire = (sel, value, prop = 'value') => ev('(() => { const e = document.querySelector(' + q(sel) + '); e.' + prop + ' = ' + q(value) + '; e.dispatchEvent(new Event("change")); return 1; })()');

// ---- rt-settings2 (WP6): the new kinds of row, and Health's Clear, Get Tailscale and Prepare ---------------------------------------------------
const TOKEN = 'tskey-api-k123abcSECRETxyz';
const S2 = { v: 1, user: 'James-Main', studio: 'Chilio', role: 'admin', may: true, tailnet: 'james-main',
  rows: [
    { id: 'prints_bg', sec: 'computer', grp: 'Prints', kind: 'note', label: 'The background renderer failed 5 times (no REAPER), so prints render here, in front.', may: true },
    { id: 'prints_retry', sec: 'computer', grp: 'Prints', kind: 'button', label: 'Try in the background again', value: false, may: true },
    { id: 'ai_demucs', sec: 'computer', grp: 'AI tools on this computer', kind: 'text', input: 'path', label: 'demucs program (stems)', value: 'C:/tools/demucs.exe', may: true },
    { id: 'cloud_mode', sec: 'studio', grp: 'Cloud storage', kind: 'choice', label: 'The cloud copy keeps', value: 'everything', may: true,
      choices: [['essentials', 'Essentials'], ['standard', 'Standard'], ['everything', 'Everything']],
      asks: [['essentials', 'Keep Essentials in the cloud copy?'], ['standard', 'Keep Standard in the cloud copy?']] },
    { id: 'alerts', sec: 'studio', grp: 'Phone alerts', kind: 'bool', label: 'Phone alerts (ntfy)', value: true, may: true, note: 'In the ntfy app, tap + and add this channel: studiosync-abc', copy: 'studiosync-abc' },
    { id: 'hub_song', sec: 'studio', grp: 'Hub', kind: 'choice', label: '\'Cross Test\' hub', choices: [['Bo', 'Bo'], ['James-Main', 'James-Main']], value: 'Bo' },
    { id: 'keep_local', sec: 'advanced', grp: 'Advanced', kind: 'button', label: 'Keep selected tracks local', value: false, may: true },
    { id: 'ts_tokens', sec: 'advanced', grp: 'Tailscale', kind: 'buttons', label: 'Forget', may: true,
      choices: [['chilio.ts.net', 'Access token for chilio.ts.net'], ['smiley.ts.net', 'Access token for smiley.ts.net (this computer is on it)']] },
    { id: 'ts_add', sec: 'advanced', grp: 'Tailscale', kind: 'secret', label: 'Add a token (tskey-api-…)', value: true, may: true,
      link: { label: 'Make a token', url: 'https://login.tailscale.com/admin/settings/keys' } },
    { id: 'ts_tags', sec: 'advanced', grp: 'Tailscale', kind: 'button', label: 'Set up the tags', value: false, may: true, ask: 'Limit what guests can reach?' },
  ] };
state = { engine: false, topics: {} };
await open(LOCAL + '#settings/computer');
await push(PROJECT);
await push({ topics: { env: ENVC, settings: S2 } });
ok((await text(page('computer') + ' [data-id=prints_bg]')).includes('failed 5 times'), 'a note row: its words, no control');
ok(!(await ev('!!document.querySelector(' + q(page('computer') + ' [data-id=prints_bg] input, ' + page('computer') + ' [data-id=prints_bg] button') + ')')), 'and nothing to press on it');
ok(await ev('document.querySelector(' + q(page('computer') + ' [data-id=ai_demucs] input') + ').type') === 'text', 'a path row: a plain text box, not a link box');
clear();
await click(page('computer') + ' [data-id=prints_retry] button');
ok(await until(() => setSent('prints_retry', true)), 'Try in the background again sends');
// Studio: a value that asks first, a Copy, a row the hub's rule greys
await ev('ssTabs.go("settings/studio"); 1');
await sleep(200);
clear();
await ev('window.confirm = () => false; 1');
await fire(page('studio') + ' [data-id=cloud_mode] select', '0');
await sleep(300);
ok(!sent((a) => a.set && a.set.id === 'cloud_mode'), 'a smaller cloud mode, No: nothing sent');
let asked = null;
await ev('window.confirm = (t) => { window.__asked = t; return true; }; 1');
await fire(page('studio') + ' [data-id=cloud_mode] select', '1');
ok(await until(() => setSent('cloud_mode', 'standard', true)), 'Yes: sent with sure');
asked = await ev('window.__asked');
ok(asked === 'Keep Standard in the cloud copy?', 'with that value’s own words (' + asked + ')');
clear();
await fire(page('studio') + ' [data-id=cloud_mode] select', '2');
ok(await until(() => setSent('cloud_mode', 'everything')) && !actions.find((a) => a.set && a.set.id === 'cloud_mode').set.sure, 'a bigger mode asks nothing');
ok(await ev('!!document.querySelector(' + q(page('studio') + ' [data-id=alerts] .sscopy') + ')'), 'the alerts channel has a Copy');
ok(await ev('document.querySelector(' + q(page('studio') + ' [data-id=hub_song] select') + ').disabled'), 'the project’s hub: greyed when it isn’t yours to hand on');
ok((await ev('document.querySelector(' + q(page('studio') + ' [data-id=hub_song] label') + ').title')).includes('whoever shared'), 'saying who may');
// Advanced: Keep selected tracks local, Forget per network, the token, the tags
await ev('ssTabs.go("settings/advanced"); 1');
await sleep(200);
ok(!(await text(page('advanced'))).includes('REAPER’s action “StudioSync: Keep selected tracks local”'), 'Keep selected tracks local: a button here now, not a pointer to the action');
clear();
await click(page('advanced') + ' [data-id=keep_local] button');
ok(await until(() => setSent('keep_local', true)), 'and it sends');
const forgets = await ev('[...document.querySelectorAll(' + q(page('advanced') + ' [data-id=ts_tokens] li') + ')].map((l) => l.textContent).join("|")');
ok(forgets === 'Access token for chilio.ts.netForget|Access token for smiley.ts.net (this computer is on it)Forget', 'a Forget beside each network’s token (' + forgets + ')');
await click(page('advanced') + ' [data-id=ts_tokens] li:nth-child(2) button');
ok(await until(() => setSent('ts_tokens', 'smiley.ts.net')), 'Forget sends that network');
const box = page('advanced') + ' [data-id=ts_add] input';
ok(await ev('document.querySelector(' + q(box) + ').type') === 'password' && await ev('document.querySelector(' + q(box) + ').value') === '', 'the token box: a password field, empty');
ok((await text(page('advanced') + ' [data-id=ts_add]')).includes('One is saved'), 'it says one is saved, never which');
ok(await ev('document.querySelector(' + q(page('advanced') + ' [data-id=ts_add] a') + ').href') === 'https://login.tailscale.com/admin/settings/keys', 'Make a token: Tailscale’s Keys page');
await ev('document.querySelector(' + q(box) + ').value = ' + q(' ' + TOKEN + ' ') + '; 1');
await click(page('advanced') + ' [data-id=ts_add] .sssave');
ok(await until(() => setSent('ts_add', TOKEN)), 'Save sends the token once, trimmed');
ok(await ev('document.querySelector(' + q(box) + ').value') === '' && !(await ev('document.body.innerText')).includes('k123abc'), 'and the box is emptied: the token isn’t on the page');
clear();
await ev('window.confirm = () => false; 1');
await click(page('advanced') + ' [data-id=ts_tags] button');
ok(await until(() => setSent('ts_tags', false)), 'Set up the tags, No to limiting guests: sends false (the tags still go in)');
await ev('window.confirm = () => true; 1');
await click(page('advanced') + ' [data-id=ts_tags] button');
ok(await until(() => setSent('ts_tags', true)), 'Yes: sends true');

// ---- Health: Log Clear, Get Tailscale, Prepare this project -------------------------------------------------------------------------------------
ok(await okSubs('health') === 'checks,log,updates,hear,feedback,prepare', 'Health on this computer: Prepare this project too (' + await okSubs('health') + ')');
await ev('ssTabs.go("health/log"); 1');
await sleep(200);
clear();
await click('.sstab[data-tab="health"] .hlogclear');
ok(await until(() => sent((a) => a.topic === 'health' && a.log === 'clear')), 'Log: Clear');
await ev('ssTabs.go("health/hear"); 1');
await sleep(200);
clear();
await click('.hgetts');
ok(await until(() => sent((a) => a.topic === 'health' && a.act === '@get tailscale')), 'Can’t hear?: Get Tailscale (opened by REAPER in the browser)');
clear();
await ev('ssTabs.go("health/prepare"); 1');
ok(await until(() => sent((a) => a.topic === 'settings' && a.prep === 'scan')) && sent((a) => a.topic === 'settings' && a.want === true), 'Prepare: looks at the project, and says it shows');
ok((await text('.hprep')).includes('Looking at the project'), 'before the answer: looking');
const PREP = { rows: [{ key: 'lanes', title: 'Takes into lanes', detail: '2 items', todo: true, on: true }, { key: 'flac', title: 'FLAC', detail: '3 WAVs', todo: true, on: true },
  { key: 'offline', title: 'Missing media', detail: 'find them', todo: false, on: true }], shared: true };
await push({ topics: { settings: Object.assign({}, S2, { prep: PREP }) } });
ok(await ev('document.querySelectorAll(".hpreprow input").length') === 2 && (await text('.hprep')).includes('– Missing media'), 'two ticks and a note');
ok((await text('.hprep')).includes('already shared'), 'a shared project says so');
await fire('.hpreprow[data-key=lanes] input', false, 'checked');
clear();
await click('.hprepgo');
ok(await until(() => sent((a) => a.topic === 'settings' && a.prep && Array.isArray(a.prep.apply) && a.prep.apply.join(',') === 'flac')), 'Continue sends only the ticked one');
await push({ topics: { settings: Object.assign({}, S2, { prep: Object.assign({}, PREP, { done: ['FLAC: 3 files'] }) }) } });
ok((await text('.hprep')).includes('FLAC: 3 files'), 'what it did');
clear();
await click('.hprepclose');
ok(await until(() => sent((a) => a.topic === 'settings' && a.prep === 'close')), 'Close');
// another device: no Prepare, read-only rows
state = { engine: true, topics: { env: ENVC, presence: PROJECT.topics.presence, settings: S2 } };
await open(REMOTE + '#health/checks');
ok(!(await okSubs('health')).includes('prepare'), 'another device: no Prepare this project (' + await okSubs('health') + ')');

ok(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''));
console.log(fails ? 'FAIL ' + fails : 'ok');
await done(fails ? 1 : 0);
