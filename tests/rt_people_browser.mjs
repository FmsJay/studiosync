// Studio > People and the Studio tab's onboarding (rt-people2: WP3 of docs/rt/rt-parity.md, lib/webui/people.js, lib/webui/home.js,
// lib/weblobby.lua), driven in headless Chromium against a stand-in server:
//   node tests/rt_people_browser.mjs          (not part of tests/run.py: it needs Chrome or Edge; prints "ok" last, or FAIL and a non-zero exit)
// The harness is tests/rt_notes_browser.mjs's: the real lib/webui/index.html and every page file, stand-in topics over /api/events, the actions
// the page POSTs recorded. Checks: Invite a collaborator sends a one-time pad and shows the invitation only from the box that pad opens (the
// stand-in boxes it as lib/weblobby.lua does); who it's for again; a guest's end and projects; an invite link; Revoke; End now asks first;
// Rename, Leave / Close, Delete my copy, Keep it, Getting started's Hide this, the cloud-copy box on Start, Tailscale's tick on Join; another
// device gets no People and none of these buttons. Nothing reaches REAPER or the network; no camera or microphone is opened.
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
const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-people-chrome-'));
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


const PEOPLE = { studio: 'Chilio', may: true, my_id: true, links: true,
  guests: [{ user: 'Gus', device: 'GUSDEV', ends: 'in a week', sees: ['Night Drive'] }],
  invites: [{ id: 'abc123', role: 'member', by: 'James', ends: 'tomorrow 10:00' }, { id: 'def456', role: 'guest', by: 'James', ends: 'today', used: 'Bo' }],
  guest_for: [{ label: '1 day', days: 1 }, { label: '1 week', days: 7 }], songs: ['Cross Test', 'Night Drive'] };
const LOBBY = { me: 'James', current: 'chilio-1', studios: [{ id: 'chilio-1', name: 'Chilio', role: 'owner', current: true, projects: 2, people: ['James'], folder: 'StudioSync Chilio', drive: 'StudioSync - Chilio' },
  { id: 'other-2', name: 'Other', role: 'member', projects: 0, people: [], quiet: 9 }],
  old: [{ key: 'k0ld', name: 'Old Band', can: true }, { key: 'k1ve', name: 'Still Going', why: 'Syncthing is still letting it go: try again in a minute.' }],
  checklist: [{ text: 'Start a studio, or paste the join code someone sent you', done: true }, { text: 'Invite someone: Invite on the studio’s card, and send them what it copies' }],
  drive: { label: 'Google Drive', on: true }, people: PEOPLE };
const BASE = { engine: true, topics: { env: { v: 1, studio: 'Chilio', studios: [{ name: 'Chilio', role: 'owner' }] }, presence: { people: [], claims: [] },
  home: { me: 'James', studio: 'Chilio', projects: [], online: [] }, lobby: LOBBY } };
const lobbyActs = () => actions.filter((a) => a.topic === 'home' && a.lobby).map((a) => a.lobby);
const lastLobby = (k) => lobbyActs().filter((l) => k in l).pop();
// what lib/weblobby.lua's box does with the page's pad
const box = (text, pad) => { const b = Buffer.from(text, 'utf8'); return [...b].map((x, i) => (x ^ parseInt(pad.substr(2 * i, 2), 16)).toString(16).padStart(2, '0')).join(''); };
const INVITE = 'Join Chilio on StudioSync.\n\nstudiosync-invite:chilio-1:' + 'a'.repeat(32) + ':member:1800172800:james-main.tail1.ts.net:AAAAAAA-BBBBBBB:' + 'b'.repeat(128) + ':Chilio\n“quotes” ok';
const LINK = 'studiosync://join?s=chilio-1&n=Chilio&h=james-main.tail1.ts.net&c=0123456789abcdef01234567';
const routeIs = async (r) => { for (let t = 0; t < 3000; t += 100) { if (await ev('ssTabs.route()') === r) return true; await sleep(100); } return false; };

