// The web Project page more like REAPER (rt-c5, docs/rt/remaining-2026-11-29.md C5), driven in headless Chromium against a stand-in server:
//   node tests/rt_c5_browser.mjs   (not part of tests/run.py: it needs Chrome or Edge; prints "ok" last, or FAIL)
// The real shell.js, tabs.js, daw.js, pianoroll.js, autolanes.js and mixer.js run in a page served from lib/webui with a fixed project. Checked:
// take lanes while REAPER shows all takes (each take a row, the active one brighter; one row when it doesn't), an expanded track's lane that
// doesn't play drawn dim, REAPER's fade shapes, a fade handle on a lower fixed-lane row, the ruler's seconds / samples / h:m:s:f / frames, this
// REAPER's edit cursor and a selected item in REAPER's look, and Edit greyed with why ("View only: Bo is in control") on Arrange and the Mixer.
// Pixels are read off the page's own canvas and compared with each other and the theme's colours, so light or dark doesn't matter. Nothing
// reaches REAPER or the network: its own Chrome profile in a temp folder, a random localhost port, no devices.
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

// ---- the stand-in project: Vox with three takes (the second active) while REAPER shows takes in lanes; Keys' fixed lanes expanded, three
// rows, the bottom one not playing; the ruler in m:ss; the edit cursor at 1 s ----------------------------------------------------------------
const KEY = 'S/main';
const bars = Array.from({ length: 31 }, (_, i) => i * 2);
const silent = '0000000000';
const head0 = () => ({ key: KEY, len: 60, chunks: 1, per: 4, snap: 1, grid: 0.25, bars, sigs: [[0, 4, 4]], tempo: [[0, 120]], rf: 0, tl: 1,
  tracks: [{ n: 'Drums', c: '#cc4444', h: 60 }, { n: 'Vox', c: '#4477cc', h: 120 }, { n: 'Keys', c: '#44aa66', h: 60, nl: 3 }], markers: [], may: 1 });
const project = () => ({
  daw: head0(),
  dawc0: { key: KEY, k: 0, from: 0, tr: [
    [{ p: 0, l: 8, k: silent }],
    [{ p: 10, l: 8, k: silent, n: 'take2', ta: 1, tk: [{ n: 'take1', k: silent }, { n: 'take2', k: silent }, { n: 'take3', k: silent }] }],
    [{ p: 2, l: 6, x: 1, nt: [0, 500, 60], ln: 0, n: 'Top' }, { p: 2, l: 6, k: silent, ln: 1, n: 'Low', fi: 1 }, { p: 2, l: 6, k: silent, ln: 2, n: 'Off', lo: 1 }]] },
  dawcur: { me: { user: 'James', cur: 1 }, people: [] },
  mix: { strips: [{ o: 'T1', name: 'Drums', v: 1, p: 0, fx: [], sends: [] }], master: { v: 1 } },
  env: { v: 1, front: { project: 'S', room: 'main' } },
});
const state = { engine: true, topics: project() };
const actions = [];
const types = { '.js': 'text/javascript', '.css': 'text/css', '.html': 'text/html' };
const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x');
  if (u.pathname === '/') {
    res.setHeader('Content-Type', 'text/html');
    return res.end('<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><link rel="stylesheet" href="style.css"><link rel="stylesheet" href="daw.css"><link rel="stylesheet" href="mixer.css"><link rel="stylesheet" href="shell.css">' +
      '<header><div class="title">StudioSync</div></header><main>home</main><script src="shell.js"></script><script src="tabs.js"></script><script src="daw.js"></script><script src="pianoroll.js"></script><script src="autolanes.js"></script><script src="mixer.js"></script>');
  }
  if (u.pathname === '/api/state') { res.setHeader('Content-Type', 'application/json'); return res.end(JSON.stringify(state)); }
  if (u.pathname === '/api/action') {
    let b = '';
    req.on('data', (c) => { b += c; });
    req.on('end', () => { try { actions.push(JSON.parse(b)); } catch (e) { actions.push({ bad: b }); } res.setHeader('Content-Type', 'application/json'); res.end('{}'); });
    return;
  }
  const f = path.join(root, path.basename(u.pathname));
  if (fs.existsSync(f)) { res.setHeader('Content-Type', types[path.extname(f)] || 'application/octet-stream'); return res.end(fs.readFileSync(f)); }
  res.statusCode = 404; res.end();
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = 'http://127.0.0.1:' + server.address().port + '/';

