// How we play in the web view (rt-play2: WP4 of docs/rt/rt-parity.md; lib/webui/play.js's How we play, call.js's top bar), driven in headless
// Chromium against a stand-in server:
//   node tests/rt_play2_browser.mjs          (not part of tests/run.py: it needs Chrome or Edge; prints "ok" last, or FAIL and a non-zero exit)
// The harness is tests/rt_notes_browser.mjs's: the real lib/webui/index.html and page files, stand-in topics over /api/events, the actions the
// page POSTs recorded. Chromium runs with fake media devices only (--use-fake-device-for-media-stream): no real camera or microphone, and
// nothing reaches REAPER. Checks: the Real time switch and its ways send rt / rt_kind, Their time's nudge, live audio's Join / Leave, Mute me,
// Deafen, push-to-talk, Hold to talk (held while pressed, then the tail), the talk mic (Settings' talk_input), Solo and Talk beside a person,
// Produce and the producer's seat (Talk, lag, Stop, transport, their Play / Record / Stop); the top bar's Hold to talk and Join; and another
// device's page shows it all with every control off.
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
const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-play2-chrome-'));
const proc = spawn(chrome, ['--headless=new', '--remote-debugging-port=0', '--user-data-dir=' + prof, '--no-first-run', '--no-default-browser-check',
  '--disable-extensions', '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', '--mute-audio', '--window-size=1100,720', '--host-resolver-rules=MAP studio.test 127.0.0.1', 'about:blank'], { stdio: 'ignore' });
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

const sentLa = (pred) => sent((a) => a.topic === 'rtc' && a.t === 'la' && pred(a));
const sentPlay = (pred) => sent((a) => a.topic === 'play' && pred(a));
const LA = { mute: true, deaf: true, gate: true, peers: ['Ann', 'Bo'] };
const PLAY = { follow: false, choice: '', people: [], may: true,
  rtm: { on: true, kind: 'their', kinds: [{ id: 'their', label: 'Their time', tip: 'their tip' }, { id: 'intime', label: 'In time (NINJAM style)', tip: '2 bars behind' }],
    their: { line: 'Your backing 120 ms later: Bo arrives 120 ms late', nudge: 5, max: 200 }, notes: ['Bo is listening to you'] },
  la: LA, mic: { value: 0, choices: [[0, 'In 1'], [1, 'In 2  ·  Vox']], note: 'Your talk mic is what Vox records from.', fix: { label: 'Talk on In 3 instead', value: 2 } },
  produce: true,
  prod: { who: 'Bo', lag: 5, min: 0.5, max: 30, ctl: 'producer', lines: [{ text: 'Following Bo, about 5.0 s behind', level: 'ok' }], remote: true, armed: ['Vox'] } };
const PRES = { song: 'S', room: 'main', driver: 'James', people: [{ user: 'James', me: true }, { user: 'Bo' }, { user: 'Ann' }, { user: 'Eve' }], claims: [] };
const RTC = { boot: '1', me: { user: 'James', dev: 'D' }, open: [], msgs: [], live: true, la: LA };
const PROJECT = { engine: true, topics: { env: { v: 1, studio: 'Chilio', front: { name: 'S.rpp', project: 'S', room: 'main', live: true, shared: true } },
  presence: PRES, play: PLAY, rtc: RTC } };
let vn = 0;
const playv = (o) => push({ topics: { play: Object.assign({}, PLAY, o, { v: ++vn }) } });
const rtcv = (o) => push({ topics: { rtc: Object.assign({}, RTC, o, { v: ++vn }) } });
const down = (sel) => ev('document.querySelector(' + q(sel) + ').dispatchEvent(new PointerEvent("pointerdown", { bubbles: true })); 1');
const up = () => ev('window.dispatchEvent(new PointerEvent("pointerup", { bubbles: true })); 1');
const change = (sel, v) => ev('(() => { const i = document.querySelector(' + q(sel) + '); i.value = ' + q(String(v)) + '; i.dispatchEvent(new Event("change")); return 1; })()');