// ---- this computer: Studio > People ------------------------------------------------------------------------------------------------------------
state = JSON.parse(JSON.stringify(BASE));
await open(LOCAL + '#studio/people');
ok(await ev('ssTabs.route()') === 'studio/people', 'Studio > People opens on this computer');
ok(await until(() => sent((a) => a.topic === 'home' && a.want)), 'it wants Home (so the lobby topic comes) while shown');
ok((await text('.people .hhello')) === 'People in Chilio', 'its heading names the studio');
ok(await ev('document.querySelectorAll(".people .pinv").length') === 2 && (await text('.people .pinv[data-id="def456"]')).includes('used by Bo'), 'the invitations, open and used');
ok(await ev('!!document.querySelector(".people .pinv[data-id=abc123] .prevoke") && !document.querySelector(".people .pinv[data-id=def456] .prevoke")'), 'Revoke only on the open one');
ok((await text('.people .pgst')).includes('Gus, until in a week') && await visible('.people .pgst .pend'), 'the guests, with End now');
ok(await visible('.people .plinks'), 'invitation links for the owner where the link can hear the ask');
// Invite a collaborator: a fresh pad with the ask; the text only from the box it opens
clear();
await ev('document.querySelector(".people .pwho").value = "has"; 1');
await click('.people .pmake');
ok(await until(() => lastLobby('invite')), 'Make the invitation sends the ask');
const a1 = lastLobby('invite').invite;
ok(a1.kind === 'member' && a1.who === 'has' && /^\w+$/.test(a1.id), 'for a collaborator, someone with StudioSync, with an id');
ok(typeof a1.pad === 'string' && a1.pad.length === 12000 && /^[0-9a-f]+$/.test(a1.pad), 'and a 6,000-byte one-time pad (hex)');
ok(!(await visible('.people .pout')), 'nothing shown before the box comes');
await push({ topics: { lobby: Object.assign({}, LOBBY, { box: { id: 'someone-else', box: box(INVITE, a1.pad), what: 'invite', at: now() } }) } });
ok(!(await visible('.people .pout')), 'another ask’s box is ignored');
await push({ topics: { lobby: Object.assign({}, LOBBY, { box: { id: a1.id, box: box(INVITE, a1.pad), what: 'invite', at: now() }, said: { ok: true, text: 'an invitation to Chilio is on the web page', at: now() } }) } });
ok(await visible('.people .pout') && await ev('document.querySelector(".people .ptext").value') === INVITE, 'the box opened with the pad: the invitation, as it was');
ok((await text('.people .hsaid')).includes('on the web page'), 'and what the computer said');
// who it's for, again: the same invitation, a new pad
clear();
await ev('const s = document.querySelector(".people .pwho"); s.value = "new"; s.dispatchEvent(new Event("change")); 1');
ok(await until(() => lastLobby('invite')), 'who it’s for changed: asked again');
const a2 = lastLobby('invite').invite;
ok(a2.again === true && a2.who === 'new' && a2.pad !== a1.pad && a2.id !== a1.id, 'again, for someone new, with a new pad and id');
// a guest: until a week, only the ticked project
clear();
await click('.people input[name=pkind][value=guest]');
ok(await visible('.people .pguest'), 'a guest: how long and which projects');
await click('.people input[name=psee][value=some]');
ok(await visible('.people .psongs') && await ev('document.querySelectorAll(".people .psongs input").length') === 2, 'Only these: the studio’s projects to tick');
await click('.people .psongs input[value="Night Drive"]');
await click('.people .pmake');
ok(await until(() => lastLobby('invite')), 'the guest’s ask is sent');
const a3 = lastLobby('invite').invite;
ok(a3.kind === 'guest' && a3.days === 7 && JSON.stringify(a3.songs) === '["Night Drive"]' && !a3.date, 'a guest, a week, only Night Drive');
clear();
await sleep(3100); // (the button waits 3 s after a press)
await ev('document.querySelector(".people .pdate").value = "2026-12-24"; 1');
await click('.people .pmake');
ok(await until(() => lastLobby('invite')) && lastLobby('invite').invite.date === '2026-12-24' && lastLobby('invite').invite.days === undefined, 'or a day typed in');
// an invite link
clear();
await click('.people .plink[data-role="guest"]');
ok(await until(() => lastLobby('link')), 'an invite link asked for');
const a4 = lastLobby('link').link;
ok(a4.role === 'guest' && a4.pad.length === 12000, 'for a guest, with its own pad');
await push({ topics: { lobby: Object.assign({}, LOBBY, { box: { id: a4.id, box: box(LINK, a4.pad), what: 'link', at: now() } }) } });
ok(await ev('document.querySelector(".people .plinkout").value') === LINK && await visible('.people .plinkout'), 'the link from its box');
// revoke, End now
clear();
await click('.people .pinv[data-id="abc123"] .prevoke');
ok(await until(() => lastLobby('revoke')) && lastLobby('revoke').revoke === 'abc123', 'Revoke sends the invitation’s id');
clear();
await ev('window.confirm = () => false; 1');
await click('.people .pgst .pend');
await sleep(400);
ok(!lastLobby('guest_end'), 'End now: No to the question sends nothing');
await ev('window.confirm = () => true; 1');
await click('.people .pgst .pend');
ok(await until(() => lastLobby('guest_end')) && lastLobby('guest_end').guest_end === 'GUSDEV' && lastLobby('guest_end').sure === true, 'Yes: the guest’s device, sure');
// a guest's Longer and Projects (rt-c7)
clear();
await ev('(() => { const s = document.querySelector(".people .pgst .plonger"); s.value = "7"; s.dispatchEvent(new Event("change")); return 1; })()');
ok(await until(() => lastLobby('guest_longer')) && JSON.stringify(lastLobby('guest_longer').guest_longer) === '{"device":"GUSDEV","days":7}', 'Longer: + 1 week for the guest’s device');
ok(await ev('[...document.querySelectorAll(".people .pgst .plonger option")].map((o) => o.textContent).join("|")') === 'Longer…|+ 1 day|+ 1 week', 'Longer’s choices are the invitation’s');
await click('.people .pgst .pgproj');
ok(await visible('.people .pgsees') && await ev('document.querySelector(".people .pgsees input[value=some]").checked'), 'Projects…: Only these, as the guest has it');
ok(await ev('document.querySelector(".people .pgsees .psongs input[value=\'Night Drive\']").checked && !document.querySelector(".people .pgsees .psongs input[value=\'Cross Test\']").checked'), 'their project ticked, the other not');
await click('.people .pgsees .psongs input[value="Cross Test"]');
await push({ topics: { lobby: Object.assign({}, LOBBY, { v: 2 }) } });
ok(await ev('document.querySelector(".people .pgsees .psongs input[value=\'Cross Test\']").checked'), 'a tick kept while the list is drawn again');
clear();
await click('.people .pgsees .pgsave');
ok(await until(() => lastLobby('guest_songs')) && JSON.stringify(lastLobby('guest_songs').guest_songs) === '{"device":"GUSDEV","songs":["Night Drive","Cross Test"]}', 'Save sends the ticked projects');
await click('.people .pgst .pgproj');
await click('.people .pgsees input[value=all]');
clear();
await click('.people .pgsees .pgsave');
ok(await until(() => lastLobby('guest_songs')) && lastLobby('guest_songs').guest_songs.all === true, 'Every project: all');
// a member: no Revoke, End now or links
await push({ topics: { lobby: Object.assign({}, LOBBY, { people: Object.assign({}, PEOPLE, { may: undefined }) }) } });
ok(await ev('!document.querySelector(".people .prevoke") && !document.querySelector(".people .pend")') && !(await visible('.people .plinks')), 'a member: no Revoke, End now or invite links');
ok(await ev('!document.querySelector(".people .plonger, .people .pgproj")'), 'nor Longer or Projects');