// ---- Chrome over the DevTools protocol (Node's own WebSocket, no packages) -----------------------------------------------------------------
const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-c5-chrome-'));
const proc = spawn(chrome, ['--headless=new', '--remote-debugging-port=0', '--user-data-dir=' + prof, '--no-first-run', '--no-default-browser-check',
  '--disable-extensions', '--window-size=1100,720', '--force-device-scale-factor=1', 'about:blank'], { stdio: 'ignore' });
let fails = 0;
const done = async (code) => { try { proc.kill(); } catch (e) {} server.close(); await new Promise((r) => setTimeout(r, 300)); try { fs.rmSync(prof, { recursive: true, force: true }); } catch (e) {} process.exit(code); };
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
const mouse = async (type, x, y, extra) => cdp('Input.dispatchMouseEvent', Object.assign({ type, x, y, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1 }, extra));
const click = async (x, y) => { await mouse('mousePressed', x, y); await mouse('mouseReleased', x, y); await sleep(80); };
const drag = async (x0, y0, x1, y1) => {
  await cdp('Input.dispatchMouseEvent', { type: 'mouseMoved', x: x0, y: y0 });
  await mouse('mousePressed', x0, y0);
  for (let i = 1; i <= 8; i++) await cdp('Input.dispatchMouseEvent', { type: 'mouseMoved', x: x0 + (x1 - x0) * i / 8, y: y0 + (y1 - y0) * i / 8, buttons: 1 });
  await mouse('mouseReleased', x1, y1);
  await sleep(80);
};
const text = (sel) => ev('(document.querySelector(' + JSON.stringify(sel) + ') || {}).textContent || ""');
const editing = () => ev('window.ssDaw.editing()');
const go = async (r) => { await ev('ssTabs.go(' + JSON.stringify(r) + '); 1'); await sleep(250); };
const send = async (topics) => { await ev('dispatchEvent(new CustomEvent("ss-state", { detail: { engine: true, topics: ' + JSON.stringify(topics) + ' } })); 1'); await sleep(120); };
// the canvas' own pixels (canvas px, the page at scale 1): [r, g, b]; a colour the theme names, as the canvas paints it; how far apart two are
await cdp('Runtime.enable');
await cdp('Page.enable');
await cdp('Page.navigate', { url: base });
await sleep(700);
await go('project/arrange');
await ev(`window.__px = (x, y) => Array.from(document.querySelector('.dcv').getContext('2d').getImageData(Math.round(x), Math.round(y), 1, 1).data).slice(0, 3);
  window.__col = (c) => { const k = document.createElement('canvas').getContext('2d'); k.fillStyle = c; k.fillRect(0, 0, 1, 1); return Array.from(k.getImageData(0, 0, 1, 1).data).slice(0, 3); }; 1`);
const px = (x, y) => ev('__px(' + x + ', ' + y + ')');
const themeCol = (name) => ev('__col(window.ssDaw.colours().' + name + ')');
const dist = (a, b) => Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]) + Math.abs(a[2] - b[2]);
const boxOf = async (lane, row, rows) => ev(`(() => { const D = window.ssDaw, y = D.laneY(${lane}), h = D.laneH(${lane}), n = ${rows};
  return n > 1 ? [y + 1 + ${row} * (h - 2) / n, (h - 2) / n] : [y + 2, h - 4]; })()`);
const canvasXY = async () => ev('(() => { const r = document.querySelector(".dcv").getBoundingClientRect(); return [r.left, r.top]; })()');
ok(await ev('!!window.ssDaw && !!window.ssDaw.head && window.ssDaw.head.tracks.length === 3'), 'the page drew the stand-in project');
const bg = await px(await ev('window.ssDaw.xOf(31.25)'), await ev('window.ssDaw.laneY(0) + 20')); // (Drums' empty lane, past its item)

