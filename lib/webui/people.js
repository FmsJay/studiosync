// Studio > People (WP3 of docs/rt/rt-parity.md, docs/rt/rt-people2.md): Invite a collaborator or a guest (who it's for, how long a guest
// stays, which projects they see), invitation links, the studio's open invitations with Revoke, and its guests with End now. What it shows
// comes from the "lobby" topic's `people` (lib/weblobby.lua, built while a page wants Home: this page wants it too while shown). Each button
// sends { topic: "home", lobby: {...} }; the server does it through the panel's own calls, on this computer's page only.
// An invitation or invite link is never on a topic: this page sends a one-time pad of random bytes with its ask, and the text comes back on the
// lobby topic XORed with it (`box`), so only this page can read it. Everything from the topic goes in as text. GPL-3.0-or-later. (rt-people2)
'use strict';
(() => {
  if (!window.ssTabs) return;
  const mk = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const btn = (text, title, cls) => { const b = mk('button', cls || '', text); b.type = 'button'; if (title) b.title = title; return b; };
  const act = (x) => ssTabs.act('home', { lobby: x });
  const want = () => ssTabs.act('home', { want: true }).catch(() => {});
  const PAD = 6000; // (weblobby.PAD_MAX: bytes)

  // ---- the one-time pad ----------------------------------------------------------------------------------------------------------------
  const hex = (u8) => Array.from(u8, (x) => x.toString(16).padStart(2, '0')).join('');
  function newPad() { const b = new Uint8Array(PAD); crypto.getRandomValues(b); return hex(b); }
  // boxed (hex), pad (hex) -> the text. (exported for the browser test)
  function unbox(box, pad) {
    const n = box.length / 2, out = new Uint8Array(n);
    for (let i = 0; i < n; i++) out[i] = parseInt(box.substr(2 * i, 2), 16) ^ parseInt(pad.substr(2 * i, 2), 16);
    return new TextDecoder().decode(out);
  }
  let pend = null; // { id, pad, what }: the ask waiting for its box
  function ask(what, x) {
    const id = 'p' + Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36);
    pend = { id, pad: newPad(), what };
    x.id = id;
    x.pad = pend.pad;
    want();
    return act({ [what]: x }).catch(() => { pend = null; said('Couldn’t reach StudioSync on this computer', false); });
  }

  // ---- the page ---------------------------------------------------------------------------------------------------------------------------
  const page = mk('section', 'home people');
  page.setAttribute('aria-labelledby', 'people-h');
  const h2 = mk('h2', 'hhello', 'People');
  h2.id = 'people-h';
  const saidP = mk('p', 'hsaid');
  saidP.setAttribute('role', 'status');
  saidP.hidden = true;
  const cards = mk('div', 'hcards');
  page.append(h2, saidP, cards);
  function card(cls, title) {
    const c = mk('div', 'hcard ' + cls), h = mk('h3', '', title), body = mk('div', 'hbody');
    c.append(h, body);
    cards.append(c);
    return { c, body };
  }
  function said(text, ok) { saidP.textContent = text; saidP.className = 'hsaid' + (ok ? ' dim' : ' bad'); saidP.hidden = !text; }

  // Invite a collaborator: made once (typing and ticks aren't lost when the topic comes again)
  const inv = card('pinvite', 'Invite a collaborator');
  const radio = (name, value, text, on) => { const l = mk('label', 'htick'), r = mk('input'); r.type = 'radio'; r.name = name; r.value = value; r.checked = !!on; l.append(r, mk('span', '', text)); return [l, r]; };
  const kindRow = mk('div', 'prow');
  const [kMemL, kMem] = radio('pkind', 'member', 'A collaborator (in the studio for good)', true);
  const [kGstL, kGst] = radio('pkind', 'guest', 'A guest (until a day you pick)');
  kindRow.append(kMemL, kGstL);
  const guestBox = mk('div', 'pguest');
  guestBox.hidden = true;
  const endsSel = mk('select', 'pends');
  endsSel.setAttribute('aria-label', 'Their access ends');
  const dateIn = mk('input', 'pdate');
  dateIn.placeholder = 'or a day: YYYY-MM-DD';
  dateIn.maxLength = 10;
  dateIn.setAttribute('aria-label', 'Their access ends on this day');
  const [allL, allR] = radio('psee', 'all', 'Every project', true);
  const [someL, someR] = radio('psee', 'some', 'Only these');
  const songsBox = mk('div', 'psongs');
  songsBox.hidden = true;
  const endsRow = mk('label', 'prow'), seeRow = mk('div', 'prow');
  endsRow.append(mk('span', 'dim', 'Their access ends'), endsSel, dateIn);
  seeRow.append(mk('span', 'dim', 'They see'), allL, someL);
  guestBox.append(endsRow, seeRow, songsBox);
  const whoRow = mk('label', 'prow');
  const whoSel = mk('select', 'pwho');
  for (const [v, t] of [['new', 'New: sets up REAPER and everything'], ['has', 'Has StudioSync'], ['both', 'Not sure']]) { const o = mk('option', '', t); o.value = v; whoSel.append(o); }
  whoSel.value = 'both';
  whoRow.append(mk('span', 'dim', 'Who is it for?'), whoSel);
  const makeB = btn('Make the invitation', 'A message to send them: install lines for someone new, a join code for someone with StudioSync', 'hopen pmake');
  const out = mk('div', 'pout');
  out.hidden = true;
  const outT = mk('textarea', 'ptext');
  outT.readOnly = true;
  outT.rows = 8;
  outT.setAttribute('aria-label', 'The invitation');
  const copyB = btn('Copy', 'Onto the clipboard again', 'pcopy');
  const outNote = mk('p', 'dim hempty');
  out.append(outNote, outT, copyB);
  inv.body.append(kindRow, guestBox, whoRow, makeB, out);
  const syncKind = () => { guestBox.hidden = !kGst.checked; songsBox.hidden = !someR.checked; };
  for (const r of [kMem, kGst, allR, someR]) r.addEventListener('change', syncKind);
  let made = false; // (an invitation is shown: changing who it's for puts the same one again, no new token)
  whoSel.addEventListener('change', () => { if (made) ask('invite', { again: true, who: whoSel.value }); });
  makeB.addEventListener('click', () => {
    const x = { kind: kGst.checked ? 'guest' : 'member', who: whoSel.value };
    if (kGst.checked) {
      if (dateIn.value.trim()) x.date = dateIn.value.trim(); else x.days = Number(endsSel.value);
      if (someR.checked) x.songs = [...songsBox.querySelectorAll('input:checked')].map((c) => c.value);
    }
    makeB.disabled = true;
    setTimeout(() => { makeB.disabled = false; }, 3000);
    ask('invite', x);
  });
  async function copy(text, b) {
    try { await navigator.clipboard.writeText(text); b.textContent = 'Copied'; } catch (e) { b.textContent = 'Select it and copy'; }
    setTimeout(() => { b.textContent = 'Copy'; }, 2500);
  }
  copyB.addEventListener('click', () => copy(outT.value, copyB));

  // Invitation links (owner and admins, where the link can hear the ask)
  const lk = card('plinks', 'Invitation links');
  lk.body.append(mk('p', 'dim hempty', 'A studiosync:// link that lets one computer in, once, within a day. It works for someone already on the studio’s Tailscale network; anyone else needs the invitation message above. The link holds no key: it asks this computer for the invitation.'));
  const lkRow = mk('div', 'prow');
  const lkMem = btn('Make an invite link (member)', null, 'plink'), lkGst = btn('Make an invite link (guest)', null, 'plink');
  lkMem.dataset.role = 'member';
  lkGst.dataset.role = 'guest';
  lkRow.append(lkMem, lkGst);
  const lkOut = mk('div', 'pout');
  lkOut.hidden = true;
  const lkIn = mk('input', 'plinkout');
  lkIn.readOnly = true;
  lkIn.setAttribute('aria-label', 'The invite link');
  const lkCopy = btn('Copy', null, 'pcopy');
  lkCopy.addEventListener('click', () => copy(lkIn.value, lkCopy));
  lkOut.append(lkIn, lkCopy);
  lk.body.append(lkRow, lkOut);
  for (const b of [lkMem, lkGst]) b.addEventListener('click', () => { b.disabled = true; setTimeout(() => { b.disabled = false; }, 3000); ask('link', { role: b.dataset.role }); });

  const invs = card('pinvites', 'Invitations'), gsts = card('pguests', 'Guests');

  // ---- drawing ------------------------------------------------------------------------------------------------------------------------
  let lastL = null, songsKey = '';
  function draw() {
    const lob = ssTabs.topics.lobby;
    if (lob === lastL) return;
    lastL = lob;
    // the box for this page's ask
    if (pend && lob && lob.box && lob.box.id === pend.id) {
      const text = unbox(String(lob.box.box || ''), pend.pad);
      if (pend.what === 'invite') { outT.value = text; out.hidden = false; made = true; outNote.textContent = 'Paste it into a message to the person you’re inviting. It’s on this computer’s clipboard too.'; }
      else { lkIn.value = text; lkOut.hidden = false; }
      pend = null;
    }
    if (lob && lob.said && lob.said.text) said(lob.said.text, lob.said.ok); else said('', true);
    const p = lob && lob.people;
    h2.textContent = p ? 'People in ' + p.studio : 'People';
    cards.hidden = !p;
    if (!p) { said(lob ? 'You’re not in a studio yet: start one or join one on the Studio tab.' : 'Asking StudioSync…', true); return; }
    makeB.disabled = !p.my_id;
    makeB.title = p.my_id ? 'A message to send them: install lines for someone new, a join code for someone with StudioSync' : 'Waiting for Syncthing: it has to be running here';
    if (!endsSel.options.length) for (const c of p.guest_for || []) { const o = mk('option', '', c.label); o.value = String(c.days); endsSel.append(o); }
    if (endsSel.options.length && !endsSel.dataset.set) { endsSel.value = '7'; endsSel.dataset.set = '1'; }
    const sk = (p.songs || []).join('\u0000');
    if (sk !== songsKey) {
      songsKey = sk;
      const was = new Set([...songsBox.querySelectorAll('input:checked')].map((c) => c.value));
      songsBox.replaceChildren();
      for (const s of p.songs || []) { const l = mk('label', 'htick'), c = mk('input'); c.type = 'checkbox'; c.value = s; c.checked = was.has(s); l.append(c, mk('span', '', s)); songsBox.append(l); }
      if (!(p.songs || []).length) songsBox.append(mk('p', 'dim hempty', 'No projects in this studio yet.'));
    }
    lk.c.hidden = !(p.may && p.links);
    // open invitations, and those used lately
    invs.body.replaceChildren();
    const il = mk('ul', 'hlist');
    for (const r of p.invites || []) {
      const li = mk('li', 'hline pinv');
      li.dataset.id = r.id;
      li.append(mk('span', '', r.by + '’s, for a ' + r.role + (r.used ? ': used by ' + r.used : ': open until ' + r.ends)));
      if (!r.used && p.may) {
        const b = btn('Revoke', 'It lets nobody in from now on', 'prevoke');
        b.addEventListener('click', () => { b.disabled = true; act({ revoke: r.id }).catch(() => { b.disabled = false; }).finally(want); });
        li.append(b);
      }
      il.append(li);
    }
    invs.body.append(mk('p', 'dim hempty', 'A signed invitation, pasted within 2 days, lets one computer in by itself over Tailscale. Revoke one to stop it working.'));
    if ((p.invites || []).length) invs.body.append(il); else invs.body.append(mk('p', 'dim hempty', 'None open.'));
    // guests
    gsts.body.replaceChildren();
    const gl = mk('ul', 'hlist');
    for (const g of p.guests || []) {
      const li = mk('li', 'hline pgst');
      li.dataset.device = g.device;
      li.append(mk('span', '', g.user + ', until ' + g.ends));
      if (p.may) {
        const b = btn('End now', 'Every computer stops syncing with theirs within a minute; Tailscale lets them go too', 'pend');
        b.addEventListener('click', () => {
          if (!confirm(g.user + '’s time as a guest ends now: every computer stops syncing with theirs within a minute, in every studio of yours they’re a guest in, and Tailscale lets them go too. Their copy stays with them.\n\nEnd it?')) return;
          b.disabled = true; act({ guest_end: g.device, sure: true }).catch(() => { b.disabled = false; }).finally(want);
        });
        li.append(b, ...guestMore(g, p));
      }
      gl.append(li);
      if (p.may && seesOpen === g.device) gl.append(seesBox(g, p));
    }
    if ((p.guests || []).length) gsts.body.append(gl); else gsts.body.append(mk('p', 'dim hempty', 'No guests in this studio.'));
  }

  // a guest's Longer (one of the invitation's choices, added to their time) and Projects (which projects they see): the panel's, rt-c7
  let seesOpen = null, seesDraft = null; // (the guest whose Projects box is open, and its ticks until Save: the list is drawn again on every update)
  function guestMore(g, p) {
    const longer = mk('select', 'plonger');
    longer.setAttribute('aria-label', 'Give ' + g.user + ' longer');
    longer.title = 'Their time as a guest goes on this much longer';
    longer.append(Object.assign(mk('option', '', 'Longer…'), { value: '' }), ...(p.guest_for || []).map((c) => Object.assign(mk('option', '', '+ ' + c.label), { value: String(c.days) })));
    longer.addEventListener('change', () => {
      if (!longer.value) return;
      longer.disabled = true; act({ guest_longer: { device: g.device, days: Number(longer.value) } }).catch(() => { longer.disabled = false; }).finally(want);
    });
    const proj = btn('Projects…', 'Which projects ' + g.user + ' sees (the others stay hidden on their computer): every one, or only those ticked.', 'pgproj');
    proj.setAttribute('aria-expanded', String(seesOpen === g.device));
    proj.addEventListener('click', () => { seesOpen = seesOpen === g.device ? null : g.device; seesDraft = null; lastL = null; draw(); });
    return [longer, proj];
  }
  function seesBox(g, p) {
    if (!seesDraft) seesDraft = { all: !g.sees, set: new Set(g.sees || []) };
    const d = seesDraft, box = mk('li', 'hline pgsees');
    const [aL, aR] = radio('psees-' + g.device, 'all', 'Every project', d.all), [sL, sR] = radio('psees-' + g.device, 'some', 'Only these', !d.all);
    const ticks = mk('div', 'psongs');
    ticks.hidden = d.all;
    for (const s of p.songs || []) {
      const l = mk('label', 'htick'), c = mk('input'); c.type = 'checkbox'; c.value = s; c.checked = d.set.has(s);
      c.addEventListener('change', () => { if (c.checked) d.set.add(s); else d.set.delete(s); });
      l.append(c, mk('span', '', s)); ticks.append(l);
    }
    for (const r of [aR, sR]) r.addEventListener('change', () => { d.all = aR.checked; ticks.hidden = d.all; });
    const save = btn('Save', 'Their computer shows only these from now on', 'hopen pgsave');
    save.addEventListener('click', () => {
      save.disabled = true;
      act({ guest_songs: d.all ? { device: g.device, all: true } : { device: g.device, songs: [...d.set].filter((s) => (p.songs || []).includes(s)) } })
        .then(() => { seesOpen = null; seesDraft = null; }).catch(() => { save.disabled = false; }).finally(want);
    });
    box.append(aL, sL, ticks, save);
    return box;
  }

  let shown = false, timer = 0;
  ssTabs.sub('studio', 'people', 'People', page, (on) => {
    shown = on;
    clearInterval(timer);
    if (on) { want(); timer = setInterval(want, 10000); lastL = null; draw(); }
  }, { envs: ['reaper', 'local'] }); // (invitations and guests: this computer's page only, as the server has it)
  addEventListener('ss-state', () => { if (shown || pend) draw(); });
  addEventListener('ss-tabs', () => { if (shown) draw(); });
  window.ssPeople = { unbox }; // (for the browser test)
})();