state = { engine: false, topics: {} };
await open(LOCAL + '#session/play');
await push(PROJECT);
ok(await visible('.phow'), 'How we play shows on the Play page');
// ---- the Real time switch and its ways ----
ok(await ev('document.querySelector(".prt input").checked'), 'the switch reads on');
const kinds = await ev('[...document.querySelectorAll(".prtkinds label")].map((l) => l.textContent.trim() + (l.querySelector("input").checked ? "*" : "")).join("|")');
ok(kinds === 'Their time*|In time (NINJAM style)', 'its ways, Their time picked (' + kinds + ')');
ok(await ev('document.querySelectorAll(".prtkinds label")[1].title') === '2 bars behind', 'each way says what it does');
clear();
await click('.prtkinds label:nth-child(2) input');
ok(await until(() => sentPlay((a) => a.rt_kind === 'intime')), 'In time sends rt_kind: intime');
clear();
await click('.prt input');
ok(await until(() => sentPlay((a) => a.rt === false)), 'the switch off sends rt: false');
await playv({ rtm: { kinds: PLAY.rtm.kinds } });
ok(await ev('document.querySelector(".prtkinds").hidden') && !(await ev('document.querySelector(".prt input").checked')), 'off: the ways fold away');
clear();
await click('.prt input');
ok(await until(() => sentPlay((a) => a.rt === true)), 'on again sends rt: true');
await playv({ rtm: { choosing: true, kinds: PLAY.rtm.kinds } });
ok(await visible('.prtkinds') && await ev('[...document.querySelectorAll(".phow p")].some((p) => !p.hidden && p.textContent === "Pick a way:")'), 'no way picked before: Pick a way');
await playv({ rtm: { on: true, kind: 'intime', kinds: [PLAY.rtm.kinds[0], Object.assign({}, PLAY.rtm.kinds[1], { off: true })] } });
ok(await ev('document.querySelectorAll(".prtkinds input")[1].disabled'), 'a way the server greys (no Tailscale) is off');
// ---- Their time's nudge ----
await playv({});
ok((await text('.prtheir')).includes('Your backing 120 ms later') && await ev('document.querySelector(".prtheir input").value') === '5', 'Their time: its line and nudge');
ok((await text('.prtnotes')).includes('Bo is listening to you'), 'the lines under the switch');
clear();
await change('.prtheir input', -12);
ok(await until(() => sentPlay((a) => a.nudge === -12)), 'the nudge sends nudge: -12');
// ---- live audio ----
ok((await text('.plaline')).includes('Deafened'), 'live audio: says deafened');
ok(await text('.pmute') === 'Unmute' && await text('.pdeaf') === 'Hear', 'Mute me / Deafen read their state');
clear();
await click('.pmute');
await click('.pdeaf');
ok(await until(() => sentLa((a) => a.k === 'mute' && a.on === false) && sentLa((a) => a.k === 'deaf' && a.on === false)), 'Unmute and Hear send la mute / deaf off');
clear();
await click('.plarow input[type=checkbox]');
ok(await until(() => sentLa((a) => a.k === 'ptt' && a.on === true)), 'push-to-talk sends la ptt on');
clear();
await click('.pjoin');
ok(await until(() => sentLa((a) => a.k === 'join' && a.on === false)), 'Leave live audio sends la join: false');
const LEFT = Object.assign({}, LA, { left: true });
await push({ topics: { play: Object.assign({}, PLAY, { la: LEFT, v: ++vn }), rtc: Object.assign({}, RTC, { live: false, la: LEFT, v: ++vn }) } });
ok(await text('.pjoin') === 'Join live audio' && !(await visible('.pmute')) && !(await visible('.pmic')), 'left: Join, no Mute me or mic');
ok(await ev('[...document.querySelectorAll("button")].some((b) => b.textContent === "Join live audio" && !b.closest(".phow") && b.getClientRects().length)'), 'the top bar offers Join live audio');
clear();
await click('.pjoin');
ok(await until(() => sentLa((a) => a.k === 'join' && a.on === true)), 'Join sends la join: true');
await push({ topics: { play: Object.assign({}, PLAY, { v: ++vn }), rtc: Object.assign({}, RTC, { v: ++vn }) } });
// Hold to talk: held while pressed, then the tail
clear();
await down('.plarow .phold');
await sleep(700);
await up();
await until(() => sentLa((a) => a.k === 'hold' && a.how === 'tail'));
const helds = actions.filter((a) => a.topic === 'rtc' && a.k === 'hold' && a.how === true && a.kind === 'talking').length;
ok(helds >= 3 && sentLa((a) => a.k === 'hold' && a.how === 'tail' && a.kind === 'talking'), 'Hold to talk: held every 200 ms while pressed (' + helds + '), then the tail');
const after = actions.length;
await sleep(500);
ok(actions.length === after, 'let go: nothing more');
// the talk mic
ok(await ev('[...document.querySelectorAll(".pmic select option")].map((o) => o.textContent).join("|")') === 'In 1|In 2  ·  Vox', 'the talk mic lists the inputs and what records from them');
ok((await text('.phow')).includes('Your talk mic is what Vox records from.') && await text('.pmicfix') === 'Talk on In 3 instead', 'its note and fix');
clear();
await change('.pmic select', 1);
await click('.pmicfix');
ok(await until(() => sent((a) => a.topic === 'settings' && a.set && a.set.id === 'talk_input' && a.set.value === 1) && sent((a) => a.topic === 'settings' && a.set && a.set.value === 2)), 'a pick and the fix go through Settings’ talk_input');
// ---- Solo, Talk and Produce beside a person ----
const row = (u) => '.pwho li:nth-child(' + (PRES.people.findIndex((x) => x.user === u) + 1) + ')';
ok(await visible(row('Bo') + ' .psolo') && await visible(row('Bo') + ' .phold') && await visible(row('Bo') + ' .pproduce'), 'Bo: Solo, Talk, Produce');
ok(!(await ev('!!document.querySelector(' + q(row('Eve') + ' .psolo') + ')')) && await visible(row('Eve') + ' .pproduce'), 'Eve (no live audio of hers here): no Solo or Talk');
ok(!(await ev('!!document.querySelector(".pwho li.me .psolo, .pwho li.me .pproduce")')), 'yourself: none');
ok(await text(row('Bo') + ' .pproduce') === 'Producing', 'producing Bo: says so');
clear();
await click(row('Ann') + ' .psolo');
ok(await until(() => sentLa((a) => a.k === 'solo' && a.name === 'Ann')), 'Solo Ann sends la solo Ann');
await playv({ la: Object.assign({}, LA, { solo: 'Ann' }) });
ok(await text(row('Ann') + ' .psolo') === 'Soloed', 'Soloed');
clear();
await click(row('Ann') + ' .psolo');
ok(await until(() => sentLa((a) => a.k === 'solo' && a.name === false)), 'again: everyone');
clear();
await down(row('Ann') + ' .phold');
await sleep(300);
await playv({}); // (the list is drawn again while it's held)
await up();
ok(await until(() => sentLa((a) => a.k === 'hold' && a.kind === 'talkback' && a.name === 'Ann' && a.how === true) && sentLa((a) => a.k === 'hold' && a.kind === 'talkback' && a.how === 'tail')),
  'Talk beside Ann: talkback held to Ann, then the tail (even after a redraw)');
