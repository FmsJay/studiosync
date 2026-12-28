'use strict';
(()=>{
const E=window.ssEnv||{where:'local',reaper:true,phone:false,pop:null,send(){}};
const L=window.ssLabels||{tab:(r)=>r,LABELS:{}};
const $=(id)=>document.getElementById(id);
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const T={};
let engine=null,known=false;
function take(s,seed){
if(!s)return;
if('engine'in s&&!(seed&&known))engine=!!s.engine;
known=true;
const t=s.topics||{};
for(const k in t)if(!(seed&&k in T))T[k]=t[k];
}
addEventListener('ss-state',(e)=>{take(e.detail,false);refresh();chatBadge();});
const loaded=document.readyState==='complete'?Promise.resolve():new Promise((r)=>addEventListener('DOMContentLoaded',r,{once:true}));
fetch('api/state').then((r)=>r.json()).then((s)=>{take(s,true);refresh();return loaded;}).then(()=>dispatchEvent(new CustomEvent('ss-tabs'))).catch(()=>{});
const ALL=['reaper','local','remote'],HERE=['reaper','local'];
const TABS=[
['studio',[],['overview','setlist']],
['session',['project'],['here','play','takes','rooms']],
['project',[],(E.phone?['arrange','mixer']:['mixer','arrange']).concat('sheet','beat','ai')],
['chat',['studio'],['chat']],
['history',['project'],['changes','versions','playback','mixes']],
['plugins',['project'],['project','try']],
['health',[],['checks','log','updates']],
['settings',[],['you','computer','studio','devices','advanced']],
];
const SUBNEED={'project/arrange':['project'],'project/mixer':['project'],'project/sheet':['project'],'project/beat':['project'],'project/ai':['ai']};
const ENVS={'health/log':HERE,'health/updates':HERE,'settings/computer':HERE,
'settings/studio':HERE,'settings/devices':HERE,'settings/advanced':HERE};
const LEGACY={play:'session/play',mixer:'project/mixer',sheet:'project/sheet',beat:'project/beat',history:'history/playback',
tryfx:'plugins/try',health:'health/checks',ai:'project/ai'};
const POP=new Set(['chat/chat','project/beat','project/sheet','project/mixer','plugins/try']);
POP.add('plugins/project');
POP.add('project/arrange');
const COMING={};
const NEEDS={project:(c)=>c.project,studio:(c)=>c.studio,ai:(c)=>c.ai,reaper:()=>E.reaper};
function ctx(){
if(!known)return{project:true,studio:true,ai:true};
const e=T.env,p=T.presence;
const project=!!((e&&e.front&&e.front.project)||(p&&p.song));
return{project,studio:project||!!(e&&e.studio),ai:!!(e?e.ai:T.ai&&T.ai.on)};
}
const needOk=(need,c)=>need.every((n)=>(NEEDS[n]?NEEDS[n](c):!!c[n]));
const subOk=(s,c)=>s.envs.includes(E.where)&&needOk(s.need,c);
const tabOk=(t,c)=>t.envs.includes(E.where)&&needOk(t.need,c)&&t.subs.some((s)=>subOk(s,c));
let nav=$('sstabs');
if(!nav){nav=mk('nav','tabs sstabs');nav.setAttribute('aria-label','Pages');const hd=document.querySelector('header');if(hd)hd.after(nav);else document.body.prepend(nav);}
const pages=$('sspages')||document.body;
const more=mk('button','tab ssmore');
const moreLabel=(w)=>{if(more.dataset.label!==w){more.dataset.label=w;more.replaceChildren(w+ ' ',window.ssIcon?ssIcon('chevron'):'▾');}};
moreLabel('More');
more.type='button';
more.hidden=true;
more.setAttribute('aria-haspopup','menu');
nav.append(more);
const menu=mk('div','ssmenulist');
menu.setAttribute('role','menu');
menu.hidden=true;
document.body.append(menu);
const tabs=new Map();
let cur='',wanted='',started=false;
function newTab(name,o){
const t={name,need:o.need||[],envs:o.envs||ALL,order:o.order!=null?o.order:100+ tabs.size,subs:[],cur:null,
label:L.LABELS[name]||o.label||name};
t.btn=mk('button','tab',t.label);
t.btn.type='button';
t.btn.dataset.tab=name;
t.btn.setAttribute('aria-pressed','false');
t.btn.addEventListener('click',()=>go(name,true));
t.el=mk('div','sstab');
t.el.setAttribute('role','region');
t.el.dataset.tab=name;
t.el.setAttribute('aria-label',t.label);
t.el.hidden=true;
t.bar=mk('div','sssubs seg');
t.bar.setAttribute('role','toolbar');
t.bar.setAttribute('aria-label',t.label);
t.el.append(t.bar);
tabs.set(name,t);
for(const x of[...tabs.values()].sort((a,z)=>a.order- z.order)){nav.insertBefore(x.btn,more);pages.append(x.el);}
return t;
}
TABS.forEach(([name,need],i)=>newTab(name,{need,order:i}));
function sub(tab,name,label,page,onShow,o){
o=o||{};
const t=tabs.get(tab)||newTab(tab,{label});
const route=tab+ '/'+ name;
let s=t.subs.find((x)=>x.name===name);
if(s){if(s.page!==page){hideSub(s);s.page.remove();}}
else{
const decl=(TABS.find((x)=>x[0]===tab)||[0,0,[]])[2].indexOf(name);
s={name,route,order:o.order!=null?o.order:decl>=0?decl:50+ t.subs.length,shown:false};
s.btn=mk('button','sssub-b');
s.btn.type='button';
s.btn.setAttribute('aria-pressed','false');
s.btn.addEventListener('click',()=>go(route,true));
t.subs.push(s);
t.subs.sort((a,z)=>a.order- z.order);
for(const x of t.subs)t.bar.append(x.btn);
}
Object.assign(s,{label:L.LABELS[route]||label||name,page,onShow:onShow||null,envs:o.envs||ENVS[route]||ALL,need:o.need||SUBNEED[route]||[],
coming:!!o.coming,shown:false});
s.btn.textContent=s.label;
page.hidden=true;
page.classList.add('sssub');
t.el.append(page);
if(started){drawn='';if(cur===route){cur='';go(route,false);}refresh();}
return s;
}
function call(s,on){if(s.onShow)try{s.onShow(on);}catch(e){console.error(e);}}
function showSub(s){
s.btn.setAttribute('aria-pressed','true');
if(s.shown)return;
s.page.hidden=false;
s.shown=true;
call(s,true);
}
function hideSub(s){
s.btn.setAttribute('aria-pressed','false');
s.page.hidden=true;
if(s.shown){s.shown=false;call(s,false);}
}
function hideTab(t){t.el.hidden=true;for(const s of t.subs)hideSub(s);}
function pickSub(t,name,c){
return t.subs.find((s)=>s.name===name&&subOk(s,c))||t.subs.find((s)=>s.name===t.cur&&subOk(s,c))
||t.subs.find((s)=>!s.coming&&subOk(s,c))||t.subs.find((s)=>subOk(s,c));
}
const split=(r)=>{r=String(r||'');const i=r.indexOf('/');return i<0?[r,'']:[r.slice(0,i),r.slice(i+ 1)];};
function canShow(r,c){
const[tn,sn]=split(r),t=tabs.get(tn);
return!!t&&tabOk(t,c)&&(!sn||t.subs.some((s)=>s.name===sn&&subOk(s,c)));
}
function go(r,user){
const[tn,sn]=split(r),t=tabs.get(tn),c=ctx();
if(user&&t)wanted=r;
if(!t||!tabOk(t,c))return false;
const s=pickSub(t,sn,c);
for(const o of tabs.values())if(o!==t)hideTab(o);
for(const x of t.subs)if(x!==s)hideSub(x);
t.el.hidden=false;
t.cur=s.name;
showSub(s);
const was=cur;
cur=s.route;
if(user)wanted=cur;
try{localStorage.setItem('ss-route',cur);}catch(e){}
if(!E.pop&&location.hash!=='#'+ cur)history.replaceState(null,'',location.pathname+ location.search+ '#'+ cur);
render();
if(was!==cur)dispatchEvent(new CustomEvent('ss-route',{detail:cur}));
return true;
}
const order=()=>[...tabs.values()].sort((a,z)=>a.order- z.order);
const foreignPop=()=>!!E.pop&&!tabs.has(split(E.pop)[0]);
function refresh(){
if(!started||foreignPop())return;
navTopic();
const c=ctx(),t=tabs.get(split(cur)[0]);
if(wanted&&wanted!==cur&&canShow(wanted,c))go(wanted,true);
else if(!t||!tabOk(t,c)){const f=order().find((x)=>tabOk(x,c));if(f)go(f.name,false);}
else if(!t.subs.some((s)=>s.route===cur&&subOk(s,c)))go(t.name,false);
else render();
}
const railQ=matchMedia('(min-width: 900px) and (orientation: landscape)');
const rail=()=>railQ.matches&&!E.pop&&!E.phone&&!!nav.closest('.ssbody');
let drawn='';
function render(force){
const c=ctx(),h=T.env&&T.env.health,ct=split(cur)[0];
const key=[c.project,c.studio,c.ai,h,cur,innerWidth].join();
if(!force&&key===drawn)return;
drawn=key;
document.body.classList.toggle('ssrail',rail());
for(const t of tabs.values()){
t.btn.hidden=!tabOk(t,c);
delete t.btn.dataset.more;
t.btn.setAttribute('aria-pressed',String(t.name===ct));
let n=0;
for(const s of t.subs){s.btn.hidden=!subOk(s,c);if(!s.btn.hidden)n++;}
t.bar.hidden=n<2;
}
const hb=tabs.get('health').btn;
hb.classList.toggle('ssred',h==='red');
hb.classList.toggle('ssyellow',h==='yellow');
hb.title=h==='red'?'Something needs fixing':h==='yellow'?'Something is worth a look':'';
fit();
phoneBar(c);
}
function fit(){
more.hidden=true;
if(E.pop||E.phone||rail()||!nav.clientWidth)return;
if(nav.scrollWidth<=nav.clientWidth+ 1)return;
more.hidden=false;
const vis=order().filter((t)=>!t.btn.hidden);
moreLabel(vis.reduce((a,t)=>(t.label.length>a.length?t.label:a),'More'));
for(let i=vis.length- 1;i>0&&nav.scrollWidth>nav.clientWidth+ 1;i--){vis[i].btn.hidden=true;vis[i].btn.dataset.more='1';}
const inMore=vis.find((t)=>t.btn.dataset.more&&t.name===split(cur)[0]);
moreLabel(inMore?inMore.label:'More');
more.setAttribute('aria-pressed',String(!!inMore));
}
addEventListener('resize',()=>render(true));
function openMenu(list,anchor){
menu.replaceChildren(...list.map((t)=>{
const b=mk('button','',t.label);
b.type='button';
b.setAttribute('role','menuitem');
if(t.name===split(cur)[0])b.setAttribute('aria-current','page');
b.addEventListener('click',()=>{menu.hidden=true;go(t.route||t.name,true);});
return b;
}));
const r=anchor.getBoundingClientRect();
menu.style.left=Math.max(4,Math.min(innerWidth- 224,Math.round(r.left)))+ 'px';
if(E.phone){menu.style.top='';menu.style.bottom=Math.round(innerHeight- r.top+ 4)+ 'px';}
else{menu.style.bottom='';menu.style.top=Math.round(r.bottom+ 4)+ 'px';}
menu.hidden=false;
}
more.addEventListener('click',(e)=>{e.stopPropagation();if(!menu.hidden){menu.hidden=true;return;}openMenu(order().filter((t)=>t.btn.dataset.more),more);});
addEventListener('click',(e)=>{if(!menu.hidden&&!menu.contains(e.target))menu.hidden=true;});
addEventListener('keydown',(e)=>{if(e.key==='Escape')menu.hidden=true;});
const bar=$('ssbar');
const barBtns={};
let barMore=null;
function icon(name){
const t=$('ssicons'),s=t&&t.content.querySelector('[data-i="'+ name+ '"]');
return s?s.cloneNode(true):'';
}
function chatBadge(){
const b=barBtns.chat;
if(!b)return;
const n=(T.chat_index&&T.chat_index.total)||0;
let k=b.querySelector('.ssbarn');
if(!n){if(k)k.remove();b.removeAttribute('aria-label');return;}
if(!k){k=mk('b','ssbarn');b.append(k);}
const words=n>99?'99+':String(n);
if(k.textContent!==words)k.textContent=words;
b.setAttribute('aria-label',tabs.get('chat').label+ ', '+ n+ ' unread');
}
function phoneBar(c){
const on=!!E.phone&&!E.pop;
document.body.classList.toggle('ssphone',on);
if(!bar)return;
bar.hidden=!on;
if(!on)return;
if(!barMore){
for(const name of['studio','session','project','record','chat']){
const b=name==='record'?mk('a','ssbarb','Record'):mk('button','ssbarb',tabs.get(name).label);
if(name==='record'){b.href='record.html';b.title='Record a take from this phone into the project';}else{b.type='button';b.addEventListener('click',()=>go(name,true));}
b.prepend(icon(name));
bar.append(b);
barBtns[name]=b;
}
barMore=mk('button','ssbarb','More');
barMore.type='button';
barMore.addEventListener('click',(e)=>{
e.stopPropagation();
if(!menu.hidden){menu.hidden=true;return;}
const now=ctx();
openMenu(order().filter((t)=>tabOk(t,now)&&!(barBtns[t.name]&&!barBtns[t.name].hidden))
.concat(tabs.get('studio').subs.filter((s)=>s.name==='setlist')),barMore);
});
barMore.prepend(icon('more'));
bar.append(barMore);
chatBadge();
}
const ct=split(cur)[0];
for(const name of['session','project','chat'])barBtns[name].hidden=!tabOk(tabs.get(name),c);
barBtns.studio.hidden=!barBtns.session.hidden;
barBtns.record.hidden=!c.project;
for(const name in barBtns)barBtns[name].setAttribute('aria-pressed',String(name===ct));
}
let navSeen=null;
function navTopic(){
const n=T.nav;
if(!n||n.id===navSeen)return;
navSeen=n.id;
if(E.where!=='reaper'||E.pop||Math.abs(Date.now()/ 1000- n.at)>5)return;
const r=n.sub?n.page+ '/'+ n.sub:n.page;
if(n.pop===true&&canPop(r)){popOut(r);return;}
go(r,true);
if(n.wake&&window.ssShell){ssShell.setWin('');E.send('win:full');}
}
const canPop=(r)=>POP.has(r)||POP.has(r+ '/'+ r);
const maxPages=()=>(window.ssStream&&ssStream.shared?7:5);
const pid=Math.random().toString(36).slice(2),heard=new Set();
let pchan=null,toastTimer=0;
try{pchan=new BroadcastChannel('studiosync-pages');}catch(e){}
if(pchan){
pchan.onmessage=(e)=>{
const m=e.data;
if(!m||typeof m.pid!=='string'||m.pid.length>64||m.pid===pid)return;
if(m.t==='who')pchan.postMessage({t:'here',pid});
else if(m.t==='here')heard.add(m.pid);
};
}
const locks=navigator.locks&&typeof navigator.locks.query==='function'&&typeof navigator.locks.request==='function'?navigator.locks:null;
if(locks)locks.request('studiosync-page-'+ pid,()=>new Promise(()=>{})).catch(()=>{});
const lockCount=()=>(locks?locks.query().then((q)=>(q.held||[]).filter((l)=>typeof l.name==='string'&&l.name.startsWith('studiosync-page-')).length,()=>null)
:Promise.resolve(null));
function room(){
return lockCount().then((n)=>n!=null?n<maxPages():new Promise((res)=>{
if(!pchan)return res(true);
heard.clear();
pchan.postMessage({t:'who',pid});
setTimeout(()=>res(heard.size+ 1<maxPages()),250);
})).then((ok)=>{
if(ok)return true;
let n=document.getElementById('sspagelimit');
if(!n){n=mk('p','sspagelimit','Close a popped-out window first: at most '+ (maxPages()===7?'six':'four')+ ' at once.');n.id='sspagelimit';n.setAttribute('role','alert');document.body.append(n);}
clearTimeout(toastTimer);
toastTimer=setTimeout(()=>n.remove(),8000);
return false;
});
}
function popOut(r){
return room().then((ok)=>{if(ok)window.open(location.pathname+ '?pop='+ encodeURIComponent(r),'ss-pop-'+ r.replace('/','-'),'popup,width=480,height=720');});
}
function coming(route){
const p=mk('section','sspage sscoming');
p.append(mk('h2','',L.tab(route)),mk('p','','Coming here soon.'));
const w=COMING[route];
if(w)p.append(mk('p','dim','Until then: '+ w+ (E.where==='remote'?', in REAPER on the computer serving this page.':', in REAPER.')));
if(route==='settings/you'&&window.ssProfiles&&ssProfiles.edit){
const b=mk('button','','Your picture, name and colour');
b.type='button';
b.addEventListener('click',()=>ssProfiles.edit());
p.append(b);
}
return p;
}
const hashRoute=()=>{let h='';try{h=decodeURIComponent(location.hash.slice(1));}catch(e){}return/^[a-z]+(\/[a-z]+)?$/.test(h)?h:'';};
function start(){
const sm=$('studiomain')||document.querySelector('main');
if(sm&&!tabs.get('studio').subs.some((s)=>s.name==='overview'))sub('studio','overview',null,sm);
const here=$('here');
if(here&&!tabs.get('session').subs.some((s)=>s.name==='here')){const w=mk('div','sshere');w.append(here);sub('session','here',null,w);}
const cm=$('chatmain');
if(cm)sub('chat','chat',null,cm);
for(const[name,,subs]of TABS){
const t=tabs.get(name);
for(const sn of subs)if(!t.subs.some((s)=>s.name===sn))sub(name,sn,null,coming(name+ '/'+ sn),null,{coming:true});
}
started=true;
if(E.pop){
document.body.classList.add('sspop');
const back=mk('button','ssback','Back into the main window');
back.type='button';
back.title='Close this window: the page stays in the main one';
back.addEventListener('click',()=>{window.close();setTimeout(()=>{location.href=location.pathname+ '#'+ cur;},200);});
const hd=document.querySelector('header');
if(hd)hd.append(back);
}
let saved='';
try{saved=localStorage.getItem('ss-route')||'';}catch(e){}
if(foreignPop())return;
if(!go(E.pop||hashRoute()||saved||'studio',true))go('studio',false);
refresh();
}
addEventListener('hashchange',()=>{const r=hashRoute();if(r&&r!==cur)go(r,true);});
const once=()=>{if(!started)start();};
if(document.readyState==='complete')queueMicrotask(once);else{document.addEventListener('DOMContentLoaded',once);addEventListener('load',once);}
function busy(el,p){
el.setAttribute('aria-busy','true');
const end=()=>el.removeAttribute('aria-busy');
p.then(end,(e)=>{
end();
const st=e&&/^\d{3}$/.test(e.message)?+e.message:0;
const words=e&&e.words?e.words:st===401||st===403?'That isn’t allowed from here.'
:st?'That didn’t go through (error '+ st+ '). Try again.':'That didn’t reach the computer running StudioSync. Is REAPER open there? Then try again.';
if(window.ssTip&&el.isConnected)ssTip.say(el,words,false,st===401||st===403);
});
return p;
}
const PROJECTS=new Set(['mixer','history','session','play','notes','health','settings','tryfx','plugins','ai','guestweb','audience','takes','vote','keep','daw','draw','stickies','grants']);
const later=new Map();
function rows(parent,items,key,make){
later.delete(parent);
const rev=window.ssProfiles?ssProfiles.rev():0;
const was=parent.ssRows||new Map(),now=new Map(),out=[];
for(const it of items){
let k=String(key(it));
while(now.has(k))k+='\n';
const sig=JSON.stringify([it,rev]),o=was.get(k);
let r=o;
if(!o)r={sig,el:make(it)};
else if(o.sig!==sig){
if(held&&o.el.contains(held))later.set(parent,()=>rows(parent,items,key,make));
else r={sig,el:carry(o.el,make(it))};
}
now.set(k,r);
out.push(r.el);
}
parent.ssRows=now;
place(parent,out);
}
function place(parent,nodes){
const keep=new Set(nodes);
for(const e of[...parent.childNodes])if(!keep.has(e))e.remove();
let at=parent.firstChild;
for(const n of nodes){if(n===at)at=at.nextSibling;else parent.insertBefore(n,at);}
}
function carry(old,el){
const path=(e)=>{const p=[];for(;e&&e!==old;e=e.parentElement)p.unshift([...e.parentElement.children].indexOf(e));return p;};
const at=(p)=>p.reduce((e,i)=>e&&e.children[i],el);
for(const d of old.querySelectorAll('details[open]')){const n=at(path(d));if(n&&n.tagName==='DETAILS')n.open=true;}
const f=document.activeElement;
if(f&&f!==old&&old.contains(f)){const n=at(path(f));if(n&&n.focus)queueMicrotask(()=>n.focus({preventScroll:true}));}
return el;
}
let held=null,heldT=0;
addEventListener('pointerdown',(e)=>{clearTimeout(heldT);held=e.target;},true);
const letGo=()=>{clearTimeout(heldT);heldT=setTimeout(()=>{held=null;for(const f of[...later.values()])f();},100);};
for(const ev of['pointerup','pointercancel'])addEventListener(ev,letGo,true);
const text=(el,s)=>{s=String(s==null?'':s);if(el.textContent!==s)el.textContent=s;return el;};
function asking(parent,what){
const off=engine===false,was=parent.firstElementChild;
if(was&&was.dataset.asking===String(off))return;
const box=document.createElement(parent.tagName==='UL'?'li':'div'),p=document.createElement('p'),b=document.createElement('button');
box.className='state '+ (off?'offline':'loading');
box.dataset.asking=String(off);
box.setAttribute('role','status');
p.textContent=off?'Live sync isn’t running here, so '+ what+ ' can’t be read yet.':'Asking Live sync for '+ what+ '…';
box.append(p);
if(!off){const l=document.createElement('p');l.className='later';l.textContent='Still nothing after 10 s? Live sync may not be running for this song.';box.append(l);}
b.type='button';b.textContent='Open Health';
b.addEventListener('click',()=>ssTabs.go('health/checks'));
box.append(b);
parent.replaceChildren(box);
}
const unasked=new Map();
addEventListener('ss-shrunk',()=>{
if(document.body.dataset.win)return;
for(const[topic,o]of unasked)ssTabs.act(topic,o).catch(()=>{});
unasked.clear();
});
window.ssTabs={
rows,
place,
text,
asking,
topics:T,
ownMix:()=>!T.session||T.session.error||engine===false||T.env?.front?.live===false?null:!!T.session.localmix,
engine:()=>engine,
act(topic,o,el,ms){
if(o&&o.want===true&&!el&&document.body.dataset.win){unasked.set(topic,o);return Promise.resolve();}
const showing=(PROJECTS.has(topic)||(topic==='chat'&&o&&(o.mark||o.into||o.draw||(o.text&&!o.place))))&&!(o&&'want'in o)&&T.presence&&T.presence.showing;
const stop=ms&&new AbortController(),t=ms&&setTimeout(()=>stop.abort(),ms);
const p=fetch('api/action',{method:'POST',signal:stop?stop.signal:undefined,headers:{'Content-Type':'application/json','X-StudioSync':'1'},
body:JSON.stringify(Object.assign({topic},showing?{showing}:{},o))}).finally(()=>clearTimeout(t)).then((r)=>{if(!r.ok)throw new Error(String(r.status));});
return el?busy(el,p):p;
},
busy,
add(name,label,page,onShow,opts){
page.classList.add('sspage');
const r=LEGACY[name]||(opts&&opts.parent?opts.parent+ '/'+ name:null);
if(r){const[t,s]=split(r);return sub(t,s,label,page,onShow,opts);}
if(!tabs.has(name))newTab(name,Object.assign({label},opts));
return sub(name,name,label,page,onShow,opts);
},
sub,
go:(r)=>go(r,true),
route:()=>cur,
shown:(r)=>cur===r||split(cur)[0]===r,
canPop,
popOut,
room,
list:()=>{const c=ctx();return order().map((t)=>({name:t.name,label:t.label,ok:tabOk(t,c),subs:t.subs.map((s)=>({name:s.name,label:s.label,ok:subOk(s,c),coming:s.coming}))}));},
};
})();