// ---- take lanes -----------------------------------------------------------------------------------------------------------------------
{
  const x = await ev('window.ssDaw.xOf(14)');
  const [by, bh] = await boxOf(1, 0, 1), rh = bh / 3;
  const inside = [await px(x, by + rh * 0.5), await px(x, by + rh * 1.5), await px(x, by + rh * 2.5)].map((c) => dist(c, bg));
  const sep = dist(await px(x, Math.round(by + rh)), bg);
  ok(inside[1] > inside[0] + 10 && inside[1] > inside[2] + 10, 'the active take (the second) is brighter than the others (' + inside.join(', ') + ')');
  ok(sep > inside[0] + 10, 'a line between take rows (' + sep + ' against ' + inside[0] + ')');
  const h = head0(); delete h.tl;
  await send({ daw: h });
  const flat = [await px(x, by + rh * 0.5), await px(x, by + rh * 1.5)].map((c) => dist(c, bg)), sep2 = dist(await px(x, Math.round(by + rh)), bg);
  ok(Math.abs(flat[0] - flat[1]) <= 4 && Math.abs(sep2 - flat[0]) <= 4, 'takes not shown in lanes: one row, the active take alone (' + flat.join(', ') + ', ' + sep2 + ')');
  await send({ daw: head0() });
}

// ---- an expanded track's lane that doesn't play: dim ----------------------------------------------------------------------------------
{
  const x = await ev('window.ssDaw.xOf(6)');
  const low = await boxOf(2, 1, 3), off = await boxOf(2, 2, 3);
  const dl = dist(await px(x, low[0] + low[1] / 2), bg), doff = dist(await px(x, off[0] + off[1] / 2), bg);
  ok(doff + 10 < dl, 'the lane that doesn’t play is drawn dimmer than one that does (' + doff + ' against ' + dl + ')');
}

// ---- fade shapes -------------------------------------------------------------------------------------------------------------------------
{
  const g = await ev('[0, 1, 2, 3, 4, 5, 6].map((s) => window.ssDaw.fadeGain(s, 0.5)).concat([window.ssDaw.fadeGain(6, 0.25), window.ssDaw.fadeGain(1, 0), window.ssDaw.fadeGain(4, 1), window.ssDaw.fadeGain(9, 0.3)])');
  ok(g[0] === 0.5 && g[1] === 0.75 && g[2] === 0.25 && g[3] === 0.9375 && g[4] === 0.0625 && Math.abs(g[5] - 0.5) < 1e-9 && g[6] === 0.5, 'REAPER’s seven shapes at the middle of a fade (' + g.slice(0, 7).join(', ') + ')');
  ok(g[7] === 0.0625 && g[8] === 0 && g[9] === 1 && Math.abs(g[10] - 0.3) < 1e-9, 'steep S-curve, the ends, an unknown shape drawn straight');
  // a fade drawn as its curve: 'Low' fades in over 1 s linearly, then as type 4 (fast start, steep): halfway down, a quarter in, it's under the
  // straight line (dimmed) but over the steep curve
  const [by, bh] = await boxOf(2, 1, 3), x = await ev('window.ssDaw.xOf(2.25)'), y = by + bh * 0.5;
  const lin = dist(await px(x, y), bg);
  const dc = JSON.parse(JSON.stringify(state.topics.dawc0)); dc.tr[2][1].fis = 3;
  await send({ dawc0: dc });
  const fast = dist(await px(x, y), bg);
  ok(Math.abs(lin - fast) > 6, 'the fade’s shape changes what it dims (linear ' + lin + ', fast start ' + fast + ')');
  await send({ dawc0: project().dawc0 });
}

// ---- the ruler's time formats ---------------------------------------------------------------------------------------------------------
{
  const cases = [[{ rf: 3 }, '1.000'], [{ rf: 4, sr: 44100 }, '44100'], [{ rf: 5, fps: 25, to: 3600 }, '1:00:01:00'], [{ rf: 8, fps: 30 }, '30'], [{ rf: 0, to: 60 }, '1:01.0']];
  for (const [more, want] of cases) {
    await send({ daw: Object.assign(head0(), more) });
    const t = (await text('.dtime')).trim();
    ok(t === want, 'the ruler in ' + JSON.stringify(more) + ': the time reads ' + want + ' (' + t + ')');
  }
  await send({ daw: Object.assign(head0(), { rf: 5, fps: 25 }) });
  ok(await ev('window.ssDaw.tfmt(61.25)') === '0:01:01:06' && await ev('window.ssDaw.tfmt(-1.5)') === '-0:00:01:12', 'h:m:s:f frames and a time before the start');
  await send({ daw: head0() });
}

