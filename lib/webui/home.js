'use strict';
(()=>{
const main=document.querySelector('main'),here=document.getElementById('here');
if(!main||!here||!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const tip=(el,does,why)=>{if(window.ssTip&&(does||why))ssTip(el,{does,why});return el;};
const P=()=>window.ssProfiles;
const nameOf=(u)=>(P()?P().name(u):u);
const av=(u,px)=>(P()?P().avatar(u,px):mk('span'));
const col=mk('div','hcol');
const page=mk('section','home');
page.id='home';
page.setAttribute('aria-labelledby','home-h');
main.prepend(col);
col.append(page,here);
main.classList.add('has-home');
const head=mk('div','hhead');
const meBtn=mk('button','hme');
meBtn.type='button';
meBtn.setAttribute('aria-label','Your profile');
tip(meBtn,'Your picture, display name and colour');
const greet=mk('div','hgreet');
const hello=mk('h2','hhello');
hello.id='home-h';
const sub=mk('div','dim hsub');
const statusRow=mk('div','hstatusrow');
const statusIn=mk('input','hstatusin');
statusIn.type='text';
statusIn.maxLength=60;
statusIn.placeholder='Add a status, like “back at 8”';
statusIn.setAttribute('aria-label','Your status line, shown to everyone for a day');
statusIn.autocomplete='off';
greet.append(hello,sub,statusRow);
let statusSent=null;
function sendStatus(){
const t=statusIn.value.trim();
if(t===statusSent)return;
statusSent=t;
ssTabs.act('profile',{id:'s'+ Date.now().toString(36),status:t},statusIn).catch(()=>{statusSent=null;});
}
statusIn.addEventListener('change',sendStatus);
statusIn.addEventListener('keydown',(e)=>{if(e.key==='Enter'){e.preventDefault();sendStatus();statusIn.blur();}});
const notify=mk('button','quiet hnotify','Notify me');
notify.type='button';
tip(notify,'Pop-ups for new messages and mentions while this page is in the background');
const canNotify=()=>'Notification'in window&&window.isSecureContext&&Notification.permission==='default'&&!(window.ssEnv&&ssEnv.where==='reaper');
notify.hidden=!canNotify();
statusRow.append(statusIn,notify);
head.append(meBtn,greet);
const banner=mk('div','hbanner');
banner.setAttribute('role','status');
banner.hidden=true;
const note=mk('div','hnote dim');
note.setAttribute('role','status');
note.hidden=true;
const air=mk('div','hair');
air.setAttribute('role','status');
air.hidden=true;
const lobbyNote=mk('div','hlobby');
lobbyNote.setAttribute('role','status');
lobbyNote.hidden=true;
const shareBar=mk('div','hshare');
shareBar.hidden=true;
const topState=mk('div','htop');
const stateEl=(kind,text,later,label,onClick)=>{
const d=mk('div','state '+ kind);
d.setAttribute('role',kind==='loading'?'status':'alert');
d.append(mk('p','',text));
if(later)d.append(mk('p','later',later));
if(label){const b=mk('button','',label);b.type='button';b.addEventListener('click',()=>onClick(b));d.append(b);}
return d;
};
const seenKey=new Map();
const changed=(part,...data)=>{const k=JSON.stringify(data);if(seenKey.get(part)===k)return false;seenKey.set(part,k);return true;};
const setText=(el,t)=>{if(el.textContent!==t)el.textContent=t;};
const ticked=new Set();
const minute=()=>Math.floor(Date.now()/ 60000);
const cards=mk('div','hcards');
const colA=mk('div','hmain'),colB=mk('div','hnews');
cards.append(colA,colB);
page.append(head,note,lobbyNote,shareBar,air,topState,cards);
(document.querySelector('header')||page).after(banner);
function card(cls,title,into){
const c=mk('div','hcard '+ cls),h=mk('h3','',title),body=mk('div','hbody');
c.append(h,body);
(into||colA).append(c);
return{c,h,body};
}
const guide=card('hguidec','Getting started');
guide.c.hidden=true;
const proj=card('hprojects','Projects'),studios=card('hstudios','Your studios');
const newH=mk('h3','hnewh','What’s new');
colB.append(newH);
const foryou=card('hfor','For you',colB),onl=card('honline','Online now',colB),
takes=card('htakes','New takes',colB),bnc=card('hbounces','Mixes and stems',colB),last=card('hlast','Last session here',colB);
const here_=()=>!window.ssEnv||ssEnv.where!=='remote';
const lobbyAct=(x,el)=>ssTabs.act('home',{lobby:x},el);
const btn=(text,does,cls,why)=>{const b=mk('button',cls||'',text);b.type='button';return tip(b,does,why);};
const menu=(aria,does,isOpen,setOpen)=>{
const det=mk('details','hpmore'),sum=mk('summary','hpmorebtn');
sum.append(ssIcon('more'));
sum.setAttribute('aria-label',aria);
tip(sum,does);
det.append(sum);
det.open=isOpen();
det.addEventListener('toggle',()=>setOpen(det.open));
const box=mk('div','hpmenu');
det.append(box);
return{det,box};
};
document.addEventListener('click',(e)=>{for(const d of document.querySelectorAll('.hpmore[open]'))if(!d.contains(e.target))d.open=false;});
document.addEventListener('keydown',(e)=>{if(e.key==='Escape')for(const d of document.querySelectorAll('.hpmore[open]')){d.open=false;const s=d.querySelector('summary');if(s)s.focus();}});
const tools=mk('div','hptools');
const search=mk('input','hpsearch');
search.type='search';
search.placeholder='Search projects, folders, people';
search.setAttribute('aria-label','Search projects');
const seg=mk('span','seg hseg');
seg.setAttribute('role','group');
seg.setAttribute('aria-label','View');
const VIEWS=[['recent','Recent'],['folders','Folders'],['stage','Stage']];
let view='recent';
try{view=localStorage.getItem('ss-studio-view')||'recent';}catch(e){}
if(!VIEWS.some(([v])=>v===view))view='recent';
const segBtns=VIEWS.map(([v,label])=>{
const b=btn(label,null);
b.dataset.view=v;
b.addEventListener('click',()=>{view=v;try{localStorage.setItem('ss-studio-view',v);}catch(e){}drawProjects(true);});
seg.append(b);
return b;
});
let toolsOpen=false;
const toolsMenu=menu('More for projects','New folder, and keep every project on this computer',()=>toolsOpen,(o)=>{toolsOpen=o;});
toolsMenu.det.classList.add('hptoolsmore');
const newFolder=btn('New folder…','A folder for projects, seen by everyone in this studio','hnewfolder');
toolsMenu.box.append(newFolder);
tools.append(search,seg,toolsMenu.det);
const folderForm=mk('form','hform');
folderForm.hidden=true;
const folderIn=mk('input');
folderIn.maxLength=60;
folderIn.placeholder='The folder’s name';
folderIn.setAttribute('aria-label','New folder’s name');
const folderGo=btn('Make folder',null,'primary');
folderGo.type='submit';
const folderNo=btn('Cancel',null,'quiet hcancel');
folderNo.addEventListener('click',()=>{folderForm.hidden=true;});
folderForm.append(folderIn,folderGo,folderNo);
folderForm.addEventListener('submit',(e)=>{
e.preventDefault();
const v=folderIn.value.trim();
if(!v)return;
lobbyAct({newfolder:v},folderGo).then(()=>{folderIn.value='';folderForm.hidden=true;},()=>{});
});
newFolder.addEventListener('click',()=>{toolsMenu.det.open=false;folderForm.hidden=false;folderIn.focus();});
proj.c.insertBefore(folderForm,proj.body);
proj.c.insertBefore(tools,folderForm);
search.addEventListener('input',()=>drawProjects());
const tmpl=mk('select','htmpl');
tip(tmpl,'A new tab with a template’s tracks, routing and plug-ins. Name it, then share it with the studio.');
tmpl.setAttribute('aria-label','New from template');
tmpl.addEventListener('change',()=>{const t=tmpl.value;tmpl.value='';if(t)lobbyAct({template:t},tmpl).catch(()=>{});});
const keepL=mk('label','htick hkeepall'),keepC=mk('input');
keepC.type='checkbox';
keepL.append(keepC,mk('span','','Keep every project on this computer'));
tip(keepL,'Downloads every project in full, so a new collaborator always has a source. Off: one comes in full when you open it.');
keepC.addEventListener('change',()=>lobbyAct({keep_all:keepC.checked},keepC).catch(()=>{keepC.checked=!keepC.checked;}));
toolsMenu.box.append(keepL);
tools.insertBefore(tmpl,toolsMenu.det);
const copyLine=mk('div','hcopy dim');
copyLine.setAttribute('role','status');
copyLine.hidden=true;
proj.c.insertBefore(copyLine,proj.body);
function drawProjTools(lob){
const ts=here_()&&lob&&lob.templates||[];
tmpl.hidden=!ts.length;
if(tmpl.dataset.k!==JSON.stringify(ts)){
tmpl.dataset.k=JSON.stringify(ts);
tmpl.replaceChildren(Object.assign(mk('option','','New from template…'),{value:''}),...ts.map((t)=>Object.assign(mk('option','',t),{value:t})));
}
keepL.hidden=!here_()||!lob;
keepC.checked=!!(lob&&lob.keep_all);
if(!changed('copy',lob&&lob.copy,here_(),(ssTabs.topics.env||{}).computer))return;
copyLine.hidden=!(lob&&lob.copy);
copyLine.replaceChildren();
if(lob&&lob.copy){
const inBrowser=window.ssEnv&&ssEnv.where!=='reaper';
copyLine.append(mk('span','',lob.copy.words+ (inBrowser?'… REAPER asks before each project goes, in its own window'+ (here_()?': look there.':' on '+ (((ssTabs.topics.env||{}).computer)||'the studio’s computer')+ '.')
:'… (REAPER asks before each project goes)')));
if(here_()){
const s=btn('Stop','Stop deleting: what’s gone already stays in the Recycle Bin or Trash','hcancel');
s.addEventListener('click',()=>lobbyAct({local_stop:true},s).catch(()=>{}));
copyLine.append(s);
}
}
}
const delCopy=(x,b)=>lobbyAct({local_delete:x},b).catch(()=>{});
const studioForms=mk('div','hstudforms');
const joinB=btn('Join a studio','Paste the join code someone sent you');
const startB=btn('Start a studio','Its own folder, projects and people. Only for a different group than your others.');
const startF=mk('form','hform'),joinF=mk('form','hform');
startF.hidden=joinF.hidden=true;
const startIn=mk('input');
startIn.maxLength=80;
startIn.placeholder='Its name (a group, a project, whoever it’s with)';
startIn.setAttribute('aria-label','The new studio’s name');
const joinIn=mk('textarea');
joinIn.rows=3;
joinIn.maxLength=8000;
joinIn.placeholder='Paste the join code: the message they sent, or the line starting studiosync-join';
joinIn.setAttribute('aria-label','Join code');
const tick=(cls,text)=>{const l=mk('label','htick '+ cls),c=mk('input');c.type='checkbox';l.append(c,mk('span','dim',text));return[l,c];};
const[driveL,driveC]=tick('hdrive','Keep a copy in your cloud drive');
tip(driveL,'Also makes the studio’s folder in your cloud drive. You share it with them there, able to edit.');
const[tsL,tsC]=tick('hts','Also sign this computer in to their Tailscale network as a guest, for as long as they invited you');
tip(tsL,'So live audio and playing together reach them. If you use Tailscale for anything else, switch back from its menu afterwards.');
tsL.hidden=true;
joinIn.addEventListener('input',()=>{tsL.hidden=!/tskey-auth-/.test(joinIn.value);});
const joinGo=btn('Join studio','Connects this computer to theirs: only a code from someone you know','primary'),startGo=btn('Start studio',null,'primary');
joinGo.type=startGo.type='submit';
for(const[f,inp,go,extra]of[[joinF,joinIn,joinGo,tsL],[startF,startIn,startGo,driveL]]){
const no=btn('Cancel',null,'quiet hcancel');
no.addEventListener('click',()=>{formsTouched=true;f.hidden=true;});
f.append(inp,extra,go,no);
}
let pending=null;
const saidAt=()=>{const l=ssTabs.topics.lobby;return l&&l.said?l.said.at:0;};
const waiting=(x,el,done)=>{
pending={at:saidAt(),since:Date.now()};
setTimeout(()=>draw(true),10500);
drawStudios(ssTabs.topics.lobby);
lobbyAct(x,el).then(done,()=>{pending=null;drawStudios(ssTabs.topics.lobby);});
};
startF.addEventListener('submit',(e)=>{
e.preventDefault();
const v=startIn.value.trim();
if(v)waiting({start:v,drive:driveC.checked},startGo,()=>{startIn.value='';startF.hidden=true;});
});
joinF.addEventListener('submit',(e)=>{
e.preventDefault();
const v=joinIn.value.trim();
if(v)waiting({join:v,tailscale:!tsL.hidden&&tsC.checked},joinGo,()=>{joinIn.value='';tsL.hidden=true;tsC.checked=false;joinF.hidden=true;});
});
let formsTouched=false;
joinB.addEventListener('click',()=>{formsTouched=true;startF.hidden=true;joinF.hidden=!joinF.hidden;if(!joinF.hidden)joinIn.focus();});
startB.addEventListener('click',()=>{formsTouched=true;joinF.hidden=true;startF.hidden=!startF.hidden;if(!startF.hidden)startIn.focus();});
studioForms.append(joinF,startF,joinB,startB);
studios.c.append(studioForms);
meBtn.addEventListener('click',()=>P()&&P().edit());
notify.addEventListener('click',()=>{Notification.requestPermission().then(()=>{notify.hidden=!canNotify();});});
const onHome=()=>!main.hidden&&!document.hidden;
let sinceMap={};
try{sinceMap=JSON.parse(localStorage.getItem('ss-home-since')||'{}')||{};}catch(e){}
function stamp(){
if(!H||!H.song||document.hidden)return;
sinceMap[H.song]=new Date().toISOString().replace(/\.\d+Z$/,'Z');
const keys=Object.keys(sinceMap);
if(keys.length>40)delete sinceMap[keys[0]];
try{localStorage.setItem('ss-home-since',JSON.stringify(sinceMap));}catch(e){}
}
const want=()=>{if(onHome()){ssTabs.act('home',{want:true,since:sinceMap}).catch(()=>{});stamp();}};
setInterval(want,10000);
document.addEventListener('visibilitychange',()=>{want();draw(true);});
new MutationObserver(()=>{want();draw(true);}).observe(main,{attributes:true,attributeFilter:['hidden']});
function ago(iso){
const t=Date.parse(iso||'');
if(isNaN(t))return'';
const s=Math.max(0,(Date.now()- t)/ 1000),d=new Date(t);
if(s<60)return'just now';
if(s<3600)return Math.floor(s/ 60)+ ' min ago';
if(s<6*3600)return Math.floor(s/ 3600)+ ' h ago';
const hm=d.toLocaleTimeString([],{hour:'2-digit',minute:'2-digit'});
if(d.toDateString()===new Date().toDateString())return'today '+ hm;
if(d.toDateString()===new Date(Date.now()- 86400000).toDateString())return'yesterday '+ hm;
return d.toLocaleDateString([],{month:'short',day:'numeric'})+ (s<7*86400?' '+ hm:'');
}
const full=(iso)=>{const d=new Date(iso||'');return isNaN(d)?'':d.toLocaleString();};
function when(iso){const s=mk('time','dim hwhen',ago(iso));s.dateTime=iso||'';return tip(s,full(iso));}
function hi(){
const h=new Date().getHours();
return h<5?'Late session':h<12?'Good morning':h<18?'Good afternoon':'Good evening';
}
const where=(song,room)=>song+ (room?' / '+ room:'');
function who(u){const s=mk('span','hwho');s.dataset.avUser=u;s.dataset.avSize='20';s.append(mk('span','hname',nameOf(u)));return s;}
function empty(body,text){body.append(mk('p','dim hempty',text));}
let seen='';
try{seen=localStorage.getItem('ss-home-seen')||'';}catch(e){}
let H=null;
function markSeen(){
if(!H||!onHome())return;
const top=(H.mentions||[])[0];
if(top&&top.time&&top.time>seen){seen=top.time;try{localStorage.setItem('ss-home-seen',seen);}catch(e){}}
}
setInterval(()=>{markSeen();badge();},3000);
const popups=()=>'Notification'in window&&window.isSecureContext&&Notification.permission==='granted';
let bannerT=0;
function soft(m,place){
banner.textContent=nameOf(m.user)+ ' mentioned you'+ (place?' · '+ place:'')+ ': '+ m.text;
banner.hidden=false;
clearTimeout(bannerT);
bannerT=setTimeout(()=>{banner.hidden=true;},12000);
try{if(navigator.vibrate)navigator.vibrate(120);}catch(e){}
}
banner.addEventListener('click',()=>{banner.hidden=true;});
const told=new Set(),since=Date.now()- 600000;
let primed=false,lastX=null;
function notifyNew(x){
const news=[];
for(const c of x.convs||[]){
for(const[m,isMen]of[[c.men,true],[c.last,false]]){
if(!m||!m.id||told.has(m.id))continue;
told.add(m.id);
if(primed&&!(Date.parse(m.time||'')<since))news.push({m,isMen,c});
}
}
primed=true;
for(const{m,isMen,c}of news){
const place=c.kind==='ch'?'#'+ c.name:c.kind==='dm'?'direct message':c.name;
if(!popups()){if(isMen)soft(m,place);continue;}
if(!document.hidden)continue;
try{new Notification(nameOf(m.user)+ (isMen?' mentioned you':'')+ ' · '+ place,{body:m.text,tag:'ss-'+ m.id});}catch(e){}
}
}
function chatNews(){
const x=ssTabs.topics.chat_index;
if(!x||x===lastX)return;
lastX=x;
notifyNew(x);
badge();
}
addEventListener('ss-state',chatNews);
addEventListener('ss-tabs',chatNews);
function badge(){
const x=ssTabs.topics.chat_index,n=x?x.total||0:0;
document.title=(n?'('+ n+ ') ':'')+ 'StudioSync';
const tab=document.querySelector('nav.tabs .tab[data-tab="chat"]');
if(!tab)return;
let b=tab.querySelector('.hbadge');
if(!n){if(b)b.remove();return;}
if(!b){b=mk('span','hbadge');tab.append(b);}
b.textContent=n>99?'99+':String(n);
b.setAttribute('aria-label',n+ ' new for you');
}
function open(song,room,b){
b.disabled=true;
b.textContent='Opening…';
ssTabs.act('home',{open:{song,room:room||'main'}},b).catch(()=>{})
.finally(()=>setTimeout(()=>{b.disabled=false;b.textContent=b.dataset.label;},4000));
}
function openBtn(p){
if(p.current){
const b=btn('Arrange','The tracks of this project, as everyone sees them','hopen hcur primary');
b.addEventListener('click',()=>ssTabs.go('project/arrange'));
return b;
}
const b=btn('Open',p.open?'Already open in another tab here: brings it to the front':'Opens it in REAPER on this computer','hopen');
b.dataset.label=b.textContent;
b.addEventListener('click',()=>open(p.name,null,b));
return b;
}
let openStud=null,oldOpen=false;
function pendingText(){
if(!pending)return'';
const l=ssTabs.topics.lobby;
if((l&&l.said?l.said.at:0)!==pending.at||Date.now()- pending.since>45000){pending=null;return'';}
return Date.now()- pending.since>10000?'Still waiting for REAPER on this computer. It may be showing its own box: look in its window, or check Health.'
:'Sent. Waiting for REAPER on this computer to answer…';
}
const inviteStep=(lob)=>here_()&&((lob&&lob.checklist)||[]).some((x)=>!x.done&&/^Invite someone/.test(x.text));
function studioCard(s,inv){
const li=mk('li','hstud card'+ (s.current?' current':''));
const top=mk('div','hshead');
top.append(mk('span','hsname',s.name));
if(s.role&&s.role!=='member')top.append(mk('span','chip hsrole',s.role));
if(s.current)top.append(mk('span','chip accent','Open now'));
if(s.waiting)top.append(mk('span','chip warn','Waiting to be let in'));
li.append(top);
const meta=[s.projects!=null?s.projects+ (s.projects===1?' project':' projects'):null,(s.people||[]).length?s.people.map(nameOf).join(', '):null].filter(Boolean).join(' · ');
if(meta)li.append(mk('div','dim hsmeta',meta));
if(s.join)li.append(mk('div','dim hsmeta',s.join+ '.'));
if(s.quiet)li.append(mk('div','dim hsmeta hsquiet','Nobody in it has been online for '+ s.quiet+ ' days. Closed, or were you taken out? If so, use Leave studio under ⋯.'));
const acts=mk('div','hsacts');
if(!s.current){
const o=btn('Open','Shows its projects, and new projects go to it from now on','hopen');
o.addEventListener('click',()=>lobbyAct({use:s.id},o).catch(()=>{}));
acts.append(o);
}else if(here_()&&inv){
const p=btn('Invite collaborators','Invitation messages and links, open invitations and guests','hpeople');
p.addEventListener('click',()=>ssTabs.go('studio/people'));
acts.append(p);
}
if(here_()){
const m=menu('More for '+ s.name,'Rename, leave or end this studio',()=>openStud===s.id,(o)=>{if(o)openStud=s.id;else if(openStud===s.id)openStud=null;});
const manage=s.role&&s.role!=='member',owner=s.role==='owner';
if(manage&&!s.waiting){
const r=btn('Rename','Everyone sees the new name. Folder names, here and in the cloud drive, stay as they are.','hrename');
r.addEventListener('click',()=>{
m.det.open=false;
ssAsk.prompt('Everyone in it sees the new name. Its folders keep the name they were made with.',s.name,{title:'Rename '+ s.name,yes:'Rename'}).then((name)=>{
if(name&&name.trim()&&name.trim()!==s.name)waiting({rename:{studio:s.id,name:name.trim()}},r,()=>{});
});
});
m.box.append(r);
}
if(s.folder||s.drive)m.box.append(mk('div','dim hsfolder',[s.folder?'Folder: '+ s.folder:null,s.drive?'Drive: '+ s.drive:null].filter(Boolean).join('  ·  ')));
const l=btn(owner?'End studio':'Leave studio',owner?'Every computer stops syncing it. To stay, make someone else the owner first.'
:'This computer stops syncing it. You keep your copy, and someone can invite you again.','hleave danger');
l.addEventListener('click',()=>{
m.det.open=false;
const q=owner?{title:'End '+ s.name+ ' for everyone?',yes:'End studio',danger:true,text:'Every computer stops syncing it. Everyone keeps their copy, and its projects stay open as ordinary projects.'}
:{title:'Leave '+ s.name+ '?',yes:'Leave studio',text:'This computer stops syncing it. Your copy stays on this computer, and its projects stay open as ordinary projects. Someone can invite you again.'};
ssAsk.confirm(q.text,q).then((yes)=>{if(yes)waiting({leave:s.id,sure:true},l,()=>{});});
});
m.box.append(l);
acts.append(m.det);
}
li.append(acts);
return li;
}
function drawStudios(lob){
const b=studios.body,ss=(lob&&lob.studios)||[],none=!!lob&&!ss.length;
studioForms.hidden=!here_();
if(none){if(colA.firstChild!==studios.c)colA.prepend(studios.c);}else if(studios.c.previousElementSibling!==proj.c)proj.c.after(studios.c);
if(none&&here_()&&!formsTouched&&startF.hidden&&joinF.hidden)joinF.hidden=false;
if(!none&&!formsTouched&&!joinF.hidden&&!joinIn.value)joinF.hidden=true;
joinB.hidden=!joinF.hidden&&none;
proj.c.hidden=none&&!(H&&H.studio);
if(lob&&lob.drive&&startF.hidden){setText(driveL.lastChild,'Keep a copy on '+ lob.drive.label);driveC.checked=!!lob.drive.on;}
const say=pendingText();
if(!changed('studios',here_(),lob&&[lob.studios,lob.old,lob.said],say,inviteStep(lob)))return;
if(!lob){b.replaceChildren(stateEl('loading','Asking for your studios…','Still waiting. Is REAPER open here, with StudioSync running? Health shows what’s wrong.','Open Health',()=>ssTabs.go('health/checks')));return;}
b.replaceChildren();
if(ss.length){
const ul=mk('ul','hstudlist');
for(const s of ss)ul.append(studioCard(s,!inviteStep(lob)));
b.append(ul);
}else b.append(mk('p','state',here_()?'You’re not in a studio yet. Join one with the code someone sent you, or start your own.'
:'This page isn’t in a studio yet. Join or start one in StudioSync on the computer where REAPER runs.'));
const t=say||(lob.said&&lob.said.text);
if(t)b.append(mk('p','hsaid'+ (say||lob.said.ok?' dim':' bad'),t));
if(here_()&&(lob.old||[]).length){
const det=mk('details','hsarch');
det.append(mk('summary','dim','Archived ('+ lob.old.length+ ')'));
det.open=oldOpen;
det.addEventListener('toggle',()=>{oldOpen=det.open;});
det.append(mk('p','dim hempty','Closed or left: nothing syncs here any more. Your copy stays until you delete it.'));
const ol=mk('ul','hstudlist hold');
for(const o of lob.old){
const li=mk('li','hstud card');
li.dataset.key=o.key;
li.append(mk('span','hsname',o.name));
const acts=mk('div','hsacts');
const del=btn('Delete my copy','Goes to the Recycle Bin or Trash. Nobody else’s copy is touched.','hdel danger',o.why||'Nothing to delete');
del.disabled=!o.can;
del.addEventListener('click',()=>{
ssAsk.confirm('It goes to the Recycle Bin or Trash. Nobody else’s copy is touched.',{title:'Delete this computer’s copy of '+ o.name+ '?',yes:'Delete my copy',danger:true})
.then((yes)=>{if(yes)lobbyAct({delete:o.key,sure:true},del).catch(()=>{});});
});
const keep=btn('Keep and hide','Stays on this computer; it just leaves this list','hkeep');
keep.addEventListener('click',()=>lobbyAct({keep:o.key},keep).catch(()=>{}));
acts.append(keep,del);
li.append(acts);
if(!o.can&&o.why)li.append(mk('div','dim hsmeta',o.why));
ol.append(li);
}
det.append(ol);
b.append(det);
}
}
function drawChecklist(lob,e){
const steps=(lob&&lob.checklist)||[],f=e.front||{};
const share=here_()&&H&&H.studio&&!!e.front&&!f.shared&&!f.point;
const hide=!steps.length||!(lob.studios||[]).length;
guide.c.hidden=hide;
if(hide||!changed('guide',steps,here_(),share,f.name))return;
const ol=mk('ol','hguide');
let first=true;
const go=(label,does,fn)=>{const a=btn(label,does,first?'primary':'');first=false;a.addEventListener('click',()=>fn(a));return a;};
for(const x of steps){
const li=mk('li','hstep'+ (x.done?' done':''));
const words=()=>mk('span','hstext'+ (x.done?' dim':''),x.ts?'On Tailscale':x.text);
li.append(x.done?ssIcon('check','Done'):mk('span','hstepdot'));
if(x.done)li.append(words());
else{
if(/^Share a project/.test(x.text)){
if(share)li.append(go('Share this project','Shares the project open in REAPER with the studio: REAPER asks the rest',(a)=>lobbyAct({share:true},a).catch(()=>{})));
else li.append(words(),mk('span','dim hsmeta','Open it in REAPER first.'));
}else if(/^Invite someone/.test(x.text)){
if(here_())li.append(go('Invite collaborators','Invitation messages and links',()=>ssTabs.go('studio/people')));
else li.append(words(),mk('span','dim hsmeta','Do this in StudioSync on the computer where REAPER runs.'));
}else if(/^Open a project/.test(x.text)){
li.append(go('Pick a project','Goes to Projects',()=>{proj.c.scrollIntoView({block:'nearest'});(proj.body.querySelector('.hopen:not(:disabled)')||search).focus();}));
}else if(x.ts){
const[what,miss]=x.text.split(/(?<=\))\. /);
li.append(mk('span','hstext',what),ssGetTs('',first?'primary':''),mk('span','dim hsmeta',miss+ '.'));
}else li.append(words(),...(/^Get let in/.test(x.text)?[mk('span','dim hsmeta','Tell whoever invited you that you’ve joined.')]:[]));
}
ol.append(li);
}
guide.body.replaceChildren(ol);
if(here_()){
const h=btn('Hide','The steps don’t come back','quiet hcancel');
h.addEventListener('click',()=>lobbyAct({checklist:'hide'},h).catch(()=>{}));
guide.body.append(h);
}
}
let openMenu=null,archOpen=false;
let showOlder=false;
function projMenu(p,h){
const m=menu('More for '+ p.name,'Pin, stage, folder, rooms, archive',()=>openMenu===p.name,(o)=>{if(o)openMenu=p.name;else if(openMenu===p.name)openMenu=null;});
const box=m.box;
const send=(x,el)=>{openMenu=null;lobbyAct(Object.assign({song:p.name},x),el).catch(()=>{});};
const pin=btn(p.pinned?'Unpin':'Pin to the top','For you only: pinned projects come first');
pin.addEventListener('click',()=>send({pin:!p.pinned},pin));
const row=(label,el)=>{const l=mk('label','hprow');l.append(mk('span','dim',label),el);return l;};
const st=mk('select');
for(const s of[''].concat(h.stages||[])){const o=mk('option','',s||'(none)');o.value=s;st.append(o);}
st.value=p.stage||'';
st.addEventListener('change',()=>send({stage:st.value},st));
const fs=mk('select');
for(const f of[''].concat(h.folders||[])){const o=mk('option','',f||'(no folder)');o.value=f;fs.append(o);}
const nf=mk('option','','New folder…');
nf.value='\u0000new';
fs.append(nf);
fs.value=p.folder||'';
const fin=mk('input');
fin.hidden=true;
fin.maxLength=60;
fin.placeholder='New folder: type, then Enter';
fin.setAttribute('aria-label','New folder for '+ p.name);
fs.addEventListener('change',()=>{if(fs.value==='\u0000new'){fin.hidden=false;fin.focus();}else send({folder:fs.value},fs);});
fin.addEventListener('keydown',(e)=>{if(e.key==='Enter'&&fin.value.trim()){e.preventDefault();send({folder:fin.value.trim()},fin);}});
box.append(pin,row('Stage',st),row('Folder',fs),fin);
for(const r of(p.roomnames||[]).filter((x)=>x!==(p.current?h.room||'main':'main'))){
const rb=btn('Open room '+ r,'Opens '+ p.name+ ' in room '+ r,'hroom');
rb.dataset.label=rb.textContent;
rb.addEventListener('click',()=>open(p.name,r,rb));
box.append(rb);
}
const ar=btn(p.archived?'Unarchive':'Archive',p.archived?'Back in the list':'For you only: folded away at the end of the list');
ar.addEventListener('click',()=>send({archive:!p.archived},ar));
box.append(ar);
if(here_()){
const d=btn(p.full?'Delete my local copy…':'Only its listing is here',p.full?'Goes to the Recycle Bin or Trash once another copy is confirmed; REAPER asks first. Nobody else is affected.'
:null,'hdelcopy','Only its listing is here: open it to bring the rest, then it can be deleted.');
d.disabled=!p.full;
d.addEventListener('click',()=>{openMenu=null;m.det.open=false;delCopy({song:p.name},d);});
box.append(d);
}
return m.det;
}
function projCard(p){
const li=mk('li','hproj'+ (p.current?' current':'')+ (p.pinned?' pinned':''));
const top=mk('div','hptop');
top.append(mk('span','hpname',p.name));
if(p.pinned)top.append(tip(mk('span','chip hpin','Pinned'),'For you only: pinned projects come first'));
if(p.stage)top.append(mk('span','chip hstage'+ (/^done$/i.test(p.stage)?' ok':''),p.stage));
if(p.current)top.append(mk('span','chip accent','Open now'));
const faces=mk('span','hfaces');
for(const x of p.online||[]){
const fspan=mk('span','hface'+ (x.rec?' rec':''));
fspan.append(av(x.user,22));
tip(fspan,nameOf(x.user)+ (x.room?' in '+ x.room:'')+ (x.rec?', recording':x.play?', playing':''));
faces.append(fspan);
}
top.append(faces);
li.append(top);
const ln=mk('div','hplast'+ (p.last?'':' dim'));
if(p.last){
if(p.last.user)ln.append(who(p.last.user));
ln.append(mk('span','hwhat',(p.last.what||'worked on it')+ (p.last.room&&p.last.room!=='main'?' ('+ p.last.room+ ')':'')),when(p.last.time));
}else ln.append(mk('span','','Nothing yet.'));
if(p.folder){const f=mk('span','dim hpfolder');f.append(ssIcon('next'),p.folder);ln.append(f);}
li.append(ln);
if(!p.current&&p.since>0){
const sn=mk('div','hsince',(p.since>=40?'40+':p.since)+ (p.since===1?' change':' changes')+ ' by others since you were last here');
tip(sn,'Since '+ full(p.since_at));
li.append(sn);
}
const acts=mk('div','hpacts');
acts.append(openBtn(p),mk('span','hpinv'),projMenu(p,H));
li.append(acts);
return li;
}
function matches(p,q){
if(!q)return true;
const hay=[p.name,p.folder||'',p.stage||'',p.last&&p.last.user?p.last.user+ ' '+ nameOf(p.last.user):'',
...(p.online||[]).map((x)=>x.user+ ' '+ nameOf(x.user))].join(' ').toLowerCase();
return q.split(/\s+/).every((w)=>hay.includes(w));
}
function groupBy(list,key,order,none){
const by=new Map();
for(const p of list){const k=key(p);if(!by.has(k))by.set(k,[]);by.get(k).push(p);}
const names=[...new Set([...order,...[...by.keys()].sort((a,z)=>a.localeCompare(z))])].filter((k)=>k!==''&&by.has(k));
if(by.has(''))names.push('');
return names.map((k)=>[k||none,by.get(k),k]);
}
function folderHead(name,n,key){
const h4=mk('h4','hgroup',name+ ' ('+ n+ ')');
if(!key||!here_())return h4;
const hd=mk('div','hfolderhead');
hd.dataset.folder=key;
hd.append(h4);
if(n){
const d=btn('Delete my local copies…','This computer’s copies of what’s in it, each once another copy is confirmed; REAPER asks before each. Nobody else is affected.','quiet hdelcopy');
d.addEventListener('click',()=>delCopy({folder:key},d));
hd.append(d);
}else{
const r=btn('Remove this folder','It has no projects: it goes for everyone in the studio','quiet hrmfolder');
r.addEventListener('click',()=>ssAsk.confirm('It has no projects. It goes for everyone in the studio.',{title:'Remove the folder '+ key+ '?',yes:'Remove folder',danger:true}).then((yes)=>{
if(yes)lobbyAct({rmfolder:key,sure:true},r).catch(()=>{});
}));
hd.append(r);
}
return hd;
}
let profVer=0;
function drawProjects(force){
const h=H,pl=proj.body;
for(const b of segBtns)b.setAttribute('aria-pressed',String(b.dataset.view===view));
if(!h){pl.replaceChildren();seenKey.delete('proj');return;}
const q=search.value.trim().toLowerCase();
if(!force&&!changed('proj',h.projects,h.folders,h.stages,h.room,h.song,here_(),view,q,showOlder,profVer,minute()))return;
pl.replaceChildren();
const all=(h.projects||[]).filter((p)=>matches(p,q));
const live=all.filter((p)=>!p.archived),arch=all.filter((p)=>p.archived);
live.sort((a,z)=>(z.pinned?1:0)- (a.pinned?1:0));
const fold=view==='recent'&&!q&&!showOlder?live.filter((p)=>p.older).length:0;
const groups=view==='folders'?groupBy(live,(p)=>p.folder||'',h.folders||[],'No folder')
:view==='stage'?groupBy(live,(p)=>p.stage||'',h.stages||[],'No stage'):[['',fold?live.filter((p)=>!p.older):live]];
for(const[name,ps,key]of groups){
if(view!=='recent')pl.append(view==='folders'?folderHead(name,ps.length,key):mk('h4','hgroup',name+ ' ('+ ps.length+ ')'));
const ul=mk('ul','hprojlist');
for(const p of ps)ul.append(projCard(p));
pl.append(ul);
}
if(fold){
const more=btn('Show '+ fold+ ' older project'+ (fold===1?'':'s'),null,'holder');
more.addEventListener('click',()=>{showOlder=true;drawProjects();});
pl.append(more);
}
if(view==='folders'&&!q){
const used=new Set((h.projects||[]).map((p)=>p.folder||''));
for(const f of(h.folders||[]).filter((x)=>!used.has(x)))pl.append(folderHead(f,0,f),mk('p','dim hempty','Empty: move a project here from its ⋯ menu.'));
}
if(!live.length){
const d=mk('div','state');
d.append(mk('p','',q?'No project matches “'+ search.value.trim()+ '”.':(h.projects||[]).length?'Every project here is archived.'
:here_()?'No projects in this studio yet. Open a project in REAPER and share it: it shows up here.':'No projects in this studio yet.'));
if(q){const c=mk('button','','Clear search');c.type='button';c.addEventListener('click',()=>{search.value='';drawProjects();search.focus();});d.append(c);}
pl.append(d);
}
if(arch.length){
const det=mk('details','harch');
det.append(mk('summary','dim','Archived ('+ arch.length+ ')'));
const ul=mk('ul','hprojlist');
for(const p of arch)ul.append(projCard(p));
det.append(ul);
det.open=archOpen||!!q;
det.addEventListener('toggle',()=>{if(!q)archOpen=det.open;});
pl.append(det);
}
}
function drawLobby(h,e){
const f=e.front||{},noProject=e.front?!f.project:!h.song;
const unshared=noProject&&!!e.front&&!f.shared;
if(!changed('lobby',noProject,unshared,f.name,f.point,f.shared,h.studio,e.computer,here_()))return;
lobbyNote.hidden=!noProject;
if(noProject)setText(lobbyNote,here_()?'No studio project is open in REAPER: open one from Projects.'
:'No studio project is open on '+ (e.computer||'the computer serving this page')+ ': open one from Projects and it opens there.');
shareBar.hidden=!unshared;
shareBar.replaceChildren();
if(!unshared)return;
const nm=(f.name||'').replace(/\.rpp$/i,'');
if(f.point){
shareBar.append(mk('span','','“'+ nm+ '” is a point from History, open in a tab of its own: nothing in it is synced.'));
if(here_()){
const c=btn('Close this tab','Closes it in REAPER without asking. Nothing in it reaches anyone, so nothing is lost for the others.','hcancel hclosept');
c.addEventListener('click',()=>lobbyAct({close_point:true},c).catch(()=>{}));
shareBar.append(c);
}
return;
}
shareBar.append(mk('span','',(nm?'“'+ nm+ '”':'The project in front')+ (here_()?' is open in REAPER and isn’t shared yet.':' is open on '+ (e.computer||'that computer')+ ' and isn’t shared yet.')));
if(here_()&&h.studio){
const s=btn('Share with '+ h.studio,'Shares it with this studio: REAPER asks the rest (lanes, format, names)','hopen primary');
s.addEventListener('click',()=>lobbyAct({share:true},s).catch(()=>{}));
shareBar.append(s);
}
}
let lastH=null,lastP=null,lastL=null,lastE='',lastPK='';
function draw(force){
const h=ssTabs.topics.home,prof=ssTabs.topics.profiles,lob=ssTabs.topics.lobby,e=ssTabs.topics.env||{};
const eKey=JSON.stringify([e.computer,e.studio,e.front&&[e.front.name,e.front.project,e.front.shared,e.front.point]]);
if(!force&&h===lastH&&prof===lastP&&lob===lastL&&eKey===lastE)return;
const pk=JSON.stringify(prof||null);
if(pk!==lastPK){lastPK=pk;profVer++;}
lastH=h;lastP=prof;lastL=lob;lastE=eKey;H=h||null;
const me=(h&&h.me)||(prof&&prof.me)||'';
if(changed('me',me,profVer))meBtn.replaceChildren(me?av(me,40):mk('span','av','?'));
setText(hello,hi()+ (me?', '+ nameOf(me):''));
const inOther=h&&!h.song&&e.front&&e.front.project;
setText(sub,h?[h.studio,h.song?'in '+ where(h.song,h.room):inOther?'you’re in '+ e.front.project+ (e.studio?' ('+ e.studio+ ')':''):null].filter(Boolean).join(' · '):'');
statusRow.hidden=!h;
if(!h){
cards.hidden=true;air.hidden=true;lobbyNote.hidden=shareBar.hidden=note.hidden=true;
seenKey.delete('lobby');
const off=ssTabs.engine()===false,remote=!here_();
if(changed('top',off,remote)){
topState.replaceChildren(off?remote?stateEl('offline','Can’t reach StudioSync on '+ (e.computer||'the computer running REAPER')+ '.',null,'Try again',(b)=>ssTabs.act('home',{want:true,since:sinceMap},b).catch(()=>{}))
:stateEl('offline','Live sync isn’t running on this computer, so there’s nothing to show yet.',null,'Check Health',()=>ssTabs.go('health/checks'))
:stateEl('loading','Asking StudioSync on '+ (remote?e.computer||'the computer running REAPER':'this computer')+ '…',
'Still waiting. Is REAPER open '+ (remote?'there':'here')+ ', with StudioSync running? Health shows what’s wrong.','Open Health',()=>ssTabs.go('health/checks')));
}
badge();
return;
}
cards.hidden=false;
if(changed('top',h.error||''))topState.replaceChildren(...(h.error?[stateEl('error','The studio couldn’t be read here: '+ h.error,null,'Try again',(b)=>ssTabs.act('home',{want:true,since:sinceMap},b).catch(()=>{}))]:[]));
drawLobby(h,e);
drawStudios(lob);
drawChecklist(lob,e);
drawProjTools(lob);
note.hidden=!h.opened;
if(h.opened)setText(note,h.opened.said?h.opened.said:'Opening '+ where(h.opened.song,h.opened.room)+ ' on that computer…');
const mine=prof&&prof.people&&prof.people[me];
if(document.activeElement!==statusIn&&statusIn.value!==((mine&&mine.status)||'')){statusIn.value=(mine&&mine.status)||'';statusSent=statusIn.value;}
const rec=(h.online||[]).filter((x)=>x.rec),play=(h.online||[]).filter((x)=>x.play&&!x.rec);
air.hidden=!rec.length&&!play.length;
air.className='hair'+ (rec.length?' rec':' play');
setText(air,rec.length?'On air: '+ rec.map((x)=>nameOf(x.user)+ ' recording in '+ where(x.song,x.room)).join(', ')
:play.map((x)=>nameOf(x.user)+ ' is playing '+ where(x.song,x.room)).join(', '));
if(changed('for',h.unread,h.unread_by,h.unread_at,h.mentions,h.todos,seen,profVer,minute())){
const f=foryou.body,at=f.contains(document.activeElement)&&document.activeElement.value;
f.replaceChildren();
if(h.unread){
const by=(h.unread_by||[]).map((c)=>(c.kind==='ch'?'#':'')+ c.name+ ' '+ c.n).join(' · ');
const u=mk('button','hunread',h.unread+ (h.unread===1?' unread message':' unread messages')+ (h.unread_by?'':' in this project')
+ (h.unread_at?' ('+ h.unread_at+ ' mention'+ (h.unread_at===1?'':'s')+ ' of you)':''));
if(by)u.append(mk('span','dim hby',by));
u.type='button';
tip(u,'Since you last read them');
u.addEventListener('click',()=>{ssTabs.go('chat');const t=document.getElementById('text');if(t)t.focus();});
f.append(u);
}
if((h.mentions||[]).length){
f.append(mk('h4','','Mentions'));
const ul=mk('ul','hlist');
for(const m of h.mentions){
const li=mk('li',(m.time||'')>seen?'new':'');
const top=mk('div','hline');
top.append(who(m.user),m.where?mk('span','dim hwhere',m.where):'',when(m.time));
li.append(top,mk('div','hmtext',m.text));
ul.append(li);
}
f.append(ul);
}
if((h.todos||[]).length){
f.append(mk('h4','','To-dos for you'));
const ul=mk('ul','hlist');
for(const d of h.todos){
const li=mk('li');
const l=mk('label','htick'),box=mk('input');
box.type='checkbox';box.value=d.id||'';box.disabled=!d.id;box.checked=ticked.has(d.id);
box.addEventListener('change',()=>{
const on=box.checked;
const keep=(v)=>{if(v)ticked.add(d.id);else ticked.delete(d.id);};
keep(on);
ssTabs.act('chat',{scope:'band',done:d.id,on},box).catch(()=>{keep(!on);box.checked=!on;});
});
l.append(box,mk('span','hmtext',d.text));
li.append(l,mk('div','dim hmeta','from '+ nameOf(d.user)+ (d.where?' · '+ d.where:'')+ ' · '+ ago(d.time)));
ul.append(li);
}
f.append(ul);
}
if(at){const b=[...f.querySelectorAll('.htick input')].find((x)=>x.value===at);if(b)b.focus({preventScroll:true});}
if(!f.childNodes.length)empty(f,'All caught up. Mentions and to-dos that name you show up here.');
}
const statuses=(h.online||[]).map((x)=>prof&&prof.people&&prof.people[x.user]&&prof.people[x.user].status||'');
if(changed('online',h.online,h.computers,statuses,me,profVer)){
const o=onl.body;
o.replaceChildren();
const others=(h.online||[]).filter((x)=>!x.me);
const chips=mk('ul','hchips');
for(const x of h.online||[]){
const li=mk('li','hchip'+ (x.me?' me':'')+ (x.rec?' rec':x.play?' play':'')+ (x.away?' away':''));
li.append(who(x.user));
const other=x.me&&x.user!==me;
li.append(mk('span','dim hwhere',where(x.song,x.room)+ (x.me?' (you'+ (other?', on '+ x.user:x.away?', another tab':'')+ ')':x.away?' (away)':'')));
const also=(x.devices||[]).slice(1).map((d)=>(d.user!==x.user?d.user+ ': ':'')+ where(d.song,d.room)+ (d.rec?' (recording)':d.play?' (playing)':''));
if(also.length)li.append(mk('span','dim halso','also '+ also.join(', ')));
const st=prof&&prof.people&&prof.people[x.user]&&prof.people[x.user].status;
if(st)li.append(tip(mk('span','hstatus','“'+ st+ '”'),'Their status line'));
tip(li,x.rec?'Recording':x.play?'Playing':x.away?'StudioSync is open but another tab is in front':'Here');
chips.append(li);
}
o.append(chips);
if(!others.length)empty(o,'Nobody else is online right now.');
const asks=(h.computers||[]).filter((c)=>c.state==='asks');
if(asks.length){
const p=mk('p','hline dim',asks.map((c)=>c.user).join(', ')+ (asks.length===1?' says it’s yours. ':' say they’re yours. ')),b=btn('Answer','Settings > Devices: say whether it’s one of your computers');
b.addEventListener('click',()=>ssTabs.go('settings/devices'));
p.append(b);
o.append(p);
}
}
drawProjects();
takes.c.hidden=!(h.takes||[]).length;
if(changed('takes',h.takes,profVer,minute())){
takes.body.replaceChildren();
const tl=mk('ul','hlist');
for(const t of h.takes||[]){
const li=mk('li');
const top=mk('div','hline');
top.append(who(t.user),mk('span','hmtext',(t.track?t.track:'a take')+ ' · '+ where(t.song,t.room!=='main'?t.room:null)),when(t.time));
li.append(top);
if(t.name)li.append(mk('div','dim hmeta',t.name));
tl.append(li);
}
takes.body.append(tl);
}
bnc.c.hidden=!(h.bounces||[]).length;
if(changed('bounces',h.bounces,profVer,minute())){
bnc.body.replaceChildren();
const bl=mk('ul','hlist');
for(const x of h.bounces||[]){
const li=mk('li');
const top=mk('div','hline');
if(x.user)top.append(who(x.user));
top.append(mk('span','chip hkind '+ (x.kind==='mix'?'accent':''),x.kind==='mix'?'mix':'stems'),mk('span','hmtext',x.song),when(x.time));
li.append(top);
tip(li,x.name);
bl.append(li);
}
bnc.body.append(bl);
}
last.c.hidden=!(h.recap&&(h.recap.lines||[]).length);
if(!last.c.hidden&&changed('last',h.recap,minute())){
last.body.replaceChildren();
const lu=mk('ul','hrecap');
for(const l of h.recap.lines)lu.append(mk('li',/^\s/.test(l)?'sub':'',l.trim()));
last.body.append(when(h.recap.time),lu);
}
markSeen();
badge();
}
addEventListener('ss-state',()=>draw(false));
addEventListener('ss-tabs',()=>draw(false));
addEventListener('ss-profiles',()=>draw(true));
setInterval(()=>{if(onHome())draw(true);},30000);
draw(true);
want();
})();
