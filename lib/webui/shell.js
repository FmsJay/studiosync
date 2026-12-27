'use strict';
(()=>{
const $=(id)=>document.getElementById(id);
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const qs=new URLSearchParams(location.search);
const host=(window.chrome&&window.chrome.webview)||(window.webkit&&window.webkit.messageHandlers&&window.webkit.messageHandlers.studiosync)||null;
const as=qs.get('host');
const inReaper=!!host&&(as==='docked'||as==='floating');
const h=location.hostname;
const where=inReaper?'reaper':(h==='127.0.0.1'||h==='localhost'||h==='[::1]')?'local':'remote';
const narrow=matchMedia('(max-width: 699px)'),coarse=matchMedia('(pointer: coarse)');
const env=window.ssEnv={
where,
host:inReaper?as:null,
reaper:where!=='remote',
pop:qs.get('pop')||null,
app:matchMedia('(display-mode: standalone)').matches,
get device(){return narrow.matches?'phone':coarse.matches&&innerWidth<1100?'tablet':'desktop';},
get phone(){return where==='remote'&&narrow.matches;},
winModes:false,
send(m){if(host)try{host.postMessage(m);}catch(e){}},
};
const LABELS={
'studio':'Studio',
'session':'Session',
'project':'Project',
'chat':'Chat',
'history':'History',
'plugins':'Plug-ins',
'health':'Health',
'settings':'Settings',
'studio/overview':'Home',
'studio/people':'Collaborators',
'studio/setlist':'Setlist',
'session/here':'Who’s here',
'session/play':'Play together',
'session/takes':'Takes',
'session/rooms':'Rooms',
'project/arrange':'Arrange',
'project/mixer':'Mixer',
'project/sheet':'Sheet',
'project/beat':'Beat',
'chat/chat':'Chat',
'history/changes':'Changes',
'history/versions':'Versions',
'history/playback':'Playback',
'history/mixes':'Mixes',
'plugins/project':'This project',
'plugins/try':'Try a collaborator’s',
'project/ai':'AI',
'health/checks':'Checks',
'health/log':'Log',
'health/updates':'Updates',
'settings/you':'You',
'settings/computer':'This computer',
'settings/studio':'Studio',
'settings/devices':'Devices',
'settings/advanced':'Advanced',
};
const WORDS={
'song':'Project',
'group':'Studio',
'band':'Studio',
'home':'Session',
'here':'Who’s here',
'play/jam':'Play together',
'play and stop together':'Play together',
'start together':'Play together',
'watch a collaborator':'Follow',
'view':'Follow',
'watch':'Follow',
'restore':'History',
'song history':'History',
'bounces':'Mixes',
'side room':'Room',
'driver':'In control',
'drives':'is in control',
'driving':'in control',
'dismiss':'Hide',
'show dismissed':'Show hidden',
'box':'Button',
'pill':'Button',
'web ui':'StudioSync',
'the panel':'StudioSync',
'try':'Try a collaborator’s',
'hop':'Run on a collaborator’s computer',
'offload':'Run on a collaborator’s computer',
'console':'Log',
};
window.ssLabels={LABELS,WORDS,tab:(route)=>LABELS[route]||route,word:(w)=>WORDS[String(w).toLowerCase()]||w};
const root=document.documentElement;
try{const t=localStorage.getItem('ss-theme');if(t)root.dataset.theme=t;}catch(e){}
document.body.classList.add('ss-'+ where);
const T={};
let engine=null;
addEventListener('ss-state',(e)=>{
const s=e.detail||{};
if('engine'in s)engine=!!s.engine;
Object.assign(T,s.topics||{});
draw();
});
const nameOf=(u)=>(window.ssProfiles?ssProfiles.name(u):u);
const go=(r)=>{if(window.ssTabs)ssTabs.go(r);};
const following=()=>(engine&&T.env&&T.env.follow)||{};
const crumbs=$('where');
if($('sslogo'))$('sslogo').addEventListener('click',()=>go('studio'));
function crumb(text,route,title){
const b=mk('button','sscrumb',text);
b.type='button';
b.title=title;
b.addEventListener('click',()=>go(route));
return b;
}
let crumbKey=null;
function drawCrumbs(){
if(!crumbs)return;
const e=T.env||{},f=e.front||{},p=T.presence||{};
const studio=e.studio||(T.home&&T.home.studio)||null;
const project=f.project||p.song||null,room=f.room||p.room||null;
const key=[studio,project,room].join('\n');
if(key===crumbKey)return;
crumbKey=key;
crumbs.replaceChildren();
if(studio){const b=crumb(studio,'studio',studio+ ': your studios and projects');if(project)b.dataset.studio='';crumbs.append(b);}
const sep=()=>{const s=mk('span','sssep');s.append(ssIcon('next'));return s;};
if(project){const b=crumb(project,'project',project+ ': this project');b.dataset.project='';crumbs.append(sep(),b);}
if(project&&room&&room!=='main')crumbs.append(sep(),crumb(room,'session/rooms',room+ ': rooms'));
}
const pill=$('sspill');
let pillTip=null;
const voChip=mk('span','conn ssviewonly');
voChip.setAttribute('role','status');
const VO_TIP='Your changes in this room are put back; what you record stays on this computer. Session > Play together says more.';
voChip.title=VO_TIP;
voChip.hidden=true;
if($('conn'))$('conn').before(voChip);
function pillText(){
const e=T.env||{},f=e.front||{},tr=e.transport||{},fo=following();
if(f.loading)return['Loading '+ (f.name||'the project')+ '…','wait','away'];
if(!engine)return null;
if(tr.recording||holding())return['Recording','rec','record',(holding()||{}).words];
if(fo.words)return[fo.words,'follow','follow'];
if(tr.playing)return['Playing','ok','play'];
return null;
}
const under1=$('sharebar')||document.querySelector('header');
const loadNote=mk('div','ssloadnote');
loadNote.setAttribute('role','status');
loadNote.hidden=true;
if(crumbs)under1.after(loadNote);
function holding(){
const h=(syncing()&&T.holding)||{};
return h.why==='recording'?{words:'Recording: these pages and everyone’s changes catch up when you stop'}:null;
}
const oldLine=mk('div','ssloadnote ssold');
oldLine.setAttribute('role','status');
oldLine.hidden=true;
if(crumbs)under1.after(oldLine);
let linked=true;
addEventListener('ss-link',(e)=>{
linked=e.detail;
const ask=document.querySelector('.ssnotes');
if(ask)ask[linked?'after':'before'](oldLine);
drawOld();
});
function drawOld(){
const f=(T.env&&T.env.front)||{},data=f.project||(T.presence||{}).song||T.home;
const w=!linked&&window.ssStream&&ssStream.out?phonelink.OUT:!linked?'Lost the link to REAPER. What you see may be old. Trying again…'
:engine===false&&data&&!f.loading?'Live sync isn’t answering. What you see may be old.':'';
oldLine.hidden=!w;
if(oldLine.textContent!==w)oldLine.textContent=w;
}
function draw(){
drawCrumbs();
drawOld();
const pt=pillText();
if(pill){
pill.hidden=!pt;
if(pt&&pill.textContent!==pt[0]){pill.replaceChildren(ssIcon(pt[2]),mk('span','',pt[0]));pill.className='conn sspill '+ pt[1];pillTip=null;}
if(pt&&pillTip!==(pt[3]||pt[0]))pill.title=pillTip=pt[3]||pt[0];
}
const vo=viewOnly();
voChip.hidden=!vo;
if(vo&&voChip.textContent!==vo){
const i=vo.indexOf(': '),w=mk('span','ssvo',vo.slice(0,i));
w.append(mk('span','ssvowho',vo.slice(i)));
voChip.replaceChildren(ssIcon('lock'),w);
voChip.title=vo+ '. '+ VO_TIP;
}
const f=(T.env&&T.env.front)||{};
document.body.classList.toggle('ssloading',!!f.loading);
loadNote.hidden=!f.loading;
if(f.loading)loadNote.textContent='Loading '+ (f.name||'the project')+ (f.tracks?' ('+ f.tracks+ ' tracks)':'')+ '… everything here waits until REAPER has it open.';
if(lightBox&&!lightBox.hidden)drawLight();
queueMicrotask(drawStrip);
}
function under(btn,m){
m.hidden=false;
const r=btn.getBoundingClientRect();
m.style.top=Math.max(8,Math.min(Math.round(r.bottom+ 4),innerHeight- m.offsetHeight- 8))+ 'px';
m.style.right=Math.max(8,Math.min(Math.round(innerWidth- r.right),innerWidth- m.offsetWidth- 8))+ 'px';
}
let opened=null;
const shown=(b)=>(b.getClientRects().length?b:menuBtn);
function drop(btn,box,fill){
const d={btn,box,close(){box.hidden=true;btn.setAttribute('aria-expanded','false');if(opened===d)opened=null;}};
btn.setAttribute('aria-expanded','false');
box.hidden=true;
btn.addEventListener('click',()=>{
if(!box.hidden)return d.close();
if(fill)fill();
under(shown(btn),box);
btn.setAttribute('aria-expanded','true');
opened=d;
});
return d;
}
addEventListener('click',(e)=>{if(opened&&!opened.box.contains(e.target)&&!opened.btn.contains(e.target))opened.close();},true);
addEventListener('keydown',(e)=>{if(e.key!=='Escape'||!opened)return;const b=opened.btn;opened.close();shown(b).focus();});
addEventListener('keydown',(e)=>{
if(!opened||opened.box.getAttribute('role')!=='menu'||(e.key!=='ArrowDown'&&e.key!=='ArrowUp'))return;
const rows=[...opened.box.querySelectorAll('button:not([disabled]), a[href]')].filter((b)=>b.getClientRects().length),i=rows.indexOf(document.activeElement);
if(!rows.length||(i<0&&document.activeElement!==shown(opened.btn)))return;
e.preventDefault();
rows[e.key==='ArrowDown'?(i+ 1)%rows.length:(i<=0?rows.length:i)- 1].focus();
});
const some=(p)=>(p.n?p.n+ ' '+ (p.what==='files'?'file':'change')+ (p.n===1?'':'s'):p.what==='files'?'files':'changes');
const cap=(t)=>t[0].toUpperCase()+ t.slice(1);
const UNSURE={old:'their StudioSync is too old to say',quiet:'their computer hasn’t said yet',files:'nothing says their files arrived',differ:'their copy differs from yours: see Health'};
const coming=(m)=>cap(some(m))+ ((m.from||[]).length?' coming from '+ m.from.map(nameOf).join(' and '):' still coming to you');
function light(s){
const l=s.people||[],of=(is)=>l.filter((p)=>p.is===is),names=(x)=>(x.length<3?x.map((p)=>nameOf(p.user)).join(' and '):x.length+ ' people');
const going=of('going'),unsure=of('unsure'),off=of('off');
if(going.length===1)return[cap(some(going[0]))+ ' still going to '+ names(going),'wait'];
if(going.length)return['Still going to '+ names(going),'wait'];
if(s.out)return['Your changes are still going out','wait'];
if(s.me)return[coming(s.me),'wait','','coming'];
if(unsure.length)return['Can’t confirm '+ names(unsure)+ (unsure.length===1?' has':' have')+ ' everything','off','','help'];
if(off.length===1)return[names(off)+ ' is offline: gets the rest when they’re back','off'];
if(off.length)return[names(off)+ ' are offline: they get the rest when they’re back','off'];
return l.length?['Everyone has everything','ok','Said by their own computers: edits and recordings as they arrive, chat and shared files about once a minute']:['Nobody else in this project yet','off'];
}
function has(p){
if(p.is==='all')return{words:'has everything'+ (p.off?' (offline now)':''),cls:'ok',icon:'check'};
if(p.is==='going')return{words:some(p)+ ' still going',cls:'wait',icon:'going'};
if(p.is==='off')return{words:'offline: gets the rest when they’re back',cls:'off',icon:'away'};
return{words:'can’t confirm: '+ (UNSURE[p.why]||UNSURE.quiet),cls:'off',icon:'help'};
}
const connBtn=$('conn');
const lightBox=connBtn&&mk('div','ssmenulist sslightbox');
const tellList=mk('ul','sstell');
tellList.setAttribute('aria-label','On their way');
function tellBtn(asked,name,send){
const b=mk('button','',asked?'Don’t tell me':'Tell me when it’s here');
b.type='button';
b.title=asked?'You asked for a message when it’s here. This takes it back':'One message on this page when it’s here (and as a notification, if you allowed those)';
b.setAttribute('aria-label',b.textContent+ ': '+ name);
b.addEventListener('click',()=>{send(!asked,b).catch(()=>{});});
return b;
}
function drawLight(){
const on=lightBox.contains(document.activeElement);
const s=syncing()&&(T.presence||{}).sync,out=[];
const line=(h,name)=>{const p=mk('p','ssgot '+ h.cls);p.append(ssIcon(h.icon),mk('span','',''));if(name)p.lastChild.append(mk('b','',name),' ');p.lastChild.append(h.words);out.push(p);};
if(!s)out.push(mk('p','',connBtn.textContent+ (connBtn.ssWhy?'. '+ connBtn.ssWhy:'')));
else{
for(const p of s.people||[])line(has(p),nameOf(p.user));
if(!(s.people||[]).length)out.push(mk('p','dim','Nobody else in this project yet.'));
if(s.out)line({words:'Your changes are still going out',cls:'wait',icon:'going'});
if(s.me)line({words:coming(s.me),cls:'wait',icon:'coming'});
if(s.safe){line({words:s.safe.ok&&s.me?'Your own work is safe.':s.safe.words,cls:s.safe.ok?'ok':'wait',icon:s.safe.ok?'check':'warning'});out[out.length- 1].classList.add('sssafe');}
}
const tell=T.tell||{},rows=tell.rows||[];
if(rows.length)out.push(mk('p','dim sstellhead','On their way'));
ssTabs.rows(tellList,rows,(r)=>r.id,(r)=>{
const li=mk('li',''),what=r.song?'in '+ r.song:r.pct!=null?r.pct+ '% here':'still coming';
li.append(mk('span','sstellname',r.name),mk('span','dim',what),tellBtn(!!r.asked,r.name,(on,el)=>ssTabs.act('tell',{id:r.id,on},el)));
return li;
});
if(rows.length)out.push(tellList);
if(tell.more)out.push(mk('p','dim','and '+ tell.more+ ' more after these.'));
const b=mk('button','','Open Health');
b.type='button';
b.title='What’s working and what needs you';
b.addEventListener('click',()=>{lightDrop.close();go('health');});
ssTabs.place(lightBox,[...out,b]);
if(on)queueMicrotask(()=>{if(!lightBox.contains(document.activeElement))b.focus();});
}
let lightDrop=null;
if(connBtn){
lightBox.setAttribute('role','group');
lightBox.setAttribute('aria-label','Who has everything');
document.body.append(lightBox);
lightDrop=drop(connBtn,lightBox,drawLight);
}
const dockBtn=host&&$('dock');
const face=(b,icon,name,does)=>{b.replaceChildren(ssIcon(icon));b.setAttribute('aria-label',name);b.title=name+ (does?': '+ does:'');};
const SIDES=[['right','Dock on the right','dockright'],['left','Dock on the left','dockleft'],['bottom','Dock at the bottom','dockbottom'],['float','Float in its own window','undock']];
const dockMenu=dockBtn&&mk('div','ssmenulist ssdockmenu');
let dockAt='';
const dockItems=()=>SIDES.map(([side,words,icon])=>{
const b=mk('button','');
b.type='button';
b.setAttribute('role','menuitemradio');
b.setAttribute('aria-checked',String(side===dockAt));
b.append(ssIcon(icon),mk('span','',words));
if(side===dockAt)b.append(ssIcon('check'));
b.addEventListener('click',()=>{dockDrop.close();if(side!==dockAt)env.send('dock:'+ side);});
return b;
});
let dockDrop=null;
const dockLabel=(at)=>{
if(at===dockAt&&dockBtn.firstChild)return;
dockAt=at;
face(dockBtn,(SIDES.find((s)=>s[0]===at&&at!=='float')||SIDES[0])[2],'Dock','where this window sits in REAPER');
if(!dockMenu.hidden)dockMenu.replaceChildren(...dockItems());
};
const win={};
if(dockBtn){
const g=mk('span','sswin');
g.setAttribute('role','group');
g.setAttribute('aria-label','Window');
document.querySelector('body > header').append(g);
dockMenu.setAttribute('role','menu');
dockMenu.setAttribute('aria-label','Dock');
dockBtn.setAttribute('aria-haspopup','menu');
document.body.append(dockMenu);
dockDrop=drop(dockBtn,dockMenu,()=>{dockMenu.replaceChildren(...dockItems());env.send('dock:where');});
dockLabel(as==='docked'?'':'float');
dockBtn.hidden=!inReaper;
g.append(dockBtn);
for(const mode of['fullscreen','strip','size','close']){
const w=win[mode]=mk('button','ssico');
w.type='button';
w.hidden=true;
w.addEventListener('click',()=>env.send('win:'+ mode));
g.append(w);
}
face(win.fullscreen,'fullscreen','Full screen','covers everything, Esc leaves it');
face(win.strip,'minimise','Shrink to the strip','a thin bar that stays in sight');
face(win.size,'maximise','Maximise');
face(win.close,'close','Close');
win.close.classList.add('ssclose');
const edge=mk('div','sstopedge');
edge.addEventListener('mousedown',(e)=>{if(e.button===0){e.preventDefault();env.send('win:top');}});
document.body.append(edge);
}
const menuBtn=$('ssmenu');
const menu=mk('div','ssmenulist');
menu.setAttribute('role','menu');
document.body.append(menu);
const route=()=>(window.ssTabs?ssTabs.route():'studio').split('/');
const folds=[];
const fold=(b,text)=>folds.push([b,text]);
if(connBtn)fold(connBtn);
function item(text,fn){
const b=mk('button','',text);
b.type='button';
b.setAttribute('role','menuitem');
b.addEventListener('click',()=>{menuDrop.close();fn();});
return b;
}
function support(){
const b=item('Support StudioSync…',()=>ssReport.support());
b.append(mk('span','dim ssoffer','First 100 to donate $10 or more get a lifetime licence'));
return b;
}
function act(o,topic,el){if(window.ssTabs)ssTabs.act(topic||'nav',o,el||menuBtn).catch(()=>{});}
function items(){
const out=[];
for(const[b,text]of folds.concat([[dockBtn],[win.fullscreen]]))if(b&&!b.hidden&&!b.disabled&&!b.getClientRects().length)out.push(item((typeof text==='function'?text():text)||b.getAttribute('aria-label')||b.textContent,()=>b.click()));
if(win.strip&&!win.strip.hidden)out.push(item('Shrink to a small icon',()=>env.send('win:button')));
if(where==='local')out.push(item('Open in REAPER',()=>{const[page,sub]=route();act({to:'reaper',page,sub});}));
if(where==='reaper')out.push(item('Open in the browser',()=>{const[page,sub]=route();act({to:'browser',page,sub});}));
const r=route().join('/');
if(!env.pop&&window.ssTabs&&ssTabs.canPop(r))out.push(item('Pop out this page',()=>ssTabs.popOut(r)));
if(!env.pop&&document.querySelector('#sstabs .tab[data-tab="settings"][data-more]'))out.push(item('Settings',()=>go('settings')));
if(!out.length)out.push(item('Theme and text size',()=>go('settings/you')));
if(window.ssReport)out.push(item('Report a bug…',()=>ssReport('bug')),item('Request a feature…',()=>ssReport('feature')),support());
return out;
}
const menuDrop=menuBtn&&drop(menuBtn,menu,()=>menu.replaceChildren(...items()));
const headEl=document.querySelector('body > header');
if(headEl&&window.ResizeObserver)new ResizeObserver(()=>root.style.setProperty('--ss-head',headEl.offsetHeight+ 'px')).observe(headEl);
const strip=mk('div','ssstrip');
strip.hidden=true;
const sLogo=mk('img','sslogoimg');
sLogo.src='icon.svg';sLogo.alt='StudioSync';sLogo.width=20;sLogo.height=20;
sLogo.draggable=false;
const sDot=mk('span','ssdot'),sWords=mk('span','sswords'),sFollow=mk('button','','Follow'),sOpen=mk('button','','Open');
sFollow.type=sOpen.type='button';
const sBadge=mk('b','ssbadge');
strip.append(sLogo,sDot,sWords,sFollow,sOpen,sBadge);
document.body.append(strip);
const full=()=>{setWin('');env.send('win:full');};
sOpen.addEventListener('click',full);
sFollow.addEventListener('click',()=>{
if(following().stop){ssTabs.act('play',{choice:'',computer:''},sFollow).catch(()=>{});return;}
go('session/play');full();
});
strip.addEventListener('click',(e)=>{if(document.body.dataset.win==='button'&&e.target!==sFollow)full();});
strip.addEventListener('contextmenu',(e)=>{if(document.body.dataset.win==='button'){e.preventDefault();env.send('win:menu');}});
strip.addEventListener('mousedown',(e)=>{if(e.button===0&&e.target!==sFollow&&e.target!==sOpen)env.send('win:drag');});
const syncing=()=>!!engine&&(!T.env||!T.env.front||!!T.env.front.live);
function viewOnly(){
const vo=syncing()&&(T.session||{}).viewonly;
if(!vo)return null;
return vo==='admins'?'View only: admins only here':'View only: '+ nameOf((T.presence||{}).driver||T.session.driver)+ ' is in control';
}
function noteWords(nn){
const first=window.ssNotes&&ssNotes.first?ssNotes.first():null;
if(!first||!first.text)return nn+ (nn===1?' note needs you':' notes need you');
const t=String(first.text);
return(t.length>80?t.slice(0,79)+ '…':t)+ (nn>1?' (+'+ (nn- 1)+ ' more)':'');
}
function stripWords(){
const e=T.env||{},p=T.presence||{},fo=following();
const unread=(T.chat_index&&T.chat_index.total)||0;
const w=[syncing()?'Sync on':'Sync off'];
const vo=viewOnly();
if(vo)w.push(vo);
else if(engine&&p.driver)w.push(nameOf(p.driver)+ ' in control');
if(fo.words)w.push(fo.words);
const held=holding();
if(held)w.push(held.words);
else if(e.transport&&e.transport.recording)w.push('Recording');
if(unread)w.push(unread+ (unread===1?' new message':' new messages'));
if(e.health==='red')w.push('Health needs you');
const nn=window.ssNotes?ssNotes.count():0;
if(nn)w.push(noteWords(nn));
return{words:w.join(' · '),count:unread+ (e.health==='red'?1:0)+ nn,ok:syncing()&&e.health!=='red'};
}
function drawStrip(){
if(strip.hidden)return;
const s=stripWords();
sWords.textContent=s.words;
sDot.className='ssdot '+ (s.ok?'ok':'bad');
strip.classList.toggle('off',!syncing());
const stop=!!following().stop,face=stop?'Stop following':'Follow';
if(sFollow.textContent!==face)sFollow.textContent=face;
sFollow.title=stop?'Your play, stop and view are your own again':'Follow someone: Session > Play together';
sBadge.hidden=!s.count;
sBadge.textContent=s.count>99?'99+':String(s.count);
strip.title=s.words;
}
let barAsked=false;
const boxes=[];
function setWin(mode){
mode=mode==='strip'||mode==='button'?mode:'';
const other=!mode!==!document.body.dataset.win;
if(mode)for(const d of document.querySelectorAll('dialog[open]')){d.close();boxes.push(d);}
else for(const d of boxes.splice(0))if(d.isConnected&&!d.open)d.showModal();
if(mode)document.body.dataset.win=mode;else delete document.body.dataset.win;
strip.hidden=!mode;
drawStrip();
if(other)dispatchEvent(new Event('ss-shrunk'));
}
function fromHost(m){
if(typeof m==='string'){try{m=JSON.parse(m);}catch(e){return;}}
if(!m||typeof m!=='object'||typeof m.win!=='string')return;
env.winModes=true;
if(dockBtn&&typeof m.docked==='boolean'){dockLabel(m.docked?m.side||'':m.win==='fullscreen'?'':'float');dockBtn.hidden=false;env.host=m.docked?'docked':'floating';}
if(dockBtn){
const fs=m.win==='fullscreen';
win.fullscreen.hidden=win.strip.hidden=false;
win.close.hidden=!m.bar;
win.size.hidden=!m.bar||fs;
if(fs)face(win.fullscreen,'leavefull','Leave full screen','Esc does too');else face(win.fullscreen,'fullscreen','Full screen','covers everything, Esc leaves it');
if(m.max)face(win.size,'restore','Back to its size');else face(win.size,'maximise','Maximise');
document.body.classList.toggle('sswinbar',!!m.bar&&m.win==='full');
document.body.classList.toggle('sswinmax',!!m.max);
if(m.bar===false&&!barAsked){barAsked=true;env.send('win:bar');}
}
env.winPop=m.pop===true;
setWin(m.win);
dispatchEvent(new CustomEvent('ss-win'));
}
if(host&&host.addEventListener)host.addEventListener('message',(e)=>fromHost(e.data));
setWin(qs.get('win'));
window.ssShell={setWin,fromHost,words:stripWords,following,under,drop,fold,light,has,some,tellBtn};
})();