// ---- this computer: the Studio tab's own buttons --------------------------------------------------------------------------------------------
state = JSON.parse(JSON.stringify(BASE));
await open(LOCAL + '#studio/overview');
ok(await visible('.hguidec') && (await text('.hguidec')).includes('Invite someone'), 'Getting started, with its steps');
clear();
await click('.hguidec .hcancel');
ok(await until(() => lastLobby('checklist')) && lastLobby('checklist').checklist === 'hide', 'Hide this');
clear();
await ev('window.prompt = () => "Chilio Two"; 1');
await click('.hstud.current .hrename');
ok(await until(() => lastLobby('rename')) && lastLobby('rename').rename.studio === 'chilio-1' && lastLobby('rename').rename.name === 'Chilio Two', 'Rename: the studio and the new name');
ok(!(await ev('!!document.querySelectorAll(".hstudlist li")[1].querySelector(".hrename")')), 'no Rename on a studio where you’re a member');
ok((await text('.hstud.current .hleave')) === 'Close' && (await ev('document.querySelectorAll(".hstudlist li")[1].querySelector(".hleave").textContent')) === 'Leave', 'Close for the owner, Leave for a member');
clear();
await ev('window.confirm = () => false; 1');
await click('.hstud.current .hleave');
await sleep(300);
ok(!lastLobby('leave'), 'Close: No sends nothing');
await ev('window.confirm = () => true; 1');
await click('.hstud.current .hleave');
ok(await until(() => lastLobby('leave')) && lastLobby('leave').leave === 'chilio-1' && lastLobby('leave').sure === true, 'Yes: Close, sure');
await click('.hstud.current .hpeople');
ok(await routeIs('studio/people'), 'Invite people opens Studio > People');
await ev('ssTabs.go("studio/overview"); 1');
await sleep(300);
ok(await ev('document.querySelectorAll(".hold li").length') === 2, 'closed or left: both');
ok(await ev('document.querySelector(".hold li[data-key=k1ve] .hdel").disabled') && (await text('.hold li[data-key=k1ve]')).includes('still letting it go'), 'Delete my copy greyed, with why');
clear();
await click('.hold li[data-key=k0ld] .hdel');
ok(await until(() => lastLobby('delete')) && lastLobby('delete').delete === 'k0ld' && lastLobby('delete').sure === true, 'Delete my copy: asks, then its key, sure');
clear();
await click('.hold li[data-key=k0ld] .hkeep');
ok(await until(() => lastLobby('keep')) && lastLobby('keep').keep === 'k0ld', 'Keep it, hide this');
// folder names, nobody online for days (rt-c7)
ok((await text('.hstudlist li:nth-child(2)')).includes('Nobody in it has been online for 9 days'), 'a quiet studio says so');
ok(!(await visible('.hsfolder')) && await visible('.hsfolders') && !(await ev('document.querySelector(".hsfolders input").checked')), 'Show folder names: off at first');
await click('.hsfolders input');
ok((await text('.hstud.current .hsfolder')) === 'Folder: StudioSync Chilio  ·  Drive: StudioSync - Chilio', 'ticked: each studio’s folder and cloud folder');
ok(await ev('localStorage.getItem("ss-show-folders")') === '1', 'kept for this browser');
// a delete running, started from this browser: REAPER asks in its own window
await push({ topics: { lobby: Object.assign({}, LOBBY, { copy: { words: 'Deleting Night Drive' } }) } });
ok((await text('.hcopy')).includes('in its own window: look there'), 'a delete from a browser says where REAPER asks: ' + await text('.hcopy'));
// History's Open this point in REAPER in front: Close it, never Share it
await push({ topics: { home: { me: 'James', studio: 'Chilio', projects: [], online: [] }, env: { v: 1, studio: 'Chilio', front: { name: 'Cross Test (as it was 2026-11-29 1530, not synced).rpp', point: true } } } });
ok(await visible('.hshare') && (await text('.hshare')).includes('is a point from History') && !(await text('.hshare')).includes('Share with'), 'the point’s tab: said, no Share');
clear();
await click('.hshare .hclosept');
ok(await until(() => lastLobby('close_point')) && lastLobby('close_point').close_point === true, 'Close this tab');
await push({ topics: { env: { v: 1, studio: 'Chilio', front: { name: 'Untitled.rpp' } } } });
ok((await text('.hshare')).includes('Share with Chilio'), 'another unshared tab: Share as before');
// Start with the cloud-copy box; Join with Tailscale's tick
clear();
await click('.hstudforms > button');
ok((await text('.hdrive')).includes('Keep a copy on Google Drive') && await ev('document.querySelector(".hdrive input").checked'), 'Start: the cloud-copy box, ticked as this computer has it');
await ev('document.querySelector(".hdrive input").click(); document.querySelectorAll(".hstudforms form input")[0].value = "New Band"; document.querySelectorAll(".hstudforms form")[0].requestSubmit(); 1');
ok(await until(() => lastLobby('start')) && lastLobby('start').start === 'New Band' && lastLobby('start').drive === false, 'Start sends the name and the box');
clear();
await ev('document.querySelectorAll(".hstudforms > button")[1].click(); 1');
ok(!(await visible('.hts')), 'Join: no Tailscale tick for a plain code');
await ev('const t = document.querySelector(".hstudforms textarea"); t.value = "studiosync-join:X:b:Band tskey-auth-kAbc-1"; t.dispatchEvent(new Event("input")); 1');
ok(await visible('.hts'), 'a message with a Tailscale guest key: the tick shows');
await ev('document.querySelector(".hts input").click(); document.querySelectorAll(".hstudforms form")[1].requestSubmit(); 1');
ok(await until(() => lastLobby('join')) && lastLobby('join').tailscale === true, 'Join sends the tick');