// ---- the edit cursor and a selected item, as REAPER draws them ----------------------------------------------------------------------
{
  const textCol = await themeCol('text');
  const cx = Math.round(await ev('window.ssDaw.xOf(1)'));
  const c1 = await px(cx, 2), c2 = await px(cx, 200);
  ok(dist(c1, textCol) <= 12 && dist(c2, textCol) < dist(c2, bg) / 3, 'this REAPER’s edit cursor: a line in the theme’s text colour with a flag on the ruler, not a named pill (' + [c1, c2, textCol].join(' / ') + ')');
  const [ox, oy] = await canvasXY();
  const [by] = await boxOf(0, 0, 1), x = await ev('window.ssDaw.xOf(5)');
  await click(ox + x, oy + by + 15);
  ok((await text('.esel')).includes('Drums'), 'Drums’ item selected');
  ok(dist(await px(x, by), textCol) <= 24, 'a selected item has a light frame (REAPER’s look), not the accent outline (' + (await px(x, by)).join(',') + ')');
}

// ---- a fade handle on a lower fixed-lane row ------------------------------------------------------------------------------------------
{
  await ev('document.querySelector(".song .dmode .dme").click(); 1');
  ok(await editing(), 'Edit on');
  const [ox, oy] = await canvasXY();
  const [by] = await boxOf(2, 1, 3), hx = await ev('window.ssDaw.xOf(3)'), x1 = await ev('window.ssDaw.xOf(4.5)');
  const n = actions.length;
  await drag(ox + hx, oy + by + 4, ox + x1, oy + by + 4);
  const a = actions.slice(n).find((x) => x.edit);
  ok(a && a.edit.op === 'fade' && a.edit.side === 'in' && a.edit.len > 1 && a.edit.edit === true, 'the fade handle at the top of Keys’ second row drags its fade (' + JSON.stringify(a && a.edit) + ')');
  if (a) await send({ dawedit: { id: a.edit.id, ok: true } });
}

// ---- Edit greyed, with why --------------------------------------------------------------------------------------------------------------
{
  ok(await editing(), 'still in Edit');
  await send({ daw: Object.assign(head0(), { ro: 'View only: Bo is in control' }) });
  ok(!(await editing()) && (await text('.dmsg')).includes('Bo is in control'), 'a room where nothing is ours: back to View, and it says why (' + (await text('.dmsg')) + ')');
  ok(await ev('document.querySelector(".song .dme").disabled && document.querySelector(".song .dme").title.includes("Bo is in control")'), 'Edit is greyed, its tooltip says why');
  ok((await text('.song .dmwhy')) === 'View only: Bo is in control' && await ev('!document.querySelector(".song .dmwhy").hidden'), 'and the words show beside it');
  const [ox, oy] = await canvasXY();
  await click(ox + await ev('window.ssDaw.xOf(31.25)'), oy + await ev('window.ssDaw.laneY(0) + 20')); // (nothing selected: the row says what View does)
  ok((await text('.esel')).startsWith('View only: Bo is in control'), 'the edit row says it too (' + (await text('.esel')) + ')');
  await ev('document.querySelector(".song .dme").click(); window.ssDaw.setEdit(true); 1');
  ok(!(await editing()), 'neither a click nor a page script switches it on');
  await go('project/mixer');
  await sleep(150);
  ok(await ev('document.querySelector(".mixer .dme").disabled') && (await text('.mixer .dmwhy')).includes('Bo'), 'the Mixer’s switch is greyed with the same words');
  await go('project/arrange');
  await send({ daw: head0() });
  ok(await ev('!document.querySelector(".song .dme").disabled && document.querySelector(".song .dmwhy").hidden'), 'something ours again: Edit comes back');
  await ev('document.querySelector(".song .dme").click(); 1');
  ok(await editing(), 'and switches on');
}

ok(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''));
console.log(fails ? 'FAIL ' + fails : 'ok');
await done(fails ? 1 : 0);
