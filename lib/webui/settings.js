'use strict';
(()=>{
const root=document.documentElement;
const store=(k,v)=>{try{if(v==null)localStorage.removeItem(k);else localStorage.setItem(k,v);}catch(e){}};
const stored=(k)=>{try{return localStorage.getItem(k);}catch(e){return null;}};
const zoom=(v)=>{root.style.zoom=v&&v!=='100'?String(Number(v)/ 100):'';};
zoom(stored('ss-text'));
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const button=(text,cls)=>{const b=mk('button',cls,text);b.type='button';return b;};
const remote=()=>!!(window.ssEnv&&window.ssEnv.where==='remote');
const computer=()=>{const e=ssTabs.topics.env;return(e&&e.computer)||'that computer';};
const act=(o,el)=>ssTabs.act('settings',o,el).catch(()=>{});
const SECS=[['you','You'],['computer','This computer'],['studio','Studio'],['devices','Devices'],['advanced','Advanced']];
const pages={},shown={};
for(const[name,label]of SECS){
const p=mk('section','sspage settings ssset-'+ name);
p.setAttribute('aria-label',label);
pages[name]=p;
ssTabs.sub('settings',name,label,p,(on)=>{shown[name]=on;if(on){want();last=null;draw();}});
}
const any=()=>Object.values(shown).some(Boolean);
let wantAt=0;
function want(){if(Date.now()- wantAt>9000){wantAt=Date.now();act({want:true});}}
setInterval(()=>{if(any())want();},10000);
const askFor=(r,value)=>{
const a=(r.asks||[]).find((x)=>x[0]===value);
return a?a[1]:value===true?r.confirm_on||null:value===false?r.confirm_off||null:null;
};
async function send(r,value,el){
const ask=askFor(r,value);
const project=ask&&r.sec==='studio'?ssAsk.project():{};
if(ask&&!(await ssAsk.confirm(ask,{yes:(value===true?'Turn it on':value===false?'Turn it off':'Change it')+ (r.sec==='studio'?' for everyone':''),danger:r.sec==='studio'})))return false;
act({set:{id:r.id,value,sure:ask?true:undefined},...project},el);
return true;
}
function drawRow(r){
const li=mk('div','prow ssrow');
li.dataset.id=r.id;
const off=remote()||!r.may||!!r.error;
const why=remote()?'Only on '+ computer()+ '’s own screen.':!r.may?(r.why?r.why.charAt(0).toUpperCase()+ r.why.slice(1)+ '.':r.id==='hub_song'?'Only whoever shared the project, its hub, the owner or an admin hands it on.':
'Only the studio’s owner'+ (r.id==='public_links'||r.id==='drive_make_now'?'':' or an admin')+ ' changes this.'):'';
let ctl;
if(r.kind==='note'){
ctl=mk('p','ssnoterow',r.label);
}else if(r.kind==='buttons'){
ctl=mk('ul','ssbuttons');
for(const c of r.choices||[]){
const it=mk('li','prow');
const b=button(r.label,'ssbtn');
b.disabled=off;
b.addEventListener('click',()=>send(r,c[0],b));
it.append(mk('span','',c[1]),b);
ctl.append(it);
}
}else if(r.kind==='secret'){
const t=mk('input');
t.type='password';
t.autocomplete='off';
t.setAttribute('aria-label',r.label);
t.style.minWidth='16em';
t.disabled=off;
const save=button('Save','sssave');
save.disabled=off;
save.addEventListener('click',()=>{if(t.value.trim()){send(r,t.value.trim(),save);t.value='';}});
ctl=mk('label','pfield');
ctl.append(document.createTextNode(r.label+ ' '),t,save);
if(r.value)li.append(mk('span','dim sshas','One is saved for this network.'));
}else if(r.kind==='bool'){
const box=mk('input');
box.type='checkbox';
box.checked=!!r.value;
box.addEventListener('change',()=>send(r,box.checked,box).then((ok)=>{if(!ok)box.checked=!box.checked;}));
ctl=mk('label','pfield');
ctl.append(box,document.createTextNode(' '+ r.label));
box.disabled=off;
}else if(r.kind==='choice'){
const sel=mk('select');
(r.choices||[]).forEach((c,i)=>{const o=mk('option','',c[1]);o.value=String(i);if(c[0]===r.value)o.selected=true;sel.append(o);});
const was=sel.value;
sel.addEventListener('change',()=>{const c=(r.choices||[])[Number(sel.value)];if(c)send(r,c[0],sel).then((ok)=>{if(!ok)sel.value=was;});});
sel.disabled=off;
sel.setAttribute('aria-label',r.label);
ctl=mk('label','pfield');
ctl.append(document.createTextNode(r.label+ ' '),sel);
}else if(r.kind==='number'){
const n=mk('input');
n.type='number';
if(r.lo!=null)n.min=r.lo;
if(r.hi!=null)n.max=r.hi;
n.value=r.value!=null?r.value:'';
n.disabled=off;
n.addEventListener('change',()=>{if(n.value!=='')send(r,Number(n.value),n);});
ctl=mk('label','pfield');
ctl.append(document.createTextNode(r.label+ ' '),n);
}else if(r.kind==='text'){
const t=mk('input');
t.type=r.input==='path'||r.input==='text'?'text':'url';
t.value=r.value||'';
t.placeholder=r.input==='path'?'the file’s full path':r.input==='text'?'':'https://…';
t.setAttribute('aria-label',r.label);
t.style.minWidth='16em';
t.disabled=off;
const save=button('Save','sssave');
save.disabled=off;
save.addEventListener('click',()=>send(r,t.value.trim(),save));
ctl=mk('label','pfield');
ctl.append(document.createTextNode(r.label+ ' '),t,save);
}else{
ctl=button(r.label);
ctl.disabled=off;
ctl.addEventListener('click',()=>{
if(!r.ask)return send(r,true,ctl);
const project=r.sec==='studio'?ssAsk.project():{};
ssAsk.confirm(r.ask,{yes:'Limit guests',no:'Don’t limit',title:r.label}).then((value)=>act({set:{id:r.id,value},...project},ctl));
});
}
if(why)ctl.title=why;
li.append(ctl);
if(r.link){
const a=mk('a','sslink',r.link.label);
a.href=r.link.url;a.target='_blank';a.rel='noopener noreferrer';
li.append(a);
}
if(r.copy){
const c=button('Copy','sscopy');
c.addEventListener('click',()=>{const t=mk('textarea');t.value=r.copy;document.body.append(t);t.select();try{document.execCommand('copy');}catch(e){}t.remove();c.textContent='Copied';});
li.append(c);
}
if(r.help)li.append(mk('span','dim',r.help));
if(why&&r.why&&!remote())li.append(mk('span','dim',why));
if(r.error)li.append(mk('span','dim','('+ r.error+ ')'));
if(r.note)li.append(mk('p','pnote ssnote',r.note));
if(r.fix){
const f=button(r.fix.label,'ssfix');
f.disabled=off;
f.addEventListener('click',()=>send(r,r.fix.value,f));
li.append(f);
}
return li;
}
function drawSec(p,m,sec){
const cards=mk('div','sscards'),by=new Map();
for(const r of(m.rows||[]).filter((x)=>x.sec===sec)){
let c=by.get(r.grp);
if(!c){c=mk('section','card sscard');if(r.grp)c.append(mk('h3','',r.grp));by.set(r.grp,c);}
c.append(drawRow(r));
}
const song=by.get('Song settings');
if(song){song.classList.add('sssong');by.delete('Song settings');cards.append(song);}
cards.append(...by.values());
p.append(cards);
}
function you(p){
const e=ssTabs.topics.env||{},m=ssTabs.topics.settings||{};
p.append(mk('h2','','You'));
const user=e.user||m.user,who=user&&window.ssProfiles?ssProfiles.name(user):user;
if(who)p.append(mk('p','','You’re '+ who+ (e.computer&&e.computer!==who?' on '+ e.computer:'')+ '.'));
if(window.ssProfiles&&ssProfiles.edit){
const b=button('Your picture, name and colour','pgo ssprofile');
b.addEventListener('click',()=>ssProfiles.edit());
p.append(b);
}
if(!remote())drawSec(p,m,'you');
p.append(mk('h3','','Look on this device'));
const theme=mk('select'),size=mk('select');
for(const[v,l]of[['','As the system'],['light','Light'],['dark','Dark']]){const o=mk('option','',l);o.value=v;theme.append(o);}
theme.value=root.dataset.theme||'';
theme.className='sstheme';
theme.addEventListener('change',()=>{if(theme.value)root.dataset.theme=theme.value;else delete root.dataset.theme;store('ss-theme',theme.value||null);});
for(const v of['80','90','100','110','125','140','160']){const o=mk('option','',v+ '%');o.value=v;size.append(o);}
size.value=stored('ss-text')||'100';
size.className='sstext';
size.addEventListener('change',()=>{store('ss-text',size.value==='100'?null:size.value);zoom(size.value);});
const l1=mk('label','pfield'),l2=mk('label','pfield');
l1.append(document.createTextNode('Theme '),theme);
l2.append(document.createTextNode('Text size '),size);
const row=mk('div','prow');
row.append(l1,l2);
p.append(row,mk('p','dim','Only in this browser or window: each device keeps its own.'));
}
const STATE={this:'this computer',yours:'yours: shows as you',waiting:'waiting for it to say the same',asks:'says it’s yours',other:''};
let phoneCode='';
function devices(p,m){
p.append(mk('h2','','Devices'));
drawSec(p,m,'devices');
p.append(mk('h3','','Open on your phone'));
if(m.tailnet)p.append(mk('p','dim','This computer on Tailscale: '+ m.tailnet));
const row=mk('div','prow');
const ask=button('Show the phone link','ssphone');
ask.disabled=remote();
ask.addEventListener('click',async()=>{phoneCode=(await phonelink.link('/')).slice(1);act({phone:true},ask);});
row.append(ask);
const links=remote()?[]:[m.phone,m.phone_lan].filter(Boolean).map((u)=>(u.includes('?t=')?u:u+ phoneCode));
for(const[i,link]of links.entries()){
if(links.length>1)row.append(mk('span','dim',i?'On this Wi‑Fi:':'With Tailscale:'));
const a=mk('code','ssphonelink',link);
const c=button('Copy','ssphonecopy');
c.addEventListener('click',()=>{const t=mk('textarea');t.value=link;document.body.append(t);t.select();try{document.execCommand('copy');}catch(e){}t.remove();c.textContent='Copied';});
row.append(a,c);
}
if(m.phone_why)row.append(mk('span','dim','No link: '+ m.phone_why+ '.'));
p.append(row,ssGetTs('The phone link needs'),mk('p','dim','Open it on a phone signed in to the studio’s Tailscale within 15 minutes. It signs that phone in as you: send it only to yourself.'));
if((m.phones||[]).length){
const ph=mk('ul','ssphones');
for(const x of m.phones){
const li=mk('li','prow'),b=button('Sign out','ssunphone');
const name=x.what||'Another device',since='signed in since '+ new Date(x.at*1000).toLocaleDateString(undefined,{day:'numeric',month:'short'});
b.disabled=remote();
b.setAttribute('aria-label','Sign out '+ name+ ', '+ since);
b.addEventListener('click',()=>act({unphone:x.id},b));
li.append(mk('span','',name),mk('span','dim',since),b);
ph.append(li);
}
p.append(ph);
}
p.append(mk('h3','','Your computers'));
const ul=mk('ul','sscomputers');
for(const c of m.computers||[]){
const li=mk('li','prow');
li.append(mk('span','',c.user),mk('span','dim',STATE[c.state]||''));
if(c.state!=='this'){
const mine=c.state==='yours'||c.state==='waiting';
const b=button(mine?'Not mine':'Mine too','ssmine');
b.disabled=remote();
b.addEventListener('click',()=>act({computer:{user:c.user,on:!mine}},b));
li.append(b);
}
ul.append(li);
}
if(!ul.children.length)ul.append(mk('li','dim','Only this computer in the studio so far.'));
p.append(ul);
if(ul.querySelector('.ssmine'))p.append(mk('p','dim','Press Mine too here and on your other computer: once both say so, the studio shows them as one person.'));
else if(ul.querySelector('.prow'))p.append(mk('p','dim','Your other computers show here once they’re in the studio.'));
}
const TITLES={computer:'This computer',studio:'Studio',advanced:'Advanced'};
let last=null,lastEnv=null;
function draw(){
const m=ssTabs.topics.settings;
if(!any()||(m===last&&ssTabs.topics.env===lastEnv))return;
const a=document.activeElement;
const answered=a&&a.tagName==='SELECT'&&m&&m.said&&JSON.stringify(m.said)!==JSON.stringify(last&&last.said);
if(a&&a.closest&&a.closest('section.settings')&&/^(INPUT|SELECT)$/.test(a.tagName)&&a.type!=='checkbox'&&!answered)return;
const back=answered&&a.closest('.ssrow')&&a.closest('.ssrow').dataset.id;
last=m;
lastEnv=ssTabs.topics.env;
for(const[name]of SECS){
const p=pages[name];
if(!shown[name])continue;
p.replaceChildren();
if(name==='you'){you(p);continue;}
if(!m){
const off=ssTabs.engine()===false;
const box=mk('div','state '+ (off?'offline':'loading'));
box.setAttribute('role','status');
box.append(mk('p','',off?'Live sync isn’t running here, so these settings can’t be read yet.':'Asking Live sync for the settings…'));
if(!off)box.append(mk('p','later','Still nothing: Live sync answers while a studio project is open in REAPER on '+ computer()+ '.'));
const again=button('Try again');
again.addEventListener('click',()=>{wantAt=0;act({want:true},again);});
box.append(again);
p.append(mk('h2','',TITLES[name]||'Devices'),box);
continue;
}
if(m.said){const s=mk('p','pnote psaid'+ (m.said.bad?' bad':''),m.said.text);s.setAttribute('role','status');p.append(s);}
if(name==='devices'){devices(p,m);continue;}
p.append(mk('h2','',TITLES[name]));
if(name==='studio')p.append(mk('p','dim','For everyone in '+ (m.studio||'the studio')+ '. Only the owner and admins change these'+
(m.role?' (you’re '+ (m.role==='open'?'in a studio from before owners':'the '+ m.role)+ ')':'')+ '; never from a phone.'));
if(remote())p.append(mk('p','dim','Read only here: change these on '+ computer()+ '’s own screen.'));
drawSec(p,m,name);
}
const sel=back&&[...document.querySelectorAll('section.settings .ssrow')].find((x)=>x.dataset.id===back&&x.getClientRects().length);
if(sel&&sel.querySelector('select'))sel.querySelector('select').focus();
}
addEventListener('ss-state',draw);
addEventListener('ss-tabs',draw);
addEventListener('ss-profiles',()=>{last=null;draw();});
document.addEventListener('focusout',()=>setTimeout(draw,0));
})();