// ---- another device: no People, none of these buttons ---------------------------------------------------------------------------------------
state = JSON.parse(JSON.stringify(BASE));
await open(REMOTE + '#studio/overview');
const subs = await ev('(ssTabs.list().find((t) => t.name === "studio") || { subs: [] }).subs.map((s) => s.name + ":" + s.ok).join(",")');
ok(subs.includes('people:false'), 'another device: Studio > People isn’t there (' + subs + ')');
ok(await ev('!document.querySelector(".hrename, .hleave, .hpeople, .hold .hdel") && !document.querySelector(".hguidec .hcancel")'), 'and no Rename, Leave, Invite people, Delete or Hide this');
await push({ topics: { home: { me: 'James', studio: 'Chilio', projects: [], online: [] }, env: { v: 1, studio: 'Chilio', computer: 'JAMES-MAIN', front: { name: 'X (as it was 2026-11-29 1530, not synced).rpp', point: true } },
  lobby: Object.assign({}, LOBBY, { copy: { words: 'Deleting Night Drive' } }) } });
ok((await text('.hshare')).includes('is a point from History') && !(await ev('!!document.querySelector(".hclosept")')), 'another device: the point said, no Close');
ok((await text('.hcopy')).includes('in its own window on JAMES-MAIN'), 'a delete running: REAPER asks on that computer');

ok(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''));
console.log(fails ? 'FAIL ' + fails : 'ok');
await done(fails ? 1 : 0);
