// StudioSync's Home page for the studio: the studio's projects with who worked on each last, when and what; who's online and where; what's
// for you (mentions, to-dos that name you, this project's unread count); new takes and bounces; this room's last session; open any project
// here. Read from the "home" topic lib/webhome.lua builds while a page shows Home (it says so every 10 s); avatars and display names from
// profile.js. Sits in the Home view's left column above Who's here (moved in beside it), the chat stays on the right. A notification for a
// new message or mention when you allow them and the page is in the background (browsers allow it on this computer's own address only).
// Over the phone link (plain http: no browser notifications) a new mention shows as a banner and a short buzz, and the tab title counts new ones.
// A status line of your own ("back at 8") shows to everyone in Online now; each project says how many changes by others came in since this
// browser last had it in front. Everything a bandmate wrote goes in as text, never HTML. GPL-3.0-or-later. (James, rt; rt-p5)
// Your studios also carry the panel's Studios page (rt-people2): Invite people (Studio > People, people.js), Rename, Leave / Close, the
// closed or left ones with Delete my copy / Keep it, Getting started, the cloud-copy box on Start and Tailscale's sign-in on Join.
'use strict';
(() => {
  const main = document.querySelector('main'), here = document.getElementById('here');
  if (!main || !here || !window.ssTabs) return;
  const mk = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const P = () => window.ssProfiles;
  const nameOf = (u) => (P() ? P().name(u) : u);
  const av = (u, px) => (P() ? P().avatar(u, px) : mk('span'));

  // ---- the column: Home's cards, then Who's here ---------------------------------------------------------------------------------------
  const col = mk('div', 'hcol');
  const page = mk('section', 'home');
  page.id = 'home';
  page.setAttribute('aria-labelledby', 'home-h');
  main.prepend(col);
  col.append(page, here);
  main.classList.add('has-home');
  const head = mk('div', 'hhead');
  const meBtn = mk('button', 'hme');
  meBtn.type = 'button';
  meBtn.title = 'Your profile: picture, display name, colour';
  meBtn.setAttribute('aria-label', 'Your profile');
  const greet = mk('div', 'hgreet');
  const hello = mk('h2', 'hhello');
  hello.id = 'home-h';
  const sub = mk('div', 'dim hsub');
  greet.append(hello, sub);
  const notify = mk('button', 'hnotify', 'Notify me');
  notify.type = 'button';
  notify.title = 'A notification for new messages and mentions while this page is in the background';
  notify.hidden = !('Notification' in window) || !window.isSecureContext || Notification.permission !== 'default';
  if (!window.isSecureContext) notify.title = 'Pop-up notifications work on the computer’s own address; over this link a banner and the tab title tell you instead';
  head.append(meBtn, greet, notify);
  // a status line of your own: what others see next to you in Online now for a day
  const statusRow = mk('label', 'hstatusrow');
  const statusIn = mk('input', 'hstatusin');
  statusIn.type = 'text';
  statusIn.maxLength = 60;
  statusIn.placeholder = 'What are you up to? (back at 8, mixing tonight)';
  statusIn.setAttribute('aria-label', 'Your status line, shown to the band for a day');
  statusIn.autocomplete = 'off';
  statusRow.append(statusIn);
  let statusSent = null;
  function sendStatus() {
    const t = statusIn.value.trim();
    if (t === statusSent) return;
    statusSent = t;
    ssTabs.act('profile', { id: 's' + Date.now().toString(36), status: t }).catch(() => { statusSent = null; });
  }
  statusIn.addEventListener('change', sendStatus);
  statusIn.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); sendStatus(); statusIn.blur(); } });
  const banner = mk('div', 'hbanner');
  banner.setAttribute('role', 'status');
  banner.hidden = true;
  const note = mk('div', 'hnote dim');
  note.setAttribute('role', 'status');
  note.hidden = true;
  const air = mk('div', 'hair');
  air.setAttribute('role', 'status');
  air.hidden = true;
  // (no studio project open: Autostart answers, lib/weblobby.lua; and a tab in front that isn't shared yet. rt-ui2)
  const lobbyNote = mk('div', 'hlobby');
  lobbyNote.setAttribute('role', 'status');
  lobbyNote.hidden = true;
  const shareBar = mk('div', 'hshare');
  shareBar.hidden = true;
  const cards = mk('div', 'hcards');
  page.append(head, statusRow, banner, note, lobbyNote, shareBar, air, cards);
  function card(cls, title) {
    const c = mk('div', 'hcard ' + cls), h = mk('h3', '', title), body = mk('div', 'hbody');
    c.append(h, body);
    cards.append(c);
    return { c, h, body };
  }
  // The Studio tab (docs/rt/ui-web-plan.md 2.1, 2.4: rt-ui2): your studios, the studio's projects (views, search, stages, pins, archive),
  // then what's new (for you, online now, takes, mixes, the last session).
  const guide = card('hguidec', 'Getting started'); // (rt-people2: hidden once every step is done, or Hide this)
  guide.c.hidden = true;
  const studios = card('hstudios', 'Your studios'), proj = card('hprojects', 'Projects');
  const newH = mk('h3', 'hnewh', 'What’s new');
  cards.append(newH);
  const foryou = card('hfor', 'For you'), onl = card('honline', 'Online now'),
    takes = card('htakes', 'New takes'), bnc = card('hbounces', 'Mixes and stems'), last = card('hlast', 'Last session here');
  const here_ = () => !window.ssEnv || ssEnv.where !== 'remote'; // (this computer: in REAPER or its browser)
  const lobbyAct = (x) => ssTabs.act('home', { lobby: x });
  const btn = (text, title, cls) => { const b = mk('button', cls || '', text); b.type = 'button'; if (title) b.title = title; return b; };
  // the Projects bar: search, the view, New folder (made once: typing isn't lost when the list is drawn again)
  const tools = mk('div', 'hptools');
  const search = mk('input', 'hpsearch');
  search.type = 'search';
  search.placeholder = 'Search projects, folders, people';
  search.setAttribute('aria-label', 'Search projects');
  const seg = mk('span', 'hseg');
  seg.setAttribute('role', 'group');
  seg.setAttribute('aria-label', 'View');
  const VIEWS = [['recent', 'Recent'], ['folders', 'Folders'], ['stage', 'Stage']];
  let view = 'recent';
  try { view = localStorage.getItem('ss-studio-view') || 'recent'; } catch (e) {}
  if (!VIEWS.some(([v]) => v === view)) view = 'recent';
  const segBtns = VIEWS.map(([v, label]) => {
    const b = btn(label, null);
    b.dataset.view = v;
    b.addEventListener('click', () => { view = v; try { localStorage.setItem('ss-studio-view', v); } catch (e) {} drawProjects(); });
    seg.append(b);
    return b;
  });
  const newFolder = btn('New folder', 'A folder for projects, seen by everyone in this studio', 'hnewfolder');
  tools.append(search, seg, newFolder);
  const folderForm = mk('form', 'hform');
  folderForm.hidden = true;
  const folderIn = mk('input');
  folderIn.maxLength = 60;
  folderIn.placeholder = 'The folder’s name';
  folderIn.setAttribute('aria-label', 'New folder’s name');
  folderForm.append(folderIn, btn('Make it', null), btn('Cancel', null, 'hcancel'));
  folderForm.lastChild.addEventListener('click', () => { folderForm.hidden = true; });
  folderForm.querySelector('button').type = 'submit';
  folderForm.addEventListener('submit', (e) => { e.preventDefault(); const v = folderIn.value.trim(); if (v) lobbyAct({ newfolder: v }).catch(() => {}); folderIn.value = ''; folderForm.hidden = true; });
  newFolder.addEventListener('click', () => { folderForm.hidden = !folderForm.hidden; if (!folderForm.hidden) folderIn.focus(); });
  proj.c.insertBefore(folderForm, proj.body);
  proj.c.insertBefore(tools, folderForm);
  search.addEventListener('input', () => drawProjects());
  // this computer only (rt-wp79): New from template, Keep every project, and a delete of this computer's copy while it runs
  const tmpl = mk('select', 'htmpl');
  tmpl.title = 'A new tab with a template’s tracks, routing and plug-ins (made with Save as studio template). Name it and share it with the studio as usual.';
  tmpl.setAttribute('aria-label', 'New from template');
  tmpl.addEventListener('change', () => { const t = tmpl.value; tmpl.value = ''; if (t) lobbyAct({ template: t }).catch(() => {}); });
  const keepL = mk('label', 'hkeepall'), keepC = mk('input');
  keepC.type = 'checkbox';
  keepL.append(keepC, document.createTextNode(' Keep every project on this computer'));
  keepL.title = 'Downloads every project in full, not just the ones you open: good for a computer that stays on, so new collaborators always have a source. A project you delete here stays away. Off: every project’s listing comes, and a project in full once you open it here.';
  keepC.addEventListener('change', () => lobbyAct({ keep_all: keepC.checked }).catch(() => {}));
  tools.append(tmpl, keepL);
  const copyLine = mk('div', 'hcopy dim');
  copyLine.setAttribute('role', 'status');
  copyLine.hidden = true;
  proj.c.insertBefore(copyLine, proj.body);
  function drawProjTools(lob) {
    const ts = here_() && lob && lob.templates || [];
    tmpl.hidden = !ts.length;
    if (tmpl.dataset.k !== JSON.stringify(ts)) { // (made again only when the list changes: an open dropdown isn't shut every redraw)
      tmpl.dataset.k = JSON.stringify(ts);
      tmpl.replaceChildren(Object.assign(mk('option', '', 'New from template…'), { value: '' }), ...ts.map((t) => Object.assign(mk('option', '', t), { value: t })));
    }
    keepL.hidden = !here_() || !lob;
    keepC.checked = !!(lob && lob.keep_all);
    copyLine.hidden = !(lob && lob.copy);
    copyLine.replaceChildren();
    if (lob && lob.copy) {
      // (a page in a browser: REAPER's question box is in REAPER's own window, which someone at the browser may not see. rt-c7)
      const inBrowser = window.ssEnv && ssEnv.where !== 'reaper';
      copyLine.append(mk('span', '', lob.copy.words + (inBrowser ? '… REAPER asks before each project goes, in its own window' + (here_() ? ': look there.' : ' on ' + (((ssTabs.topics.env || {}).computer) || 'the studio’s computer') + '.')
        : '… (REAPER asks before each project goes)')));
      if (here_()) {
        const s = btn('Stop', 'Stop deleting: what’s gone already stays in the Recycle Bin or Trash', 'hcancel');
        s.addEventListener('click', () => { s.disabled = true; lobbyAct({ local_stop: true }).catch(() => { s.disabled = false; }); });
        copyLine.append(s);
      }
    }
  }
  // Delete my local copy (a project, or what's in a folder): lib/localcopy.lua's job, which asks in REAPER project by project
  const delCopy = (x, b) => { b.disabled = true; lobbyAct({ local_delete: x }).catch(() => { b.disabled = false; }); };
  // Your studios: Start a studio and Paste a join code, on this computer only (they change this computer and may open REAPER's own boxes)
  const studioForms = mk('div', 'hstudforms');
  const startB = btn('Start a studio', 'Its own shared folder, projects and collaborators. You only need another for different people or a project of its own.');
  const joinB = btn('Paste a join code', 'Someone invited you: paste what they sent');
  const startF = mk('form', 'hform'), joinF = mk('form', 'hform');
  startF.hidden = joinF.hidden = true;
  const startIn = mk('input');
  startIn.maxLength = 80;
  startIn.placeholder = 'Its name (a band, a project, whoever it’s with)';
  startIn.setAttribute('aria-label', 'The new studio’s name');
  const joinIn = mk('textarea');
  joinIn.rows = 3;
  joinIn.maxLength = 8000;
  joinIn.placeholder = 'The message they sent, or the line starting studiosync-join. Only one from someone you know: it connects this computer to theirs.';
  joinIn.setAttribute('aria-label', 'Join code');
  // (the panel's "Keep a copy on <drive>" box on Start, and its "Sign in?" for an invitation with a Tailscale guest key on Join: rt-people2)
  const tick = (cls, text) => { const l = mk('label', 'htick ' + cls), c = mk('input'); c.type = 'checkbox'; l.append(c, mk('span', 'dim', text)); return [l, c]; };
  const [driveL, driveC] = tick('hdrive', 'Keep a copy in your cloud drive');
  driveL.title = 'Makes the studio’s folder in your cloud drive too: what someone does alone reaches the others whenever they next open the project. You share the folder with them there, able to edit.';
  const [tsL, tsC] = tick('hts', 'Also sign this computer in to their Tailscale network as a guest, for as long as they invited you');
  tsL.title = 'So Time-sync and Jam reach them. If you use Tailscale for anything else, switch back from its menu afterwards.';
  tsL.hidden = true;
  joinIn.addEventListener('input', () => { tsL.hidden = !/tskey-auth-/.test(joinIn.value); });
  for (const [f, inp, label, extra] of [[startF, startIn, 'Start', driveL], [joinF, joinIn, 'Join', tsL]]) {
    const go = btn(label, null);
    go.type = 'submit';
    const no = btn('Cancel', null, 'hcancel');
    no.addEventListener('click', () => { f.hidden = true; });
    f.append(inp, extra, go, no);
  }
  startF.addEventListener('submit', (e) => { e.preventDefault(); const v = startIn.value.trim(); if (v) { lobbyAct({ start: v, drive: driveC.checked }).catch(() => {}); startIn.value = ''; startF.hidden = true; } });
  joinF.addEventListener('submit', (e) => { e.preventDefault(); const v = joinIn.value.trim(); if (v) { lobbyAct({ join: v, tailscale: !tsL.hidden && tsC.checked }).catch(() => {}); joinIn.value = ''; tsL.hidden = true; tsC.checked = false; joinF.hidden = true; } });
  startB.addEventListener('click', () => { joinF.hidden = true; startF.hidden = !startF.hidden; if (!startF.hidden) startIn.focus(); });
  joinB.addEventListener('click', () => { startF.hidden = true; joinF.hidden = !joinF.hidden; if (!joinF.hidden) joinIn.focus(); });
  studioForms.append(startB, joinB, startF, joinF);
  studios.c.append(studioForms);
  const hereH = here.querySelector('h2');
  if (hereH) hereH.textContent = 'In this project';
  meBtn.addEventListener('click', () => P() && P().edit());
  notify.addEventListener('click', () => { Notification.requestPermission().then(() => { notify.hidden = Notification.permission !== 'default'; }); });

  // ---- talking to Live sync ------------------------------------------------------------------------------------------------------------
  const onHome = () => !main.hidden && !document.hidden;
  // since you were last here: when this browser last had each project in front (kept here; the computer counts others' changes after it)
  let sinceMap = {};
  try { sinceMap = JSON.parse(localStorage.getItem('ss-home-since') || '{}') || {}; } catch (e) {}
  function stamp() { // (the project in front now counts as seen now)
    if (!H || !H.song || document.hidden) return;
    sinceMap[H.song] = new Date().toISOString().replace(/\.\d+Z$/, 'Z');
    const keys = Object.keys(sinceMap);
    if (keys.length > 40) delete sinceMap[keys[0]];
    try { localStorage.setItem('ss-home-since', JSON.stringify(sinceMap)); } catch (e) {}
  }
  const want = () => { if (onHome()) { ssTabs.act('home', { want: true, since: sinceMap }).catch(() => {}); stamp(); } };
  setInterval(want, 10000);
  document.addEventListener('visibilitychange', () => { want(); draw(true); });
  new MutationObserver(() => { want(); draw(true); }).observe(main, { attributes: true, attributeFilter: ['hidden'] });

  // ---- words ---------------------------------------------------------------------------------------------------------------------------
  function ago(iso) {
    const t = Date.parse(iso || '');
    if (isNaN(t)) return '';
    const s = Math.max(0, (Date.now() - t) / 1000), d = new Date(t);
    if (s < 60) return 'just now';
    if (s < 3600) return Math.floor(s / 60) + ' min ago';
    if (s < 6 * 3600) return Math.floor(s / 3600) + ' h ago';
    const hm = d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    if (d.toDateString() === new Date().toDateString()) return 'today ' + hm;
    if (d.toDateString() === new Date(Date.now() - 86400000).toDateString()) return 'yesterday ' + hm;
    return d.toLocaleDateString([], { month: 'short', day: 'numeric' }) + (s < 7 * 86400 ? ' ' + hm : '');
  }
  const full = (iso) => { const d = new Date(iso || ''); return isNaN(d) ? '' : d.toLocaleString(); };
  function when(iso) { const s = mk('time', 'dim hwhen', ago(iso)); s.dateTime = iso || ''; s.title = full(iso); return s; }
  function hi() {
    const h = new Date().getHours();
    return h < 5 ? 'Late session' : h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening';
  }
  const where = (song, room) => song + (room ? ' / ' + room : '');
  function who(u) { const s = mk('span', 'hwho'); s.dataset.avUser = u; s.dataset.avSize = '20'; s.append(mk('span', 'hname', nameOf(u))); return s; }
  function empty(body, text) { body.append(mk('p', 'dim hempty', text)); }

  // ---- seen mentions (this browser) and notifications --------------------------------------------------------------------------------
  let seen = '';
  try { seen = localStorage.getItem('ss-home-seen') || ''; } catch (e) {}
  let lastTop = null, lastMention = null, H = null;
  function markSeen() {
    if (!H || !onHome()) return;
    const top = (H.mentions || [])[0];
    if (top && top.time && top.time > seen) { seen = top.time; try { localStorage.setItem('ss-home-seen', seen); } catch (e) {} }
  }
  setInterval(() => { markSeen(); badge(); }, 3000);
  // Where the browser won't pop a notification (plain http over the phone link, or not allowed): a banner on the page and a short buzz.
  const popups = () => 'Notification' in window && window.isSecureContext && Notification.permission === 'granted';
  let bannerT = 0;
  function soft(m) {
    banner.textContent = nameOf(m.user) + ' mentioned you' + (m.where ? ' · ' + m.where : '') + ': ' + m.text;
    banner.hidden = false;
    clearTimeout(bannerT);
    bannerT = setTimeout(() => { banner.hidden = true; }, 12000);
    try { if (navigator.vibrate) navigator.vibrate(120); } catch (e) {}
  }
  banner.addEventListener('click', () => { banner.hidden = true; });
  function notifyNew(h) {
    const top = (h.recent || [])[0], men = (h.mentions || [])[0];
    if (!popups() && lastMention !== null && men && men.id !== lastMention) soft(men);
    const can = popups() && document.hidden;
    if (lastTop !== null && top && top.id !== lastTop && can) {
      const isMen = men && men.id === top.id;
      try { new Notification(nameOf(top.user) + (isMen ? ' mentioned you' : '') + (top.where ? ' · ' + top.where : ''), { body: top.text, tag: 'ss-' + top.id }); } catch (e) {}
    } else if (lastMention !== null && men && men.id !== lastMention && can) {
      try { new Notification(nameOf(men.user) + ' mentioned you', { body: men.text, tag: 'ss-' + men.id }); } catch (e) {}
    }
    lastTop = top ? top.id : ''; lastMention = men ? men.id : '';
  }
  function badge() {
    // (the chat's index counts mentions among its unread already; without it, mentions not yet seen here add to this project's count)
    const n = H ? (H.unread || 0) + (H.unread_by ? 0 : (H.mentions || []).filter((m) => (m.time || '') > seen).length) : 0;
    document.title = (n ? '(' + n + ') ' : '') + 'StudioSync';
    const tab = document.querySelector('nav.tabs .tab');
    if (!tab) return;
    let b = tab.querySelector('.hbadge');
    if (!n) { if (b) b.remove(); return; }
    if (!b) { b = mk('span', 'hbadge'); tab.append(b); }
    b.textContent = n > 99 ? '99+' : String(n);
    b.setAttribute('aria-label', n + ' new for you');
  }

  // ---- drawing -------------------------------------------------------------------------------------------------------------------------
  function open(song, room, btn) {
    btn.disabled = true;
    btn.textContent = 'Opening…';
    ssTabs.act('home', { open: { song, room: room || 'main' } }).catch(() => { btn.textContent = 'Couldn’t reach Live sync'; })
      .finally(() => setTimeout(() => { btn.disabled = false; btn.textContent = btn.dataset.label; }, 4000));
  }
  function openBtn(p) {
    if (p.current) {
      const b = mk('button', 'hopen hcur', 'Project view');
      b.type = 'button';
      b.title = 'The shared arrange view of this project';
      b.addEventListener('click', () => ssTabs.go('project/arrange')); // (the shell's Project > Arrange: tabs.js, rt-ui1)
      return b;
    }
    const b = mk('button', 'hopen', p.open ? 'Switch to it' : 'Open');
    b.type = 'button';
    b.dataset.label = b.textContent;
    b.title = p.open ? 'It’s open in another tab here: bring it to the front' : 'Open it in REAPER on this computer';
    b.addEventListener('click', () => open(p.name, null, b));
    return b;
  }
  // ---- the Studio tab's studios and projects (rt-ui2) ------------------------------------------------------------------------------------
  let showFolders = false;
  try { showFolders = localStorage.getItem('ss-show-folders') === '1'; } catch (e) { /* (no storage) */ }
  function drawStudios(lob) {
    const b = studios.body;
    b.replaceChildren();
    studioForms.hidden = !here_();
    if (!lob) { empty(b, 'Asking for your studios…'); return; }
    const ul = mk('ul', 'hstudlist');
    for (const s of lob.studios || []) {
      const li = mk('li', 'hstud' + (s.current ? ' current' : ''));
      li.append(mk('span', 'hsname', s.name));
      if (s.role && s.role !== 'member') li.append(mk('span', 'dim hsrole', s.role));
      const meta = [s.projects != null ? s.projects + (s.projects === 1 ? ' project' : ' projects') : null, s.waiting ? 'waiting to be let in' : null,
        (s.people || []).length ? s.people.map(nameOf).join(', ') : null].filter(Boolean).join(' · ');
      li.append(mk('span', 'dim hsmeta', meta));
      if (showFolders && (s.folder || s.drive)) li.append(mk('span', 'dim hsmeta hsfolder', [s.folder ? 'Folder: ' + s.folder : null, s.drive ? 'Drive: ' + s.drive : null].filter(Boolean).join('  ·  ')));
      if (s.quiet) li.append(mk('span', 'hsmeta hsquiet', 'Nobody in it has been online for ' + s.quiet + ' days. It may have been closed, or you taken out: if so, Leave.'));
      if (s.current) li.append(mk('span', 'badge drv', 'you’re working in this one'));
      else {
        const o = btn('Open', 'Show its projects, and work in it from now on (new projects go to it)', 'hopen');
        o.addEventListener('click', () => { o.disabled = true; lobbyAct({ use: s.id }).catch(() => { o.disabled = false; }); });
        li.append(o);
      }
      if (here_()) li.append(...studioActs(s)); // (Invite, Rename, Leave / Close: this computer only, rt-people2)
      ul.append(li);
    }
    if ((lob.studios || []).length) {
      b.append(ul);
      // (a studio's name is StudioSync's: Rename changes it for everyone and leaves its folders as they are. This shows those: the panel's box, rt-c7)
      const fl = mk('label', 'htick hsfolders'), fc = mk('input');
      fc.type = 'checkbox'; fc.checked = showFolders;
      fl.title = 'Each studio’s folder on this computer, and in your cloud drive, under its name. Renaming a studio changes only the name StudioSync shows, for everyone: its folders keep the name they were made with, so nothing has to move.';
      fc.addEventListener('change', () => { showFolders = fc.checked; try { localStorage.setItem('ss-show-folders', showFolders ? '1' : ''); } catch (e) { /* (no storage: this view only) */ } drawStudios(lob); });
      fl.append(fc, mk('span', '', 'Show folder names'));
      b.append(fl);
    } else empty(b, 'You’re not in a studio yet. Start one, or paste the join code someone sent you.');
    if (lob.said && lob.said.text) b.append(mk('p', 'hsaid' + (lob.said.ok ? ' dim' : ' bad'), lob.said.text));
    if (lob.drive && startF.hidden) { driveL.lastChild.textContent = 'Keep a copy on ' + lob.drive.label; driveC.checked = !!lob.drive.on; }
    // closed or left: Delete my copy / Keep it, hide this (the panel's Studios page)
    if (here_() && (lob.old || []).length) {
      b.append(mk('h4', 'hgroup', 'Closed or left'), mk('p', 'dim hempty', 'Nothing syncs here any more. Your copy stays until you delete it.'));
      const ol = mk('ul', 'hstudlist hold');
      for (const o of lob.old) {
        const li = mk('li', 'hstud');
        li.dataset.key = o.key;
        li.append(mk('span', 'hsname', o.name));
        const del = btn('Delete my copy', o.can ? 'It goes to the Recycle Bin or Trash. Nobody else’s copy is touched.' : o.why, 'hdel');
        del.disabled = !o.can;
        del.addEventListener('click', () => {
          if (!confirm('Delete this computer’s copy of ' + o.name + '?\n\nIt goes to the Recycle Bin or Trash. Nobody else’s copy is touched.')) return;
          del.disabled = true; lobbyAct({ delete: o.key, sure: true }).catch(() => { del.disabled = false; });
        });
        const keep = btn('Keep it, hide this', 'It stays on this computer; it just leaves this list', 'hkeep');
        keep.addEventListener('click', () => { keep.disabled = true; lobbyAct({ keep: o.key }).catch(() => { keep.disabled = false; }); });
        li.append(del, keep);
        if (!o.can && o.why) li.append(mk('span', 'dim hsmeta', o.why));
        ol.append(li);
      }
      b.append(ol);
    }
  }
  function studioActs(s) {
    const out = [];
    if (s.current) {
      const p = btn('Invite people', 'Invite a collaborator or a guest, invitation links, and the studio’s guests', 'hpeople');
      p.addEventListener('click', () => ssTabs.go('studio/people'));
      out.push(p);
    }
    const manage = s.role && s.role !== 'member', owner = s.role === 'owner';
    if (manage && !s.waiting) {
      const r = btn('Rename', 'Everyone in it sees the new name. Its folder names, here and in the cloud drive, stay as they are.', 'hrename');
      r.addEventListener('click', () => {
        const name = prompt('A new name for ' + s.name, s.name);
        if (name && name.trim() && name.trim() !== s.name) lobbyAct({ rename: { studio: s.id, name: name.trim() } }).catch(() => {});
      });
      out.push(r);
    }
    const l = btn(owner ? 'Close' : 'Leave', owner ? 'End it for everyone: every computer stops syncing it, and everyone keeps their copy. To stay and leave it to someone else, make them the owner in Who’s here.'
      : 'This computer stops syncing it. You keep your copy, and someone can invite you again.', 'hleave' + (owner ? ' bad' : ''));
    l.addEventListener('click', () => {
      const q = owner ? 'Close ' + s.name + ' for everyone?\n\nEvery computer stops syncing it. Everyone keeps their copy, and its projects stay open as ordinary projects.'
        : 'Leave ' + s.name + '?\n\nThis computer stops syncing it. Your copy stays on this computer, and its projects stay open as ordinary projects. Someone can invite you again.';
      if (confirm(q)) { l.disabled = true; lobbyAct({ leave: s.id, sure: true }).catch(() => { l.disabled = false; }); }
    });
    out.push(l);
    return out;
  }
  // Getting started (the panel's first-run checklist): each step ticks itself from what's on disk; Hide this
  function drawChecklist(lob) {
    const c = guide.body;
    c.replaceChildren();
    guide.c.hidden = !(lob && (lob.checklist || []).length);
    if (guide.c.hidden) return;
    const ol = mk('ol', 'hguide');
    for (const x of lob.checklist) { const li = mk('li', x.done ? 'done dim' : '', (x.done ? '✓ ' : '') + x.text); ol.append(li); }
    c.append(ol);
    if (here_()) {
      const h = btn('Hide this', 'It doesn’t come back', 'hcancel');
      h.addEventListener('click', () => { h.disabled = true; lobbyAct({ checklist: 'hide' }).catch(() => { h.disabled = false; }); });
      c.append(h);
    }
  }
  let openMenu = null, archOpen = false; // (a project's open ⋯ menu and the Archived fold: kept over a redraw)
  function projMenu(p, h) {
    const det = mk('details', 'hpmore');
    const sum = mk('summary', 'hpmorebtn', '⋯');
    sum.title = 'Pin, stage, folder, rooms, archive';
    sum.setAttribute('aria-label', 'More for ' + p.name);
    det.append(sum);
    det.open = openMenu === p.name;
    det.addEventListener('toggle', () => { if (det.open) openMenu = p.name; else if (openMenu === p.name) openMenu = null; });
    const box = mk('div', 'hpmenu');
    const send = (x) => { openMenu = null; lobbyAct(Object.assign({ song: p.name }, x)).catch(() => {}); };
    const pin = btn(p.pinned ? 'Unpin' : 'Pin to the top', 'For you only: pinned projects come first');
    pin.addEventListener('click', () => send({ pin: !p.pinned }));
    const row = (label, el) => { const l = mk('label', 'hprow'); l.append(mk('span', 'dim', label), el); return l; };
    const st = mk('select');
    for (const s of [''].concat(h.stages || [])) { const o = mk('option', '', s || '(none)'); o.value = s; st.append(o); }
    st.value = p.stage || '';
    st.addEventListener('change', () => send({ stage: st.value }));
    const fs = mk('select');
    for (const f of [''].concat(h.folders || [])) { const o = mk('option', '', f || '(no folder)'); o.value = f; fs.append(o); }
    const nf = mk('option', '', 'New folder…');
    nf.value = '\u0000new';
    fs.append(nf);
    fs.value = p.folder || '';
    const fin = mk('input');
    fin.hidden = true;
    fin.maxLength = 60;
    fin.placeholder = 'New folder: type, then Enter';
    fin.setAttribute('aria-label', 'New folder for ' + p.name);
    fs.addEventListener('change', () => { if (fs.value === '\u0000new') { fin.hidden = false; fin.focus(); } else send({ folder: fs.value }); });
    fin.addEventListener('keydown', (e) => { if (e.key === 'Enter' && fin.value.trim()) { e.preventDefault(); send({ folder: fin.value.trim() }); } });
    box.append(pin, row('Stage', st), row('Folder', fs), fin);
    // Open a room (the panel's project menu): every room but the one Open goes to, or the one you're in (rt-wp79: the project you're in too)
    for (const r of (p.roomnames || []).filter((x) => x !== (p.current ? h.room || 'main' : 'main'))) {
      const rb = btn('Open room ' + r, 'Open ' + p.name + ', room ' + r, 'hroom');
      rb.dataset.label = rb.textContent;
      rb.addEventListener('click', () => open(p.name, r, rb));
      box.append(rb);
    }
    const ar = btn(p.archived ? 'Unarchive' : 'Archive', p.archived ? 'Back in the list' : 'For you only: folded away at the end of the list');
    ar.addEventListener('click', () => send({ archive: !p.archived }));
    box.append(ar);
    if (here_()) {
      const d = btn(p.full ? 'Delete my local copy…' : 'Only its listing is here', p.full ? 'This computer’s copy goes to the Recycle Bin or Trash once another copy is confirmed; REAPER asks first. Nothing changes for anyone else, and opening it brings it back.'
        : 'Open it to bring the rest', 'hdelcopy');
      d.disabled = !p.full;
      d.addEventListener('click', () => { openMenu = null; delCopy({ song: p.name }, d); });
      box.append(d);
    }
    det.append(box);
    return det;
  }
  function projCard(p) {
    const li = mk('li', 'hproj' + (p.current ? ' current' : '') + (p.pinned ? ' pinned' : ''));
    const top = mk('div', 'hptop');
    top.append(mk('span', 'hpname', p.name));
    if (p.pinned) { const pn = mk('span', 'hpin', '📌'); pn.title = 'Pinned'; pn.setAttribute('aria-label', 'Pinned'); top.append(pn); }
    if (p.stage) top.append(mk('span', 'hstage s-' + String(p.stage).toLowerCase(), p.stage));
    if (p.current) top.append(mk('span', 'badge drv', 'you’re here'));
    const faces = mk('span', 'hfaces');
    for (const x of p.online || []) {
      const fspan = mk('span', 'hface' + (x.rec ? ' rec' : ''));
      fspan.append(av(x.user, 22));
      fspan.title = nameOf(x.user) + (x.room ? ' in ' + x.room : '') + (x.rec ? ', recording' : x.play ? ', playing' : '');
      faces.append(fspan);
    }
    top.append(faces);
    li.append(top);
    const ln = mk('div', 'hplast' + (p.last ? '' : ' dim'));
    if (p.last) {
      if (p.last.user) ln.append(who(p.last.user));
      ln.append(mk('span', 'hwhat', (p.last.what || 'worked on it') + (p.last.room && p.last.room !== 'main' ? ' (' + p.last.room + ')' : '')), when(p.last.time));
    } else ln.append(mk('span', '', 'Nothing yet.'));
    if (p.folder) ln.append(mk('span', 'dim hpfolder', p.folder));
    li.append(ln);
    if (!p.current && p.since > 0) {
      const sn = mk('div', 'hsince', (p.since >= 40 ? '40+' : p.since) + (p.since === 1 ? ' change' : ' changes') + ' by others since you were last here');
      sn.title = 'Since ' + full(p.since_at);
      li.append(sn);
    }
    const acts = mk('div', 'hpacts');
    acts.append(openBtn(p), mk('span', 'hpinv'), projMenu(p, H)); // (.hpinv: invite.js puts Ask... and Link there)
    li.append(acts);
    return li;
  }
  function matches(p, q) {
    if (!q) return true;
    const hay = [p.name, p.folder || '', p.stage || '', p.last && p.last.user ? p.last.user + ' ' + nameOf(p.last.user) : '',
      ...(p.online || []).map((x) => x.user + ' ' + nameOf(x.user))].join(' ').toLowerCase();
    return q.split(/\s+/).every((w) => hay.includes(w));
  }
  // [[heading, projects]] in order: the given names first (the studio's folders, or the stages), the rest by name, none last
  function groupBy(list, key, order, none) {
    const by = new Map();
    for (const p of list) { const k = key(p); if (!by.has(k)) by.set(k, []); by.get(k).push(p); }
    const names = [...new Set([...order, ...[...by.keys()].sort((a, z) => a.localeCompare(z))])].filter((k) => k !== '' && by.has(k));
    if (by.has('')) names.push('');
    return names.map((k) => [k || none, by.get(k), k]);
  }
  // A folder's heading in the Folders view: on this computer, Delete my local copies of what's in it, and Remove this folder once it's empty
  function folderHead(name, n, key) {
    const h4 = mk('h4', 'hgroup', name + ' (' + n + ')');
    if (!key || !here_()) return h4;
    const hd = mk('div', 'hfolderhead');
    hd.dataset.folder = key;
    hd.append(h4);
    if (n) {
      const d = btn('Delete my local copies…', 'This computer’s copies of what’s in it, each once another copy is confirmed; REAPER asks before each. Nothing changes for anyone else.', 'hdelcopy');
      d.addEventListener('click', () => delCopy({ folder: key }, d));
      hd.append(d);
    } else {
      const r = btn('Remove this folder', 'It has no projects: it goes for everyone in the studio', 'hrmfolder');
      r.addEventListener('click', () => { if (confirm('Remove the folder ' + key + ' for everyone in the studio?')) { r.disabled = true; lobbyAct({ rmfolder: key, sure: true }).catch(() => { r.disabled = false; }); } });
      hd.append(r);
    }
    return hd;
  }
  function drawProjects() {
    const h = H, pl = proj.body;
    for (const b of segBtns) b.setAttribute('aria-pressed', String(b.dataset.view === view));
    pl.replaceChildren();
    if (!h) return;
    const q = search.value.trim().toLowerCase();
    const all = (h.projects || []).filter((p) => matches(p, q));
    const live = all.filter((p) => !p.archived), arch = all.filter((p) => p.archived);
    live.sort((a, z) => (z.pinned ? 1 : 0) - (a.pinned ? 1 : 0)); // (pinned first; the order the computer sent, last worked on first, kept)
    const groups = view === 'folders' ? groupBy(live, (p) => p.folder || '', h.folders || [], 'No folder')
      : view === 'stage' ? groupBy(live, (p) => p.stage || '', h.stages || [], 'No stage') : [['', live]];
    for (const [name, ps, key] of groups) {
      if (view !== 'recent') pl.append(view === 'folders' ? folderHead(name, ps.length, key) : mk('h4', 'hgroup', name + ' (' + ps.length + ')'));
      const ul = mk('ul', 'hprojlist');
      for (const p of ps) ul.append(projCard(p));
      pl.append(ul);
    }
    if (view === 'folders' && !q) { // (a folder with nothing in it yet: the panel lists it too, "Empty: drag a project here")
      const used = new Set((h.projects || []).map((p) => p.folder || ''));
      for (const f of (h.folders || []).filter((x) => !used.has(x))) pl.append(folderHead(f, 0, f), mk('p', 'dim hempty', 'Empty: move a project here from its ⋯ menu.'));
    }
    if (!live.length) empty(pl, q ? 'No project matches “' + search.value.trim() + '”.' : (h.projects || []).length ? 'Every project here is archived.' : 'No projects in this studio yet.');
    if (arch.length) {
      const det = mk('details', 'harch');
      det.append(mk('summary', 'dim', 'Archived (' + arch.length + ')'));
      const ul = mk('ul', 'hprojlist');
      for (const p of arch) ul.append(projCard(p));
      det.append(ul);
      det.open = archOpen || !!q;
      det.addEventListener('toggle', () => { if (!q) archOpen = det.open; });
      pl.append(det);
    }
  }
  // No studio project open (Autostart answers: lib/weblobby.lua) and a tab in front that isn't shared yet (2.3: "Share with <studio>")
  function drawLobby(h, e) {
    const f = e.front || {}, noProject = e.front ? !f.project : !h.song;
    lobbyNote.hidden = !noProject;
    if (noProject) lobbyNote.textContent = here_() ? 'No studio project is open in REAPER: open one below.'
      : 'No studio project is open on ' + (e.computer || 'the computer serving this page') + ': open one below and it opens there.';
    const unshared = noProject && !!e.front && !f.shared;
    shareBar.hidden = !unshared;
    shareBar.replaceChildren();
    if (!unshared) return;
    const nm = (f.name || '').replace(/\.rpp$/i, '');
    if (f.point) { // (History's Open this point in REAPER: a copy of its own, never shared; Close it here, rt-c7)
      shareBar.append(mk('span', '', '“' + nm + '” is a point from History, open in a tab of its own: nothing in it is synced.'));
      if (here_()) {
        const c = btn('Close this tab', 'Closes it in REAPER without asking. Nothing in it reaches anyone, so nothing is lost for the others.', 'hcancel hclosept');
        c.addEventListener('click', () => { c.disabled = true; lobbyAct({ close_point: true }).catch(() => { c.disabled = false; }); });
        shareBar.append(c);
      }
      return;
    }
    shareBar.append(mk('span', '', (nm ? '“' + nm + '”' : 'The project in front') + (here_() ? ' is open in REAPER and isn’t shared yet.' : ' is open on ' + (e.computer || 'that computer') + ' and isn’t shared yet.')));
    if (here_() && h.studio) {
      const s = btn('Share with ' + h.studio, 'Share it with this studio: REAPER asks the rest (lanes, format, names)', 'hopen');
      s.addEventListener('click', () => { s.disabled = true; lobbyAct({ share: true }).catch(() => { s.disabled = false; }); });
      shareBar.append(s);
    }
  }
  let lastH = null, lastP = null, lastL = null, lastE = '';
  function draw(force) {
    const h = ssTabs.topics.home, prof = ssTabs.topics.profiles, lob = ssTabs.topics.lobby, e = ssTabs.topics.env || {};
    const eKey = JSON.stringify([e.computer, e.studio, e.front && [e.front.name, e.front.project, e.front.shared, e.front.point]]); // (env moves every second: only these)
    if (!force && h === lastH && prof === lastP && lob === lastL && eKey === lastE) return;
    lastH = h; lastP = prof; lastL = lob; lastE = eKey; H = h || null;
    const me = (h && h.me) || (prof && prof.me) || '';
    // the head
    meBtn.replaceChildren(me ? av(me, 40) : mk('span', 'av', '?'));
    hello.textContent = hi() + (me ? ', ' + nameOf(me) : '');
    const inOther = h && !h.song && e.front && e.front.project; // (Live sync runs for a project of another studio than the one shown)
    sub.textContent = h ? [h.studio, h.song ? 'in ' + where(h.song, h.room) : inOther ? 'you’re in ' + e.front.project + (e.studio ? ' (' + e.studio + ')' : '') : null].filter(Boolean).join(' · ') : '';
    if (!h) { cards.hidden = true; air.hidden = true; lobbyNote.hidden = shareBar.hidden = true; if (onHome()) sub.textContent = 'Asking StudioSync…'; badge(); return; }
    cards.hidden = false;
    drawLobby(h, e);
    drawStudios(lob);
    drawChecklist(lob);
    drawProjTools(lob);
    note.hidden = !h.opened;
    if (h.opened) note.textContent = (h.opened.said ? h.opened.said : 'Opening ' + where(h.opened.song, h.opened.room) + ' on that computer…');
    // (your own status, unless you're typing one)
    const mine = prof && prof.people && prof.people[me];
    if (document.activeElement !== statusIn && statusIn.value !== ((mine && mine.status) || '')) { statusIn.value = (mine && mine.status) || ''; statusSent = statusIn.value; }
    if (h.error) sub.textContent = 'Home couldn’t be read here: ' + h.error;
    // on air: anyone recording or playing anywhere
    const rec = (h.online || []).filter((x) => x.rec), play = (h.online || []).filter((x) => x.play && !x.rec);
    air.hidden = !rec.length && !play.length;
    air.className = 'hair' + (rec.length ? ' rec' : ' play');
    air.textContent = rec.length ? 'On air: ' + rec.map((x) => nameOf(x.user) + ' recording in ' + where(x.song, x.room)).join(', ')
      : play.map((x) => nameOf(x.user) + ' is playing ' + where(x.song, x.room)).join(', ');
    // for you
    const f = foryou.body;
    f.replaceChildren();
    if (h.unread) {
      const by = (h.unread_by || []).map((c) => (c.kind === 'ch' ? '#' : '') + c.name + ' ' + c.n).join(' · ');
      const u = mk('button', 'hunread', h.unread + (h.unread === 1 ? ' unread message' : ' unread messages') + (h.unread_by ? '' : ' in this project')
        + (h.unread_at ? ' (' + h.unread_at + ' mention' + (h.unread_at === 1 ? '' : 's') + ' of you)' : ''));
      if (by) u.append(mk('span', 'dim hby', by));
      u.type = 'button';
      u.title = 'Since you last read them';
      u.addEventListener('click', () => { ssTabs.go('chat'); const t = document.getElementById('text'); if (t) t.focus(); }); // (the Chat tab: rt-ui1)
      f.append(u);
    }
    if ((h.mentions || []).length) {
      f.append(mk('h4', '', 'Mentions'));
      const ul = mk('ul', 'hlist');
      for (const m of h.mentions) {
        const li = mk('li', (m.time || '') > seen ? 'new' : '');
        const top = mk('div', 'hline');
        top.append(who(m.user), m.where ? mk('span', 'dim hwhere', m.where) : '', when(m.time));
        li.append(top, mk('div', 'hmtext', m.text));
        ul.append(li);
      }
      f.append(ul);
    }
    if ((h.todos || []).length) {
      f.append(mk('h4', '', 'To-dos for you'));
      const ul = mk('ul', 'hlist');
      for (const d of h.todos) {
        const li = mk('li');
        const top = mk('div', 'hline');
        top.append(mk('span', 'htodo', '☐'), mk('span', 'hmtext', d.text));
        li.append(top, mk('div', 'dim hmeta', 'from ' + nameOf(d.user) + (d.where ? ' · ' + d.where : '') + ' · ' + ago(d.time)));
        ul.append(li);
      }
      f.append(ul);
    }
    if (!f.childNodes.length) empty(f, 'All caught up. Mention someone with @name in the chat, or put @name in a to-do to give it to them.');
    // online
    const o = onl.body;
    o.replaceChildren();
    const others = (h.online || []).filter((x) => !x.me);
    const chips = mk('ul', 'hchips');
    for (const x of h.online || []) {
      const li = mk('li', 'hchip' + (x.me ? ' me' : '') + (x.rec ? ' rec' : x.play ? ' play' : '') + (x.away ? ' away' : ''));
      li.append(who(x.user));
      const other = x.me && x.user !== me; // (another of your computers: lib/persons.lua, rt-people)
      li.append(mk('span', 'dim hwhere', where(x.song, x.room) + (x.me ? ' (you' + (other ? ', on ' + x.user : x.away ? ', another tab' : '') + ')' : x.away ? ' (away)' : '')));
      // (one entry a person: their other places and computers under it, rt-people)
      const also = (x.devices || []).slice(1).map((d) => (d.user !== x.user ? d.user + ': ' : '') + where(d.song, d.room) + (d.rec ? ' (recording)' : d.play ? ' (playing)' : ''));
      if (also.length) li.append(mk('span', 'dim halso', 'also ' + also.join(', ')));
      const st = prof && prof.people && prof.people[x.user] && prof.people[x.user].status;
      if (st) { const sp = mk('span', 'hstatus', '“' + st + '”'); sp.title = 'Their status line'; li.append(sp); }
      li.title = x.rec ? 'recording' : x.play ? 'playing' : x.away ? 'StudioSync is open but another tab is in front' : 'here';
      chips.append(li);
    }
    o.append(chips);
    if (!others.length) empty(o, 'Nobody else is online right now.');
    // your computers: which of the studio's computers are yours (each says so of the other, then they show as one person: lib/persons.lua)
    const cs = (h.computers || []).filter((c) => c.state !== 'this');
    if (cs.length) {
      const det = mk('details', 'hcomputers');
      const sum = mk('summary', 'dim', 'Your computers');
      det.append(sum);
      if (cs.some((c) => c.state === 'asks')) { det.open = true; sum.textContent = 'Your computers: one says it’s yours'; }
      const STATE = { yours: 'yours: shows as you', waiting: 'yours: waiting for it to say the same', asks: 'says it’s yours', other: '' };
      const ul = mk('ul', 'hlist');
      for (const c of cs) {
        const li = mk('li', 'hline');
        li.append(mk('span', 'hname', c.user), mk('span', 'dim', STATE[c.state] || ''));
        const mine = c.state === 'yours' || c.state === 'waiting';
        const b = mk('button', 'hopen', mine ? 'Not mine' : 'Mine too');
        b.type = 'button';
        b.title = mine ? 'It isn’t one of your computers' : 'It’s one of your computers: say the same on it, and the band sees one person';
        b.addEventListener('click', () => { b.disabled = true; ssTabs.act('home', { computer: { user: c.user, on: !mine } }).catch(() => {}).finally(() => setTimeout(want, 500)); });
        li.append(b);
        ul.append(li);
      }
      det.append(ul);
      o.append(det);
    }
    drawProjects(); // (the Studio tab's projects: views, search, pins, archive. rt-ui2)
    // takes and bounces
    takes.body.replaceChildren();
    const tl = mk('ul', 'hlist');
    for (const t of h.takes || []) {
      const li = mk('li');
      const top = mk('div', 'hline');
      top.append(who(t.user), mk('span', 'hmtext', (t.track ? t.track : 'a take') + ' · ' + where(t.song, t.room !== 'main' ? t.room : null)), when(t.time));
      li.append(top);
      if (t.name) li.append(mk('div', 'dim hmeta', t.name));
      tl.append(li);
    }
    takes.body.append(tl);
    if (!(h.takes || []).length) empty(takes.body, 'No new takes lately.');
    bnc.body.replaceChildren();
    const bl = mk('ul', 'hlist');
    for (const x of h.bounces || []) {
      const li = mk('li');
      const top = mk('div', 'hline');
      if (x.user) top.append(who(x.user));
      top.append(mk('span', 'hkind ' + (x.kind === 'mix' ? 'mix' : 'stems'), x.kind === 'mix' ? 'mix' : 'stems'), mk('span', 'hmtext', x.song), when(x.time));
      li.append(top);
      li.title = x.name;
      bl.append(li);
    }
    bnc.body.append(bl);
    if (!(h.bounces || []).length) empty(bnc.body, 'No mixes or stems yet: History > Mixes renders them.');
    // last session
    last.c.hidden = !(h.recap && (h.recap.lines || []).length);
    last.body.replaceChildren();
    if (!last.c.hidden) {
      const lu = mk('ul', 'hrecap');
      for (const l of h.recap.lines) lu.append(mk('li', /^\s/.test(l) ? 'sub' : '', l.trim()));
      last.body.append(when(h.recap.time), lu);
    }
    notifyNew(h);
    markSeen();
    badge();
  }
  addEventListener('ss-state', () => draw(false));
  addEventListener('ss-tabs', () => draw(false));
  addEventListener('ss-profiles', () => draw(true));
  setInterval(() => { if (onHome()) draw(true); }, 30000); // ("5 min ago" moves on)
  draw(true);
  want();
})();
