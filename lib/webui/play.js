'use strict';
const ssNameOf=(u)=>(window.ssProfiles?ssProfiles.name(u):u);
const ssSession=(o,el)=>(window.ssTabs?ssTabs.act('session',o,el):Promise.reject(new Error('no tabs')));
function presence(p){
if(!p)return;
const s=(window.ssTabs&&ssTabs.topics.session)||{},following=followed();
const ul=$('people');
const items=(p.people||[]).map((x)=>{
const devs=(x.devices||[]).map((d)=>d.user);
return{x,name:ssNameOf(x.user),following:x.me&&following,role:!x.me&&s.people&&s.people[x.user]&&s.people[x.user].role,
sync:syncOf(p,x.user)||(x.me&&p.sync&&p.sync.me&&{me:p.sync.me})||null,
drv:x.user===p.driver||devs.includes(p.driver),granted:(p.granted||[]).includes(x.user),grant:p.mode==='admins'&&!!p.may_grant&&!x.me};
});
for(const u of p.granted||[])if(!(p.people||[]).some((x)=>x.user===u))items.push({note:ssNameOf(u)+ ': can edit here (not here now)'});
if((p.people||[]).length<2)items.push({note:'Nobody else is here right now.'});
ssTabs.rows(ul,items,(i)=>(i.x?'u:'+ i.x.user:'n:'+ i.note),personRow);
checkLines(p.checks);
awayFold(ul,s.offline||[],p);
const claims=(p.claims||[]).map((c)=>({c,name:ssNameOf(c.user),mine:!!(s.me&&c.user===s.me)}));
ssTabs.rows($('claims'),claims.length?claims:[{none:1}],(i)=>(i.c?JSON.stringify([i.c.user,i.c.kind,i.c.name,i.c.from,i.c.to]):'none'),claimRow);
}
function followed(){
const w=ssShell.following().words||'';
return w&&w[0].toLowerCase()+ w.slice(1);
}
function checkLines(c){
const box=$('pcheck'),remote=!!window.ssEnv&&ssEnv.where==='remote';
const rows=((c&&c.list)||[]).map((q)=>({id:q.user+ '\n'+ q.id,line:(q.me?'You':ssNameOf(q.user))+ ': '+ q.text,how:q.how,go:q.go,label:q.label,
act:remote?undefined:q.act}));
if(c&&!rows.length&&!c.looking)rows.push({id:'fine'});
box.hidden=!rows.length;
ssTabs.rows(box,rows,(r)=>r.id,checkRow);
}
function checkRow(r){
if(!r.line){const li=el('li','pfine');li.append(ssIcon('check'),el('span','','Everyone’s ready'));return li;}
const li=el('li','pwrong');
li.append(ssIcon('warning'),el('span','pwhat',r.line));
if(r.act||r.go){
const b=el('button','',r.label);
b.type='button';
ssTip(b,{name:r.label,does:r.act?'Updates StudioSync on this computer':'Opens the list of plug-ins this computer doesn’t have'});
b.addEventListener('click',()=>{if(r.go)ssTabs.go(r.go);else ssTabs.act('health',{act:r.act},b).catch(()=>{});});
li.append(b);
}else{
const b=el('button','','How'),how=el('p','phow',r.how);
b.type='button';
b.title='Says what to do about it';
how.hidden=true;
b.setAttribute('aria-expanded','false');
b.addEventListener('click',()=>{how.hidden=!how.hidden;b.setAttribute('aria-expanded',String(!how.hidden));});
li.append(b,how);
}
return li;
}
const syncOf=(p,user)=>(p.sync&&(p.sync.people||[]).find((y)=>y.user===user))||null;
function personRow(i){
if(!i.x)return el('li','dim',i.note);
const x=i.x,li=el('li',x.me?'me':'');
li.dataset.avUser=x.user;
const devs=(x.devices||[]).map((d)=>d.user);
li.append(el('span','name',i.name+ (x.me?' (you)':'')));
if(devs.length)li.append(el('span','dim',' on '+ devs.join(', ')));
if(i.role==='owner'||i.role==='admin'||i.role==='guest')li.append(el('span','badge',i.role));
if(i.drv)li.append(el('span','badge drv','in control'));
if(i.following)li.append(el('span','badge',i.following));
if(x.follows)li.append(el('span','badge',(x.me?(x.devices||[]).filter((d)=>d.follows).map((d)=>d.user).join(', ')+ ' ':'')+ 'following you'));
if(x.recording)li.append(el('span','badge rec','recording'));
else if(x.playing)li.append(el('span','badge play','playing'));
if(x.live==='ts')li.append(el('span','badge','a bar or more behind'));
if(x.call)li.append(el('span','badge','on the call'));
if(i.sync&&window.ssShell){
const h=i.sync.me?{words:ssShell.some(i.sync.me)+ ' still coming',cls:'wait',icon:'coming'}:ssShell.has(i.sync);
const s=el('span','psync ssgot '+ h.cls);
s.append(ssIcon(h.icon),h.words);
li.append(s);
}
const mb=el('button','pmenu-b');
mb.type='button';
mb.append(ssIcon('more'));
mb.title=x.me?'Your name and colour':'Follow, hand over, give them control, their role';
mb.setAttribute('aria-label','Menu for '+ i.name);
mb.setAttribute('aria-haspopup','menu');
mb.addEventListener('click',(e)=>{e.stopPropagation();personMenu(x,mb);});
li.append(mb);
if((x.armed||[]).length)li.append(el('div','armed','armed: '+ x.armed.join(', ')));
if(i.granted)li.append(el('span','badge','can edit here'));
if(i.grant){
const b=el('button','',i.granted?'Revoke':'Let edit');
b.type='button';
b.title=i.granted?'Take back their editing in this room':'Let them edit in this room as an admin would (this room only; a guest’s other limits stay)';
b.addEventListener('click',()=>ssTabs.act('grants',{user:x.user,on:!i.granted},b).catch(()=>{}));
li.append(b);
}
return li;
}
function claimRow(i){
if(!i.c)return el('li','dim','None');
const c=i.c,what=c.kind==='time'?mmss(c.from)+ ' to '+ mmss(c.to):c.kind+ ' '+ c.name;
const li=el('li','',i.name+ (i.name!==c.user&&!i.name.endsWith(' ('+ c.user+ ')')?' ('+ c.user+ ')':'')+ ': '+ what+ (c.auto?' (while editing)':''));
if(i.mine){
const b=el('button','prel','Release');
b.type='button';
b.title='Let go of it: it follows whoever is in control again';
const kind={track:'tracks',region:'regions',time:'times'}[c.kind];
b.addEventListener('click',()=>ssTabs.act('session',{release:c.kind==='time'?{kind,from:c.from,to:c.to}:{kind,name:c.name}},b).catch(()=>{}));
li.append(' ',b);
}
return li;
}
let ssAwayOpen=false;
function awayFold(ul,list,p){
let d=document.getElementById('paway');
if(!d){
d=el('details','paway');
d.id='paway';
d.append(el('summary',''),el('ul','pwho'));
d.addEventListener('toggle',()=>{ssAwayOpen=d.open;});
ul.after(d);
}
d.hidden=!list.length;
d.open=ssAwayOpen;
ssTabs.text(d.querySelector('summary'),'Show who’s away ('+ list.length+ ')');
const ago=(s)=>(s==null?'a while ago':s<3600?Math.max(1,Math.round(s/ 60))+ ' min ago':s<172800?Math.round(s/ 3600)+ ' h ago':Math.round(s/ 86400)+ ' days ago');
ssTabs.rows(d.querySelector('ul'),list.map((x)=>{const h=syncOf(p,x.user);return[x.user,ssNameOf(x.user),ago(x.ago),!h?'':h.is==='all'?' · has everything':' · gets the rest when they’re back'];}),(r)=>r[0],(r)=>{
const li=el('li','dim');
li.append(el('span','name',r[1]),el('span','dim',' · last here '+ r[2]+ r[3]));
return li;
});
}
const pmenu=el('div','ssmenulist pmenu');
pmenu.setAttribute('role','menu');
pmenu.hidden=true;
document.body.append(pmenu);
let pOpen=null;
const closeP=()=>{pOpen=null;pmenu.hidden=true;pmenu.replaceChildren();};
addEventListener('click',(e)=>{if(!pmenu.hidden&&!pmenu.contains(e.target))closeP();});
addEventListener('keydown',(e)=>{if(e.key==='Escape'&&!pmenu.hidden)closeP();});
function pItem(text,fn,tip,off){
const b=el('button','',text);
b.type='button';
b.setAttribute('role','menuitem');
if(tip)b.title=tip;
b.disabled=!!off;
b.addEventListener('click',(e)=>{e.stopPropagation();fn();});
pmenu.append(b);
}
function pAsk(q,yes,fn,danger){
pOpen=null;
pmenu.replaceChildren(el('p','',q));
pItem('Cancel',closeP);
pItem(yes,()=>{closeP();fn();});
if(danger)pmenu.lastChild.className='danger';
pmenu.querySelector('button').focus();
}
const menuOf=(x)=>{const s=ssTabs.topics.session||{};return JSON.stringify([ssNameOf(x.user),x.devices,s.me,s.people,s.sel,ssShell.following().choice]);};
function menuFresh(p){
const x=pOpen&&((p&&p.people)||[]).find((y)=>y.user===pOpen.user);
if(!x||menuOf(x)===pOpen.of||pmenu.querySelector(':active'))return;
const words=pmenu.contains(document.activeElement)&&document.activeElement.textContent;
personMenu(x,pOpen.btn,pOpen.r);
const b=words&&[...pmenu.querySelectorAll('button:enabled')];
if(b)(b.find((e)=>e.textContent===words)||b[0]).focus();
}
function personMenu(x,btn,r=btn.getBoundingClientRect()){
const s=(window.ssTabs&&ssTabs.topics.session)||{};
const act=(topic,o)=>ssTabs.act(topic,o,[...document.querySelectorAll('#people li')].filter((l)=>l.dataset.avUser===x.user).map((l)=>l.querySelector('.pmenu-b'))[0]||btn).catch(()=>{});
const send=(o)=>act('session',o);
const who=ssNameOf(x.user);
pmenu.replaceChildren(el('p','dim',who));
if(x.me){
pItem('Change my name, colour…',()=>{closeP();if(window.ssProfiles)ssProfiles.edit();});
}else{
const users=(x.devices||[]).map((d)=>d.user).filter((u)=>u!==s.me);
if(!users.length)users.push(x.user);
const can=(k)=>users.filter((u)=>s.people&&s.people[u]&&s.people[u].can&&s.people[u].can[k]);
const here=!window.ssEnv||ssEnv.where!=='remote';
const key=(s.people&&s.people[users[0]]&&s.people[users[0]].key)||x.user;
let any=false;
const now=!!key&&ssShell.following().choice===key;
pItem((now?'Stop following ':'Follow ')+ who,()=>{closeP();act('play',{choice:now?'':key,computer:''});},'Their play, stop, Record and view: Play together');
if(can('handover').length){
any=true;
pItem('Hand over control…',()=>pAsk('Make '+ who+ ' in control?','Hand over',()=>send({handover:can('handover')[0]})));
}
if(can('give').length){
any=true;
const sel=s.sel||{},t=sel.tracks||[],r=sel.regions||[];
const give=(what,words)=>pAsk('Give '+ who+ ' '+ words+ ' to change? If someone else has it claimed, it moves to '+ who+ '.','Give',
()=>send({give:{user:can('give')[0],what}}));
pmenu.append(el('p','dim','Give them control of (what’s selected in REAPER):'));
pItem(t.length?(t.length===1?'Selected track: ':'Selected tracks: ')+ t.join(', '):'Selected tracks (none selected)',()=>give('tracks',t.join(', ')),null,!t.length);
pItem(r.length?'Selected region: '+ r.join(', '):'Selected region (click one in the ruler)',()=>give('regions','the region '+ r.join(', ')),null,!r.length);
pItem(sel.time?'Time selection: '+ mmss(sel.time.from)+ ' to '+ mmss(sel.time.to):'Time selection (drag across the ruler)',()=>give('time','the time selection'),null,!sel.time);
}
const adm=can('admin');
if(adm.length&&here){
any=true;
const on=s.people[adm[0]].can.admin==='admin';
pItem(on?'Make admin…':'Make member…',()=>pAsk(on?'Make '+ who+ ' an admin? They can let people in, rename the studio, remove members and give claims. Only you can close it.'
:'Make '+ who+ ' a member again? They can’t let people in, rename the studio or remove anyone any more.',on?'Make admin':'Make member',
()=>{for(const u of adm)send({admin:{user:u,on}});}));
}
if(can('owner').length&&here){
any=true;
pItem('Make owner…',()=>pAsk('Make '+ who+ ' the owner of the studio? You stay on as an admin. Only they can give it back.','Make owner',()=>send({owner:can('owner')[0]})));
}
if(can('keep').length){any=true;pItem('Keep them',()=>{closeP();for(const u of can('keep'))send({keep:u});},'Changed your mind: nothing has happened yet');}
if(can('remove').length&&here){
any=true;
pItem('Remove from the studio…',()=>pAsk('Take '+ who+ ' out of the studio? Within a few minutes every computer stops syncing with theirs. Their claims go free; what they made stays. '+
'They keep the copy they have. You have a minute to change your mind.','Remove from the studio',()=>{for(const u of can('remove'))send({remove:u});},true));
}
if(!any)pmenu.append(el('p','dim',here?'Nothing more here for you: the owner and admins manage the studio.':'Roles and removing someone: on the studio computer’s own page.'));
}
pOpen={user:x.user,btn,r,of:menuOf(x)};
pmenu.hidden=false;
pmenu.style.left=Math.max(4,Math.min(r.left,innerWidth- pmenu.offsetWidth- 8))+ 'px';
pmenu.style.top=Math.min(r.bottom+ 4,Math.max(4,innerHeight- pmenu.offsetHeight- 8))+ 'px';
}
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const field=(label,input,cls)=>{const l=mk('label','pfield'+ (cls?' '+ cls:''));l.append(input,document.createTextNode(' '+ label));return l;};
const num=(v,max)=>{const i=mk('input');i.type='number';i.min='0';i.max=String(max);i.step='1';i.value=String(v);i.inputMode='numeric';return i;};
const box=(on)=>{const i=mk('input');i.type='checkbox';i.checked=on;return i;};
const button=(text,cls)=>{const b=mk('button',cls,text);b.type='button';return b;};
const MAX=16;
const bars=(i)=>Math.max(0,Math.min(MAX,Math.floor(Number(i.value)||0)));
const page=mk('section','play');
page.setAttribute('aria-label','Play and follow');
let cards=0;
const cardHead=window.ssCardHead=(h,help)=>{
const head=mk('div','pcardh'),qb=button('?','pq'),what=mk('div','phelp'),live=mk('div');
what.id='phelp'+ (++cards);what.hidden=true;
what.append(...help.map((t)=>mk('p','',t)),live);
qb.setAttribute('aria-expanded','false');qb.setAttribute('aria-controls',what.id);qb.setAttribute('aria-label','About '+ h.textContent);
qb.addEventListener('click',()=>{what.hidden=!what.hidden;qb.setAttribute('aria-expanded',String(!what.hidden));});
head.append(h,qb);
return{head,what,live};
};
function card(cls,title,help){
const c=mk('section','hcard pcard '+ cls),{head,what,live}=cardHead(mk('h2','',title),help);
const body=mk('div','pbody'),more=mk('details','pmore'),sum=mk('summary','','More'),rest=mk('div');
more.append(sum,rest);
c.append(head,what,body,more);
c.setAttribute('aria-label',title);
page.append(c);
let was='';
return{c,body,rest,sum,setHelp:(texts)=>{const now=texts.join('\n');if(now!==was){was=now;live.replaceChildren(...texts.map((t)=>mk('p','',t)));}}};
}
const here=document.getElementById('here');
const edits=card('pwce','Who edits what',[
'Claim tracks, a region or a stretch of time in REAPER and only you change them, whoever is in control. A track someone claimed wins over a claimed time.']);
const cbtn=mk('div','pclaim'),ssaid=mk('p','pnote psaid'),hsaid=mk('p','pnote psaid');
ssaid.setAttribute('role','status');
hsaid.setAttribute('role','status');
const vo=mk('p','pnote pdue pviewonly');
vo.setAttribute('role','status');
const modeSel=mk('select'),modeL=mk('label','prow');
modeSel.setAttribute('aria-label','Who can edit');
modeL.append('Who can edit ',modeSel);
const drvLine=mk('p','pnote'),takeB=button('Take control','pgo'),takeRow=mk('div','prow');
takeRow.append(drvLine,takeB);
edits.body.append(vo,takeRow,ssaid);
edits.rest.append(modeL);
if(here){
const h3=here.querySelector('h3'),cl=document.getElementById('claims');
edits.rest.append(h3,cl,cbtn);
document.getElementById('people').after(hsaid);
}
modeSel.addEventListener('change',()=>ssSession({mode:modeSel.value},modeSel).catch(()=>{}));
const cap=(t)=>t.charAt(0).toUpperCase()+ t.slice(1);
let takeAt=0;
takeB.addEventListener('click',async()=>{
const s=ssTabs.topics.session||{},other=s.away||s.driver;
if(other&&!s.alone&&!(await ssAsk.confirm('Take control from '+ ssNameOf(other)+ '? '+ (s.take?cap(s.take)+ '.':''),{yes:'Take control',title:'Take control'})))return;
takeAt=Date.now();
ssTabs.act('session',{take:true},takeB).catch(()=>{});
});
async function takeAnyway(said){
takeAt=0;
if(await ssAsk.confirm(cap(said.text)+ '. Take control anyway? A restore point is saved first.',{yes:'Take control anyway',title:'Take control',danger:true}))
ssTabs.act('session',{take:true,anyway:true},takeB).catch(()=>{});
}
const cT=button('Claim selected tracks'),cR=button('Claim selected region'),cS=button('Claim time selection'),cA=button('Release all claims');
cT.title='The tracks you’ve selected in REAPER become yours: only you change them, whoever is in control.';
cR.title='Click a region in REAPER’s ruler, then this: what’s in it is yours.';
cS.title='Drag across REAPER’s ruler, then this: whatever starts inside it is yours (a track someone claimed still wins).';
const lockN=mk('span','dim','Admins only here: an admin can give you tracks to work on.'),relFor=mk('span');
cbtn.append(cT,cR,cS,cA,lockN,relFor);
cT.addEventListener('click',()=>ssSession({claim:'tracks'},cT).catch(()=>{}));
cR.addEventListener('click',()=>ssSession({claim:'regions'},cR).catch(()=>{}));
cS.addEventListener('click',()=>ssSession({claim:'time'},cS).catch(()=>{}));
let relAsk=0;
cA.addEventListener('click',()=>{
if(Date.now()- relAsk>4000){relAsk=Date.now();cA.textContent='Release all: sure?';setTimeout(()=>{cA.textContent='Release all claims';},4000);return;}
relAsk=0;cA.textContent='Release all claims';
ssSession({release:'all'},cA).catch(()=>{});
});
const fillSel=(sel,opts)=>{
const want=opts.map((o)=>o[0]+ '\t'+ o[1]).join('\n');
if(want!==[...sel.options].map((o)=>o.value+ '\t'+ o.textContent).join('\n'))sel.replaceChildren(...opts.map(([v,t])=>{const o=mk('option','',t);o.value=v;return o;}));
};
let lastSess=null,lastPres=null,lastFollow='';
function session(){
const s=ssTabs.topics.session,p=ssTabs.topics.presence;
const f=followed();
if(p!==lastPres||s!==lastSess||f!==lastFollow){lastPres=p;lastFollow=f;presence(p);menuFresh(p);}
if(s===lastSess)return;
lastSess=s;
const no=!s||!!s.error;
for(const e of[takeRow,modeL,cbtn])e.hidden=no;
if(no){vo.textContent='';return;}
if(document.activeElement!==modeSel){fillSel(modeSel,(s.modes||[]).map((m)=>[m.id,m.name]));modeSel.value=s.mode;}
modeSel.disabled=!s.may_set;
const m=(s.modes||[]).find((x)=>x.id===s.mode);
edits.setHelp((m&&m.tip?[m.name+ ': '+ m.tip]:[]).concat(s.may_set?[]:['The studio’s owner or an admin picks who can edit.']));
const dn=s.driver?ssNameOf(s.driver):'Nobody';
drvLine.hidden=s.viewonly==='driver'&&!s.away;
drvLine.textContent=s.alone?'Nobody else is here: you have full control. Everything you change goes to the others, and reaches them when they’re back.'
:s.driving?'You’re in control.':s.away?ssNameOf(s.away)+ ' is in control but isn’t here. Take control to carry on (they can take it back when they return).'
:dn+ ' is in control.';
takeB.hidden=!!s.driving;
ssTip(takeB,{name:'Take control',does:s.take?cap(s.take)+ '.':'You press play and record for everyone.'});
if(s.said&&s.said.take&&!s.driving&&takeAt&&Date.now()- takeAt<30000)takeAnyway(s.said);
vo.textContent=s.viewonly==='driver'?'View only: '+ (s.away?'your':dn+ ' is in control. Your')+ ' changes are put back; what you record stays on this computer.'
:s.viewonly==='admins'?'View only: admins only here. Your changes are put back; what you record stays on this computer.':'';
const sel=s.sel||{};
cT.textContent='Claim selected tracks'+ ((sel.tracks||[]).length?' ('+ sel.tracks.length+ ')':'');
for(const b of[cT,cR,cS])b.hidden=!!s.locked;
cT.disabled=!(sel.tracks||[]).length;cR.disabled=!(sel.regions||[]).length;cS.disabled=!sel.time;
cA.disabled=!(s.claims||[]).length;
lockN.hidden=!s.locked;
relFor.replaceChildren();
for(const u of s.release||[]){
const b=button('Release '+ ssNameOf(u)+ '’s claims');
b.title=u+ ' isn’t here: their claims keep those parts locked for everyone until released. They’re told when they’re back.';
b.addEventListener('click',()=>ssSession({release_for:u},b).catch(()=>{}));
relFor.append(b);
}
for(const e of[ssaid,hsaid]){e.textContent=s.said?s.said.text:'';e.classList.toggle('pok',!!(s.said&&s.said.ok));}
drawHear(s);
}
const top=mk('div','pnow'),goRow=mk('div','prow pgorow'),wait=mk('div','state loading');
const goWhy=mk('p','dim pnote pgowhy');
const waitT=mk('p'),waitLater=mk('p','later','Still nothing after 10 s? Live sync may not be running for this song.'),waitB=button('Open Health');
waitB.addEventListener('click',()=>ssTabs.go('health/checks'));
wait.append(waitT,waitLater,waitB);
wait.hidden=true;
const goB=(text,icon,cls,does)=>{const b=button('',cls);b.append(ssIcon(icon),text);ssTip(b,{name:text,does});return b;};
const playB=goB('Play','play','pgo pplay','Everyone here plays from your edit cursor, after a bar’s count-in.');
const recB=goB('Record together','record','pgo rec precord','Whoever has a track armed records from your edit cursor; the others play along.');
const stopB=goB('Stop','stop','pstop','Stops everyone here.');
for(const[b,go]of[[playB,'play'],[recB,'record'],[stopB,'stop']]){b.disabled=true;b.addEventListener('click',()=>send({go},b));}
const playing=card('pplaying','Playing together',[
'Play and Record together start everyone here from your edit cursor, after a bar’s count-in. Whoever has a track armed records; the others play along.',
'The lines under Record together: green is ready, grey can’t tell; otherwise what someone has to do first. They keep themselves up to date. Press one for all of it. Record together works either way.',
'Follow: press play, pause, stop or record in REAPER as usual, and whoever follows you does the same and sees your view. “Whoever is in control” moves on when control does, and stays set in every project.',
'Turn on Play live together on each computer. Automatic checks each connection. Arm a track to play. Talk and ordinary playback stay live.',
'When you jam, you hear each close collaborator live and the others whole bars later, on the beat. While recording, your start can wait for the others. Your take stays where you heard the song.',
'More shows each connection. Pick a way there to keep it on this computer until you choose Automatic again.']);
const followH=mk('h3','','Follow');
const pick=mk('select'),computer=mk('select'),resume=button('Resume','pgo'),unfollow=button('Stop following');
pick.setAttribute('aria-label','Follow');
computer.setAttribute('aria-label','Which of their computers');
computer.hidden=true;
resume.hidden=unfollow.hidden=true;
resume.title='You scrolled or zoomed in REAPER, so your view stopped following theirs (their play and stop still come). Resume: back to theirs.';
const behind=num(2,MAX),behindF=field('bars behind whoever plays',behind);
behindF.hidden=true;
const recAlong=box(true),recF=field('Record with them on my armed tracks (off: play along)',recAlong,'pfollow');
const state=mk('p','pnote pstate'),due=mk('p','dim pnote'),lastGo=mk('p','dim pnote'),said=mk('p','pnote psaid bad');
state.setAttribute('role','status');
said.setAttribute('role','status');
const row=mk('div','prow');
row.append(pick,computer);
const hearing=card('phearing','Hearing each other',[
'Mute, Stop hearing others and Hold to talk: the microphone button at the top of every page. With push-to-talk on, you’re heard only while you hold Hold to talk (its key: the action StudioSync - Live audio hold to talk).',
'Beside each of the others: Solo leaves only them in your ears; Talk is heard by them alone while you hold it.',
'How loud each person is for you: your monitor mix on Project > Mixer.',
'Studio mix or My mix: whether you share faders, mutes and solos with everyone, or keep your own. Both are kept when you switch.']);
const mixSwitches=[],MIXES={studio:'Studio mix',mine:'My mix'};
const mixHelp='Everything else, pan and plug-ins included, is shared on every mix.';
function drawMix(){
const own=ssTabs.ownMix(),session=ssTabs.topics.session||{};
for(const draw of mixSwitches)draw(own===true,own===null,session.hearing||{},session.viewonly);
}
const pickMix=(mix,b)=>ssSession({mix},b).catch(()=>{});
window.ssMixSwitch=(ownHelp='Your faders, mutes and solos stay with you. ')=>{
const wrap=mk('div','ssmix'),seg=mk('span','seg'),help=mk('span','dim');
const send=button('Share my mix'),choices=mk('span','ssmixchoices'),count=mk('span','dim');
const trial=button('Let everyone try it'),adopt=button('Make it the studio mix'),stop=button('Stop sharing');
seg.setAttribute('role','group');
seg.setAttribute('aria-label','Whose mix you hear');
const btns=['studio','mine','person'].map((id)=>{
const b=button(MIXES[id]||'');
b.addEventListener('click',()=>{if(b.getAttribute('aria-pressed')!=='true')pickMix(id,b);});
seg.append(b);
return b;
});
choices.append(trial,adopt);
send.classList.add('ssmixsend');
const menu=(open)=>{choices.hidden=!open;send.setAttribute('aria-expanded',String(open));};
menu(false);
send.addEventListener('click',()=>menu(choices.hidden));
trial.addEventListener('click',()=>{menu(false);pickMix('share',send);});
stop.addEventListener('click',()=>pickMix('stop',stop));
adopt.addEventListener('click',()=>{
const project=ssAsk.project();
ssAsk.confirm('Everyone on Studio mix will hear yours on the tracks you can change.',{title:'Make your mix the studio mix?',yes:'Make it the studio mix'})
.then((yes)=>{if(yes){menu(false);ssSession(Object.assign({mix:'send'},project),send).catch(()=>{});}});
});
mixSwitches.push((on,off,h,view)=>{
const name=h.person||h.follow,mine=!off&&on&&!h.person;
btns[2].hidden=!name;
btns[2].title=h.saved?name:name?name+ '’s mix':'';
ssTabs.text(btns[2],h.saved?name:name?name.split(/\s+/)[0]+ '’s mix':'');
btns.forEach((b,i)=>{b.disabled=off;b.setAttribute('aria-pressed',String(!off&&i===(h.person?2:on?1:0)));});
if(!mine)menu(false);
send.hidden=!mine||!!(h.sharing&&view);
adopt.hidden=!!view;
trial.hidden=!!h.sharing;
count.hidden=stop.hidden=!mine||!h.sharing;
ssTabs.text(count,(h.listeners||0)+ ' listening');
ssTabs.text(help,(h.solo?h.solo+ ". ":"")+ (h.person?'Listening to '+ h.person+ '. ':on?ownHelp:'Everyone shares faders, mutes and solos. ')+ mixHelp);
});
wrap.append(seg,send,choices,count,stop,help);
drawMix();
return wrap;
};
const playMix=ssMixSwitch();
addEventListener('ss-tabs',drawMix);
if(window.ssShell&&ssShell.mix){
const b=ssShell.mix;
b.setAttribute('role','switch');
b.addEventListener('click',()=>pickMix(ssTabs.topics.session?.hearing?.person?'back':b.getAttribute('aria-checked')==='true'?'studio':'mine',b));
mixSwitches.push((on,off,h)=>{
b.disabled=off;
b.setAttribute('aria-checked',String(on));
b.title=h.saved?h.person+ '. Back to '+ MIXES[h.back]:h.person?h.person+ '’s mix. Back to '+ MIXES[h.back]:MIXES[on?'mine':'studio']+ '. '+ mixHelp;
});
drawMix();
}
addEventListener('ss-state',(e)=>{
const t=e.detail?.topics||{};
if('session'in t||'presence'in t||'env'in t||'engine'in(e.detail||{}))drawMix();
});
const ideasH=mk('h3','','Live ideas'),ideas=mk('ul','pwho pideas'),ideasRow=mk('div','prow');
const keepB=button('Keep selected'),dropB=button('Dismiss all');
keepB.title='The selected placeholders in REAPER stay for good (no take replaces them). Send them to main if the studio should have them.';
ideasRow.append(keepB,dropB);
keepB.addEventListener('click',()=>ssSession({ideas:'keep'},keepB).catch(()=>{}));
dropB.addEventListener('click',()=>ssSession({ideas:'dismiss'},dropB).catch(()=>{}));
const ideasNote=mk('p','dim pnote','What reached you live, until the real takes arrive.');
const away=()=>!!(window.ssEnv&&ssEnv.where==='remote');
const la=(o)=>ssTabs.act('rtc',Object.assign({t:'la'},o)).catch(()=>{said.textContent='Couldn’t reach Live sync.';});
let holding=0;
function holdButton(text,o){
const b=button(text,'phold');
b.addEventListener('pointerdown',(e)=>{
if(b.disabled||holding)return;
e.preventDefault();
b.classList.add('pon');
const held=()=>la(Object.assign({k:'hold',how:true},o));
held();
holding=setInterval(held,200);
const up=()=>{
for(const ev of['pointerup','pointercancel','blur'])removeEventListener(ev,up);
clearInterval(holding);holding=0;b.classList.remove('pon');
la(Object.assign({k:'hold',how:'tail'},o));
};
for(const ev of['pointerup','pointercancel','blur'])addEventListener(ev,up);
});
return b;
}
const rtH=mk('h3','','How you play'),rtBox=box(false),rtF=field('Play live together',rtBox,'pfollow prt');
const rtPick=mk('p','dim pnote','Pick a way:'),rtKinds=mk('div','prow prtkinds'),rtTheir=mk('div','prow prtheir');
const theirLine=mk('span','dim'),nudge=num(0,200),nudgeF=field('ms nudge',nudge);
nudge.min='-200';
nudgeF.title='A nudge on top of the measurement, for what it can’t see (their interface’s own latency, say).';
rtTheir.append(theirLine,nudgeF);
rtBox.addEventListener('change',()=>send({rt:rtBox.checked}));
nudge.addEventListener('change',()=>send({nudge:Math.round(Number(nudge.value)||0)}));
const noAudio=mk('p','dim pnote pnoaudio','To hear each other, the studio’s owner or an admin turns on its live audio (Settings > Studio).');
noAudio.hidden=true;
const laLine=mk('p','pnote plaline'),micRow=mk('div','prow pmic'),micNote=mk('p','dim pnote');
const othH=mk('h3','pgroup','Others'),others=mk('ul','pwho pothers');
const joinB=button('Leave live audio','pjoin');
const pttBox=box(false),pttF=field('Push-to-talk',pttBox),mic=mk('select'),micFix=button('','pmicfix');
const cantB=button('Can’t hear?','quiet pcant');
ssTip(cantB,{name:'Check my connection',does:'Opens Health, looks at each step between you, and says what’s wrong.'});
cantB.addEventListener('click',()=>{
const ok=ssTabs.go('health/checks'),k=ok&&document.querySelector('.hhear');
if(k){k.querySelector('.hcardopen').click();k.scrollIntoView({block:'nearest'});}
if(!ok)ssTip.say(cantB,'Health’s checks are on the computer running StudioSync.');});
hearing.c.querySelector('.pcardh h2').after(cantB);
pttF.title='Only heard while you hold Hold to talk or its key. Kept on this computer.';
mic.setAttribute('aria-label','Talk mic');
micRow.append(mk('span','dim','Talk mic'),mic,micFix);
let laNow={};
joinB.addEventListener('click',()=>la({k:'join',on:!!laNow.left}));
pttBox.addEventListener('change',()=>la({k:'ptt',on:pttBox.checked}));
const setMic=(v)=>ssTabs.act('settings',{set:{id:'talk_input',value:v}}).catch(()=>{said.textContent='Couldn’t reach Live sync.';});
mic.addEventListener('change',()=>setMic(Number(mic.value)));
micFix.addEventListener('click',()=>setMic(Number(micFix.dataset.v)));
const rtLine=mk('p','dim pnote prtline'),rtMs=mk('ul','dim pnote prtms');
const barsText=(n)=>n===1?'one bar':n+ ' bars';
const namesOf=(rows)=>{
const names=rows.map((p)=>p.me?'you':ssNameOf(p.user));
return names.length<2?names[0]:names.slice(0,-1).join(', ')+ ' and '+ names.at(-1);
};
function timing(r){
const people=r.people||[],me=people.find((p)=>p.me);
const peers=people.filter((p)=>!p.me),others=peers.filter((p)=>p.group);
const playing=r.playing&&!r.record;
const delay=(p)=>p.bars?barsText(p.bars):'a little';
function how(p){
if(p.manual)return'chose their own timing';
if(playing)return p.jam?barsText(p.jam)+ ' later, on the beat':'live';
if(!p.group||!me)return p.playback?'hear on playback':'live';
if(p.waiting)return'waiting for the take';
if(r.fallback)return'live, same start';
const when=p.bars?barsText(p.bars)+ ' behind':p.behind?p.behind+ ' ms behind':'starts first';
if(p.playback)return when+ ' · hear on playback';
if(p.copy)return when+ ' · hear on the beat';
return p.group===me.group?'plays live with you':when+ ' · live';
}
rtMs.hidden=!peers.length;
rtMs.replaceChildren(...peers.map((p)=>mk('li','',ssNameOf(p.user)+ ' · '+
(p.ms==null?'measuring':'about '+ p.ms+ ' ms')+ ' · '+ how(p))));
rtLine.hidden=!r.on;
if(!r.on)return'';
if(r.kind==='their')return'Picked by you · Their time lines up your backing with whoever is playing.';
if(r.kind==='intime')return'Picked by you · In time lets you follow the recording on the beat.';
const auto=(playing||r.record?'':'When you record: ')+ 'Automatic, based on connection: ';
if(playing){
const jam=others.filter((p)=>p.jam),live=others.filter((p)=>!p.jam);
if(!jam.length)return auto+ 'you hear everyone live.';
return auto+ 'you hear '+ (live.length?namesOf(live)+ ' live and ':'')+
jam.map((p)=>ssNameOf(p.user)+ ' '+ barsText(p.jam)+ ' later').join(', ')+ ', on the beat.';
}
if(r.fallback)return auto+ 'everyone starts together live because an armed track can’t stream.';
const playback=others.filter((p)=>p.playback);
if(!me&&playback.length)return auto+ 'you’ll hear '+ namesOf(playback)+ ' on playback.';
if(!me||!others.length)return auto+ 'sound stays live until you play together.';
const first=people.filter((p)=>p.group===1);
const later=playback.filter((p)=>p.group>1),waiting=others.filter((p)=>p.waiting);
let line=first.length>1?namesOf(first)+ ' play at the same time.':'you play first.';
if(me.group>1)line='you play '+ delay(me)+ ' behind'+ (first.length?' '+ namesOf(first):'')+ '.';
if(later.length){
line+=' '+ later.map((p)=>ssNameOf(p.user)+ ' is '+ delay(p)+ ' behind.').join(' ');
}
if(playback.length)line+=' You’ll hear '+ namesOf(playback)+ ' on playback.';
if(waiting.length)line+=' Waiting for '+ namesOf(waiting)+ ' to come through.';
return auto+ line;
}
goRow.append(playB,recB,stopB);
const ready=mk('div','pready'),opened=new Set();
let readyWas='';
function drawReady(rows){
const now=JSON.stringify(rows||[]);
if(now===readyWas)return;
readyWas=now;
const f=document.activeElement,on=f&&ready.contains(f)?f.parentNode.dataset.user:null;
ready.replaceChildren(...(rows||[]).map((r)=>{
const d=mk('details',!r.ok?'pno':r.unsure?'punsure':'pok'),sum=mk('summary'),ul=mk('ul');
const todo=r.facts.filter((x)=>x.todo).map((x)=>x.todo).join('; ');
const name=r.me?'You':ssNameOf(r.user),note=r.facts.filter((x)=>x.note).map((x)=>', '+ x.note).join('');
const says=todo?name+ ' '+ todo+ (r.unsure?'. Can’t tell the rest: their StudioSync is older':'')
:r.unsure?name+ ': can’t tell if they’re ready. Their StudioSync is older: ask them to update it'
:name+ (r.me?' are ready':' is ready')+ note;
sum.append(mk('span','pdot'),mk('span','',says));
ul.append(...r.facts.map((x)=>mk('li',x.ok===false?'pdue':x.ok?'':'dim',x.text)));
d.dataset.user=r.user;
d.open=opened.has(r.user);
d.addEventListener('toggle',()=>{if(d.isConnected)opened[d.open?'add':'delete'](r.user);});
d.append(sum,ul);
return d;
}));
if(on)for(const d of ready.children)if(d.dataset.user===on)d.firstChild.focus();
}
top.append(ready,goRow,goWhy,due,said,wait);
page.prepend(top);
page.classList.add('pwait');
const shared=mk('p','dim pnote','With this on, play, stop, seek and record in REAPER move everyone’s transport.');
playing.body.append(rtF,shared,rtLine,state,resume,unfollow);
playing.rest.append(rtH,rtPick,rtKinds,rtTheir,rtMs,followH,row,behindF,recF,lastGo,ideasH,ideasNote,ideas,ideasRow);
hearing.body.append(noAudio,laLine,othH,others);
hearing.rest.append(pttF,micRow,micNote,joinB,playMix);
function drawHow(s){
const off=away();
const r=s.rtm||{};
shared.hidden=!r.on;
ssTabs.text(rtLine,timing(r));
rtBox.checked=!!r.on;
const recording=r.record&&(r.people||[]).some((p)=>p.me);
rtBox.disabled=off||recording||!r.kinds;
rtPick.hidden=!r.choosing;
rtKinds.replaceChildren();
rtKinds.hidden=!(r.on||r.choosing);
for(const k of r.kinds||[]){
const i=mk('input');i.type='radio';i.name='prtkind';i.value=k.id;i.checked=r.kind===k.id;i.disabled=off||recording||!!k.off;
i.addEventListener('change',()=>{if(i.checked)send({rt_kind:k.id});});
const f=field(k.label,i);
f.title=k.tip||'';
rtKinds.append(f);
}
playing.setHelp((r.kinds||[]).filter((k)=>k.tip).map((k)=>k.label+ ': '+ k.tip));
rtTheir.hidden=!r.their;
if(r.their){
theirLine.textContent=r.their.line||'';
nudge.min=String(-(r.their.max||200));nudge.max=String(r.their.max||200);
if(document.activeElement!==nudge)nudge.value=String(r.their.nudge||0);
nudge.disabled=off;
}
const a=s.la;
laNow=a||{};
const live=!!a&&!a.left;
laLine.hidden=!a;
for(const e of[othH,others,pttF])e.hidden=!live;
joinB.hidden=!a;
if(a&&a.left&&joinB.parentNode!==laLine.parentNode)laLine.after(joinB);
else if(live&&joinB.parentNode===laLine.parentNode)micNote.after(joinB);
micRow.hidden=micNote.hidden=!live||!s.mic;
drawOthers(a,off);
if(a){
laLine.textContent=off?'Live audio is this computer’s own: change it on the computer itself.'
:a.left?'You left live audio on this computer: nobody hears you, and you hear nobody.'
:a.talkback?'Talking to '+ a.talkback+ ' only.':a.talking?'Talking.'
:a.deaf?'Not hearing others: you hear nobody, and they don’t hear you.':a.mute?'Muted: the others don’t hear you.'
:a.ptt?'Push-to-talk: heard only while you hold Hold to talk.':'Mic live: the others here hear your input.';
joinB.textContent=a.left?'Join live audio':'Leave live audio';
joinB.className=a.left?'pjoin primary':'pjoin';
joinB.title=a.left?'Back into the studio’s live audio: you hear and are heard as before.':'Stop live audio on this computer until you join again (or restart REAPER).';
joinB.disabled=off;
pttBox.checked=!!a.ptt;
pttBox.disabled=off||(!a.gate&&!a.ptt);
}
if(s.mic&&!micRow.hidden){
if(document.activeElement!==mic){fill(mic,(s.mic.choices||[]).map((c)=>[String(c[0]),c[1]]));mic.value=String(s.mic.value);}
mic.disabled=off||!(s.mic.choices||[]).length;
micNote.textContent=s.mic.note||'';
micFix.hidden=!s.mic.fix||off;
if(s.mic.fix){micFix.textContent=s.mic.fix.label;micFix.dataset.v=String(s.mic.fix.value);}
}
if(s.said&&s.said.n!==lastSaid){lastSaid=s.said.n;said.textContent=s.said.bad?s.said.text:'';}
}
let lastSaid=null;
let othersWas='';
function drawOthers(a,off){
const peers=a&&!a.left?a.peers||[]:[];
const now=JSON.stringify([peers,a&&a.solo,a&&a.gate,off]);
if(now===othersWas)return;
othersWas=now;
const items=peers.map((n)=>[n,a.solo===n,!!a.gate,off]);
if(!peers.length&&a&&!a.left)items.push(['']);
ssTabs.rows(others,items,(i)=>i[0],([n,soloed,gate,off])=>{
if(!n)return mk('li','dim','Nobody else’s live audio has reached you yet.');
const li=mk('li');
li.dataset.user=n;
li.append(mk('span','name',ssNameOf(n)));
const solo=button(soloed?'Soloed':'Solo','psolo');
solo.setAttribute('aria-pressed',String(soloed));
ssTip(solo,soloed?{name:'Soloed',does:'You hear only '+ ssNameOf(n)+ '. Press to hear everyone again.'}
:{name:'Solo '+ ssNameOf(n),does:'Only them in your ears, only for you; the others still hear everyone.'});
solo.disabled=off;
solo.addEventListener('click',()=>la({k:'solo',name:soloed?false:n}));
const talk=holdButton('Talk',{kind:'talkback',name:n});
ssTip(talk,{name:'Talk to '+ ssNameOf(n),does:'Hold to talk to them only; the others don’t hear it.'});
talk.disabled=off||!gate;
li.append(solo,talk);
return li;
});
}
function drawHear(s){
const list=s.ideas||[];
ssTabs.text(playing.sum,'More'+ (list.length?' (live ideas: '+ list.reduce((n,i)=>n+ i.n,0)+ ')':''));
ideasH.hidden=ideasNote.hidden=ideas.hidden=ideasRow.hidden=!list.length;
ssTabs.rows(ideas,list.map((i)=>[i.who,i.n]),(i)=>i[0],([who,n])=>{
const li=mk('li','',ssNameOf(who)+ ': '+ n+ ' ');
const b=button('Dismiss');
b.addEventListener('click',()=>ssSession({ideas:'dismiss',who},b).catch(()=>{}));
li.append(b);
return li;
});
}
let shown=false;
const want=()=>{if(shown&&!document.hidden)ssTabs.act('play',{want:true}).catch(()=>{});};
setInterval(want,10000);
document.addEventListener('visibilitychange',want);
ssTabs.add('play','Play',page,(on)=>{shown=on;if(on){want();draw();}});
addEventListener('ss-state',session);
addEventListener('ss-tabs',session);
addEventListener('ss-profiles',()=>{lastPres=lastSess=null;session();});
session();
const send=(o,el)=>ssTabs.act('play',o,el).then(()=>{said.textContent='';}).catch(()=>{if(!el)said.textContent='Couldn’t reach Live sync.';});
pick.addEventListener('change',()=>send({choice:pick.value,computer:'',bars:bars(behind)}));
computer.addEventListener('change',()=>send({choice:pick.value,computer:computer.value}));
behind.addEventListener('change',()=>{behind.value=String(bars(behind));if(pick.value==='*')send({choice:'*',bars:bars(behind)});});
recAlong.addEventListener('change',()=>send({norec:!recAlong.checked}));
resume.addEventListener('click',()=>send({resume:true}));
unfollow.addEventListener('click',()=>send({choice:'',computer:''}));
const same=(sel,opts)=>opts.map((o)=>o[0]+ '\t'+ o[1]).join('\n')===[...sel.options].map((o)=>o.value+ '\t'+ o.textContent).join('\n');
function fill(sel,opts){
if(!same(sel,opts))sel.replaceChildren(...opts.map(([v,t])=>{const o=mk('option','',t);o.value=v;return o;}));
}
let lastS=null,dueAt=0,tick=0;
function countdown(){
const left=(dueAt- performance.now())/ 1000;
due.textContent=left>0?'Starting in '+ left.toFixed(1)+ ' s…':'';
due.classList.toggle('pdue',left>0);
if(left<=0&&tick){clearInterval(tick);tick=0;}
}
function draw(){
if(!shown)return;
const s=ssTabs.topics.play;
page.classList.toggle('pwait',!s);
const down=ssTabs.engine()===false;
wait.hidden=!down&&!!s;
const wc='state '+ (down?'offline':'loading');if(wait.className!==wc)wait.className=wc;
ssTabs.text(waitT,down?'Live sync isn’t running for this song, so nothing here can play. Health says why.':'Asking Live sync…');
waitLater.hidden=down;
const f=ssShell.following();
resume.hidden=f.state!=='paused';
unfollow.hidden=!f.stop;
ssTabs.text(state,f.line||'');
state.classList.toggle('pdue',f.state==='waiting');
if(s===lastS)return;
lastS=s;
if(!s)return;
drawHow(s);
drawReady(s.ready);
playB.disabled=recB.disabled=stopB.disabled=!s.may;
goWhy.textContent=s.may||!s.why?'':'Play and Record: '+ s.why+ '.';
noAudio.hidden=!!s.liveaudio;
const list=s.people||[];
const opts=[['','Nobody'],['*','Everyone (whoever plays)'],['@driver','Whoever is in control']].concat(list.map((x)=>[x.key,x.label||x.key]));
const c=s.choice||'';
if(c&&!opts.some((o)=>o[0]===c))opts.push([c,c+ ' (not here now)']);
if(document.activeElement!==pick){fill(pick,opts);pick.value=c;}
const person=list.find((x)=>x.key===c);
computer.hidden=!(person&&person.users.length>1);
if(!computer.hidden&&document.activeElement!==computer){
fill(computer,[['','Their active computer'+ (person.active?' ('+ person.active+ ')':'')]].concat(person.users.map((u)=>[u,u])));
computer.value=s.pinned&&person.users.includes(s.pinned)?s.pinned:'';
}
behindF.hidden=c!=='*'||!!s.rtm?.on;
if(document.activeElement!==behind&&s.bars!=null)behind.value=String(s.bars);
recAlong.checked=!s.norec;
dueAt=s.due?performance.now()+ s.due*1000:0;
countdown();
if(s.due&&!tick)tick=setInterval(countdown,100);
lastGo.textContent=s.last?'Last: '+ s.last:'';
}
addEventListener('ss-state',draw);
addEventListener('ss-tabs',draw);
addEventListener('ss-profiles',()=>{lastS=null;draw();});
})();
