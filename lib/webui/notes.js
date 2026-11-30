// StudioSync's notifications (WP2 of docs/rt/rt-parity.md, docs/rt/rt-notes.md): the "notes" topic (lib/webnotes.lua) as a strip under the
// top bar (the newest notes that need an answer, each with the panel bar's buttons) and a bell in the top bar (every note, a count on it);
// what StudioSync just did as a toast for a few seconds; Undo / Redo and Sync and exit in the top bar, and Sync and exit's box. Each button
// sends { kind, id, answer } on the "notes" action; the server carries it out through the panel bar's own call and refuses a page on another
// device, so there the notes show without buttons. Everything from the topic goes in as text. No framework. GPL-3.0-or-later. (rt-notes)
'use strict';
(() => {
  const E = window.ssEnv || { where: 'local', reaper: true };
  const mk = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const here = E.where !== 'remote'; // (answers are this computer's only: lib/webnotes.lua refuses the rest anyway)
  let N = null, engine = null;
  const act = (o) => (window.ssTabs ? ssTabs.act('notes', o) : Promise.reject(new Error('no tabs'))).catch(() => {});

  // ---- the top bar: the bell, Undo / Redo, Sync and exit ------------------------------------------------------------------------------------
  const header = document.querySelector('header');
  const anchor = document.getElementById('theme');
  const hb = (text, title, cls) => { const b = mk('button', cls || '', text); b.type = 'button'; b.title = title; b.setAttribute('aria-label', title); return b; };
  const undoB = hb('↶', 'Undo your last change, for everyone (asks first)', 'ssnico ssundo');
  const redoB = hb('↷', 'Redo what you undid, for everyone (asks first)', 'ssnico ssredo');
  const leaveB = hb('Sync and exit', 'Leaving? Saves, gets everything you’ve done out to the others, says who has it, then lets you close the project or quit REAPER.', 'ssleaveb');
  const bell = hb('🔔', 'Notifications', 'ssnico ssbell');
  bell.setAttribute('aria-haspopup', 'true');
  bell.setAttribute('aria-expanded', 'false');
  const badge = mk('b', 'ssbellcount');
  badge.hidden = true;
  bell.append(badge);
  for (const b of [undoB, redoB, leaveB]) b.hidden = true;
  if (header) { if (anchor) anchor.before(undoB, redoB, leaveB, bell); else header.append(undoB, redoB, leaveB, bell); }
  undoB.addEventListener('click', () => act({ kind: 'undo', answer: 'undo' }));
  redoB.addEventListener('click', () => act({ kind: 'undo', answer: 'redo' }));
  leaveB.addEventListener('click', () => act({ kind: 'leave', answer: 'start' }));

  // ---- the strip, the bell's list, the toast, Sync and exit's box ---------------------------------------------------------------------------
  const strip = mk('div', 'ssnotes');
  strip.setAttribute('role', 'region');
  strip.setAttribute('aria-label', 'Notifications');
  strip.setAttribute('aria-live', 'polite');
  strip.hidden = true;
  const after = document.getElementById('sharebar') || header;
  if (after) after.after(strip); else document.body.prepend(strip);
  const list = mk('div', 'ssnotelist');
  list.setAttribute('role', 'dialog');
  list.setAttribute('aria-label', 'Notifications');
  list.hidden = true;
  const toast = mk('div', 'sstoast');
  toast.setAttribute('role', 'status');
  toast.hidden = true;
  const box = mk('div', 'ssleavebox');
  box.setAttribute('role', 'dialog');
  box.setAttribute('aria-modal', 'true');
  box.setAttribute('aria-label', 'Sync and exit');
  box.hidden = true;
  document.body.append(list, toast, box);

  const asks = () => (N && Array.isArray(N.notes) ? N.notes : []);
  const answerable = (n) => Array.isArray(n.buttons) && n.buttons.length > 0;
  const STRIP_MAX = 2;
  function left(n) { // (an ask that runs out: its seconds left. Its time is the computer's clock: only a page on it can answer)
    if (typeof n.till !== 'number') return '';
    return ' (' + Math.max(0, Math.round(n.till - Date.now() / 1000)) + ' s)';
  }
  function press(n, b, btn) {
    const o = { kind: n.kind, id: n.id, answer: b.a };
    if (n.ask && b.a === 'mine') { if (!confirm(n.ask)) return; o.sure = true; } // (the panel's question, before Make this my project)
    btn.disabled = true; // (until the next topic: a second click doesn't answer twice)
    act(o);
  }
  function note(n) {
    const li = mk('li', 'ssnote ssnote-' + n.kind);
    li.dataset.kind = n.kind;
    if (n.id != null) li.dataset.id = n.id;
    const p = mk('span', 'ssnotetext', String(n.text || '') + left(n));
    li.append(p);
    if (n.more) li.append(mk('span', 'ssnotemore dim', String(n.more)));
    if (answerable(n)) {
      if (here) {
        const row = mk('span', 'ssnotebtns');
        for (const b of n.buttons) {
          const btn = mk('button', '', String(b.label || b.a));
          btn.type = 'button';
          btn.dataset.a = b.a;
          if (b.tip) btn.title = String(b.tip);
          if (b.off) btn.disabled = true;
          btn.addEventListener('click', (e) => { e.stopPropagation(); press(n, b, btn); });
          row.append(btn);
        }
        li.append(row);
      } else li.append(mk('span', 'ssnotemore dim', 'Answer this in REAPER on the computer itself.'));
    }
    return li;
  }
  function drawList() {
    const ul = mk('ul', 'ssnotelistul');
    for (const n of asks()) ul.append(note(n));
    if (!ul.childElementCount) ul.append(mk('li', 'dim', 'Nothing needs you.'));
    list.replaceChildren(mk('h3', '', 'Notifications'), ul);
  }
  function drawStrip() {
    const all = asks(), shown = all.filter(answerable).slice(0, STRIP_MAX);
    // (with nothing to answer, a note that only says something still shows: removed from the studio, a copied project's words)
    if (!shown.length) for (const n of all) if (n.kind === 'removed' || n.kind === 'copied') { shown.push(n); break; }
    strip.hidden = !shown.length;
    const ul = mk('ul', 'ssnotestrip');
    for (const n of shown) ul.append(note(n));
    const rest = all.length - shown.length;
    if (rest > 0) {
      const more = mk('button', 'ssnotemoreb', rest + ' more');
      more.type = 'button';
      more.addEventListener('click', (e) => { e.stopPropagation(); openList(); });
      ul.append(more);
    }
    strip.replaceChildren(ul);
  }
  function drawLeave() {
    const j = N && N.leave;
    box.hidden = !j;
    if (!j) return;
    const parts = [mk('h3', '', 'Sync and exit')];
    if (!j.finished) {
      if (j.sync_off) parts.push(mk('p', 'sswarn', 'Live sync isn’t running in this tab, so what you changed since it stopped hasn’t gone out.'), mk('p', 'dim', 'Not safe to shut down yet: Start sync sends it.'));
      else parts.push(mk('p', '', String(j.words || '') + '…'), mk('p', 'dim', (j.secs || 0) + ' s'));
      if (j.late) parts.push(mk('p', 'dim', String(j.late)));
    } else {
      for (const l of Array.isArray(j.lines) ? j.lines : []) parts.push(mk('p', '', String(l)));
      if (j.shut) parts.push(mk('p', 'dim', String(j.shut)));
    }
    const row = mk('p', 'ssnotebtns');
    for (const label of Array.isArray(j.buttons) ? j.buttons : []) {
      const b = mk('button', '', String(label));
      b.type = 'button';
      b.dataset.a = label;
      b.disabled = !here;
      b.addEventListener('click', () => { b.disabled = true; act({ kind: 'leave', answer: label }); });
      row.append(b);
    }
    parts.push(row);
    if (!here) parts.push(mk('p', 'dim', 'Answer this in REAPER on the computer itself.'));
    box.replaceChildren(...parts);
  }
  let toastSeen = null, toastTimer = 0;
  function drawToast() {
    const t = N && N.toast;
    if (!t || t.id === toastSeen) return;
    toastSeen = t.id;
    // (no age check here: the server sends a toast only while it's being said, by its own clock. This browser's clock can be off from that
    // computer's: the laptop's page in the live checks ran 6.6 s ahead and dropped every toast. rt-notes)
    toast.textContent = String(t.text || '');
    toast.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { toast.hidden = true; }, 6000);
  }
  function count() { return asks().filter(answerable).length; }
  let drawn = '';
  function draw(force) {
    const key = JSON.stringify([N && N.notes, N && N.leave, engine]);
    if (force || key !== drawn) {
      drawn = key;
      drawStrip();
      if (!list.hidden) drawList();
      drawLeave();
    }
    const c = count();
    badge.hidden = !c;
    badge.textContent = c > 99 ? '99+' : String(c);
    bell.classList.toggle('sshas', c > 0);
    const project = !!engine && !!(N && N.undo);
    undoB.hidden = redoB.hidden = leaveB.hidden = !(here && project);
    leaveB.disabled = !!(N && N.leave);
    drawToast();
  }
  function openList() {
    drawList();
    const r = bell.getBoundingClientRect();
    list.style.top = Math.round(r.bottom + 4) + 'px';
    list.style.right = Math.max(4, Math.round(innerWidth - r.right)) + 'px';
    list.hidden = false;
    bell.setAttribute('aria-expanded', 'true');
  }
  function closeList() { list.hidden = true; bell.setAttribute('aria-expanded', 'false'); }
  bell.addEventListener('click', (e) => { e.stopPropagation(); if (list.hidden) openList(); else closeList(); });
  addEventListener('click', (e) => { if (!list.hidden && !list.contains(e.target)) closeList(); });
  addEventListener('keydown', (e) => { if (e.key === 'Escape') closeList(); });

  function take(s) {
    if (!s) return;
    if ('engine' in s) engine = !!s.engine;
    const t = s.topics || {};
    if ('notes' in t) {
      N = t.notes && typeof t.notes === 'object' ? t.notes : null;
    }
    draw();
  }
  addEventListener('ss-state', (e) => take(e.detail));
  addEventListener('ss-tabs', () => { if (window.ssTabs) take({ engine: ssTabs.engine(), topics: { notes: ssTabs.topics.notes } }); });
  setInterval(() => { if (asks().some((n) => typeof n.till === 'number')) draw(true); }, 1000);

  // (first: the note the REAPER window's strip names, the first that needs an answer: shell.js's stripWords, rt-c6)
  window.ssNotes = { count, open: openList, close: closeList, get: () => N, first: () => asks().find(answerable) || null };
})();