clear();
await click(row('Ann') + ' .pproduce');
await click(row('Bo') + ' .pproduce');
ok(await until(() => sentPlay((a) => a.produce === 'Ann') && sentPlay((a) => a.produce === false)), 'Produce Ann sends produce: Ann; Producing Bo sends produce: false');
// ---- the producer's seat ----
ok((await text('.pprodlines')).includes('Following Bo') && await visible('.pprodgo'), 'Producing: its lines, and Bo’s transport');
clear();
await click('.pprodtalk');
await change('.pprodrow input', 3.5);
await click('.pprodctl input[value=them]');
for (const g of ['play', 'record', 'stop']) await click('.pprodgo button[data-go="' + g + '"]');
await click('.pprodstop');
ok(await until(() => sentLa((a) => a.k === 'hold' && a.kind === 'talkback' && a.name === 'Bo' && a.how === 'latch')), 'Talk: talkback to Bo, latched');
ok(await until(() => sentPlay((a) => a.prod_lag === 3.5) && sentPlay((a) => a.prod_ctl === 'them')), 'lag and who runs their transport');
ok(await until(() => ['play', 'record', 'stop'].every((g) => sentPlay((a) => a.prod_go === g)) && sentPlay((a) => a.produce === false)), 'their Play / Record / Stop, and Stop producing');
await playv({ prod: Object.assign({}, PLAY.prod, { talking: true, remote: false, waiting: true }) });
ok(await text('.pprodtalk') === 'Talking' && !(await visible('.pprodgo')) && (await text('.pprodlines')).includes('Waiting for Bo'), 'Talking; waiting for their transport');
clear();
await click('.pprodtalk');
ok(await until(() => sentLa((a) => a.k === 'hold' && a.kind === 'talkback' && a.how === false)), 'Talking: pressed again, off');
await playv({ prod: { by: 'Bo', by_ctl: 'Bo' } });
ok((await text('.pprodby')).includes('Bo is producing you') && !(await visible('.pprodrow')), 'being produced: says so, no producer controls');
// ---- the top bar's Hold to talk ----
await rtcv({});
ok(await visible('.sscall-hold'), 'the top bar has Hold to talk');
clear();
await down('.sscall-hold');
await sleep(500);
await up();
ok(await until(() => sentLa((a) => a.k === 'hold' && a.how === true) && sentLa((a) => a.k === 'hold' && a.how === 'tail')), 'top bar Hold to talk: held, then the tail');
await rtcv({ la: Object.assign({}, LA, { gate: false }) });
ok(!(await visible('.sscall-hold')), 'an older extension: no Hold to talk');

// ---- another device: every control off ----
state = { engine: true, topics: Object.assign({}, PROJECT.topics) };
await open(REMOTE + '#session/play');
await sleep(500);
ok(await visible('.phow'), 'another device: How we play shows');
const live = await ev('[...document.querySelectorAll(".phow button, .phow input, .phow select, .pwho button.psolo, .pwho button.pproduce, .pwho button.phold")].filter((e) => !e.hidden && e.getClientRects().length && !e.disabled).map((e) => e.className || e.tagName)');
ok(live.length === 0, 'with every control off (' + live.join(',') + ')');
ok((await text('.plaline')).includes('on the computer itself'), 'and says where to change it');

ok(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''));
console.log(fails ? 'FAIL ' + fails : 'ok');
await done(fails ? 1 : 0);
