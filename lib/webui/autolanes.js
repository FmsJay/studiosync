'use strict';
(()=>{
const ssDaw=window.ssDaw;
if(!ssDaw)return;
const X=ssDaw.X;
const arr=(x)=>(Array.isArray(x)?x:[]);
const clamp=(v,a,z)=>Math.max(a,Math.min(z,v));
const MAX=8;
const open=[];
const envs={};
let sel=null;
let ovr=null;
let selAI=null;
let aiOvr=null;
let pend=null;
let grab=null,seq=0;
const coarse=()=>matchMedia('(pointer: coarse)').matches;
const EH=()=>(coarse()?44:34);
function look(){if(ssDaw.onSong()&&!document.hidden)ssDaw.act({look:{env:open.slice()}}).catch(()=>{});}
setInterval(()=>{if(open.length)look();},10000);
document.addEventListener('visibilitychange',()=>{if(open.length)look();});
function edit(o){
if(!ssDaw.editing()){ssDaw.say(ssDaw.VIEW_SAY);return;}
const id='a'+ Date.now().toString(36)+ (seq++);
pend={id,until:performance.now()+ 4000};
ssDaw.act({auto:Object.assign({id},o)}).catch(()=>snapBack('couldn’t reach Live sync'));
}
function snapBack(why){
pend=null;ovr=null;aiOvr=null;
if(why)ssDaw.say('Not changed: '+ why+ '.');
ssDaw.redraw();
}
setInterval(()=>{if(pend&&performance.now()>pend.until){pend=null;ovr=aiOvr=null;ssDaw.redraw();}},1000);
function take(t,seed){
if(!seed&&t.dawedit&&pend&&t.dawedit.id===pend.id){if(t.dawedit.why){snapBack(t.dawedit.why);return;}pend.ok=true;}
if(t.dawenv){
for(const l of arr(t.dawenv.lanes))envs[l.lane]=arr(l.env);
if(pend&&pend.ok){pend=null;ovr=aiOvr=null;}
if(selAI&&!aisOf(selAI.i,selAI.e).some((a)=>a.n===selAI.n&&Math.abs(a.p- selAI.t)<0.002))selAI=null;
if(open.length)ssDaw.redraw();
}
}
addEventListener('ss-state',(e)=>take((e.detail||{}).topics||{},false));
fetch('api/state').then((r)=>r.json()).then((s)=>take(s.topics||{},true)).catch(()=>{});
X.isOpen=(i)=>open.includes(i);
X.autoClear=()=>{if(sel||selAI){sel=selAI=null;ssDaw.redraw();}};
X.extra=(i)=>(open.includes(i)?Math.max(1,arr(envs[i]).length)*EH():0);
X.header=(i)=>{
const tr=ssDaw.head&&ssDaw.head.tracks[i],j=open.indexOf(i);
if(j>=0)open.splice(j,1);
else if(tr&&tr.e){open.push(i);if(open.length>MAX)open.shift();}
else{ssDaw.say((tr&&tr.n?tr.n:'That track')+ ' has no automation yet: add an envelope in REAPER first.');return;}
if(sel&&!open.includes(sel.i))sel=null;
if(selAI&&!open.includes(selAI.i))selAI=null;
look();
ssDaw.redraw();
};
function pointsOf(i,e){
const env=arr(envs[i])[e],p=arr(env&&env.p),out=[];
for(let j=0,n=0;j+ 2<p.length;j+=3,n++)out.push({n,t:p[j],v:p[j+ 1],sh:p[j+ 2]});
return out;
}
function shown(i,e){
let ps=pointsOf(i,e);
if(ovr&&ovr.i===i&&ovr.e===e){
ps=ps.filter((x)=>x.n!==ovr.n);
if(!ovr.gone)ps.push({n:ovr.n,t:ovr.t,v:ovr.v,sh:ovr.sh||0,ovr:true});
ps.sort((a,z)=>a.t- z.t);
}
return ps;
}
function aisOf(i,e){
const env=arr(envs[i])[e],a=arr(env&&env.a),out=[];
for(let j=0,n=0;j+ 2<a.length;j+=3,n++)out.push({n,p:a[j],l:a[j+ 1],m:a[j+ 2]===1});
return out;
}
function aiShown(i,e){
const list=aisOf(i,e);
return aiOvr&&aiOvr.i===i&&aiOvr.e===e?list.map((x)=>(x.n===aiOvr.n?Object.assign({},x,{p:aiOvr.p,l:aiOvr.l}):x)):list;
}
function label(env,v){const f=arr(env.f);return f.length?f[Math.round(clamp(v,0,1)*(f.length- 1))]||'':'';}
const isSel=(i,e,p)=>!!(sel&&sel.i===i&&sel.e===e&&arr(envs[i])[e].g===sel.g&&
Math.abs(sel.t- p.t)<0.002);
X.drawAuto=(g,i,y,part)=>{
const v=ssDaw.view(),C=ssDaw.colours(),list=arr(envs[i]),eh=EH(),tr=(ssDaw.head&&ssDaw.head.tracks[i])||{};
const col=tr.c||C.accent;
g.font='12px system-ui, sans-serif';
if(!list.length){
if(part==='body'){g.fillStyle=C.dim;g.fillText('Loading automation…',v.HEAD+ 8,y+ eh/ 2+ 4);}
return;
}
list.forEach((env,e)=>{
const top=y+ e*eh;
if(top>v.H||top+ eh<v.TOP)return;
const yv=(val)=>top+ 3+ (1- val)*(eh- 6),ps=shown(i,e);
if(part==='head'){
g.fillStyle=col;g.globalAlpha=0.4;g.fillRect(0,top+ 1,4,eh- 2);g.globalAlpha=1;
g.save();g.beginPath();g.rect(8,top,v.HEAD- 12,eh);g.clip();
g.fillStyle=C.dim;g.fillText(env.n||'Envelope',10,top+ 13);
const s=ps.find((p)=>isSel(i,e,p));
if(s&&eh>=30){g.fillStyle=C.text;g.fillText(label(env,s.v),10,top+ 27);}
g.restore();
g.fillStyle=C.line;g.fillRect(0,top+ eh- 1,v.HEAD,1);
return;
}
g.fillStyle=C.panel;g.globalAlpha=0.35;g.fillRect(v.HEAD,top,v.W- v.HEAD,eh);g.globalAlpha=1;
g.fillStyle=C.line;g.fillRect(v.HEAD,top+ eh- 1,v.W- v.HEAD,1);
for(const a of aiShown(i,e)){
const xa=Math.max(v.HEAD,ssDaw.xOf(a.p)),xz=Math.min(v.W,ssDaw.xOf(a.p+ a.l));
if(xz- xa<1)continue;
const on=!!(selAI&&selAI.i===i&&selAI.e===e&&selAI.n===a.n);
g.globalAlpha=a.m?0.08:0.2;g.fillStyle=col;g.fillRect(xa,top+ 1,xz- xa,eh- 3);
g.globalAlpha=a.m?0.4:0.85;g.strokeStyle=on?C.accent:col;g.lineWidth=on?2:1;g.strokeRect(xa+ 0.5,top+ 1.5,xz- xa- 1,eh- 4);g.lineWidth=1;
if(xz- xa>90){g.globalAlpha=0.7;g.fillStyle=C.text;g.fillText(a.m?'automation item (muted)':'automation item',xa+ 4,top+ 12);}
g.globalAlpha=1;
}
if(!ps.length){
g.fillStyle=C.dim;
g.fillText('No points: '+ (coarse()?'double-tap':'double-click')+ ' to add one',v.HEAD+ 8,top+ eh/ 2+ 4);
return;
}
g.strokeStyle=col;g.lineWidth=1.5;g.beginPath();
g.moveTo(v.HEAD,yv(ps[0].v));
ps.forEach((p,j)=>{
const x=ssDaw.xOf(p.t);
if(j>0&&ps[j- 1].sh===1)g.lineTo(x,yv(ps[j- 1].v));
g.lineTo(x,yv(p.v));
});
g.lineTo(v.W,yv(ps[ps.length- 1].v));
g.stroke();g.lineWidth=1;
for(const p of ps){
const x=ssDaw.xOf(p.t);
if(x<v.HEAD- 6||x>v.W+ 6)continue;
const on=isSel(i,e,p)||p.ovr;
g.fillStyle=on?C.accent:col;
g.beginPath();g.arc(x,yv(p.v),on?5:coarse()?4:3,0,Math.PI*2);g.fill();
if(on){g.strokeStyle=C.text;g.stroke();}
}
});
};
function laneAt(x,y){
const v=ssDaw.view(),h=ssDaw.head;
if(!h||y<v.TOP||x<v.HEAD)return null;
const i=ssDaw.trackAt(y);
if(i<0||i>=h.tracks.length||!open.includes(i))return null;
const y0=ssDaw.laneY(i)+ (ssDaw.laneH?ssDaw.laneH(i):v.LANE),list=arr(envs[i]),e=Math.floor((y- y0)/ EH());
if(y<y0||e<0||e>=list.length)return null;
return{i,e,env:list[e],tg:h.tracks[i].g,top:y0+ e*EH()};
}
const valY=(L,val)=>L.top+ 3+ (1- val)*(EH()- 6);
function valAt(L,y){
const v=clamp(1- (y- L.top- 3)/ (EH()- 6),0,1);
return L.env.k==='mute'?(v>=0.5?1:0):Math.round(v*10000)/ 10000;
}
function aiAt(L,x,y,touch){
const edge=touch?14:6,list=aiShown(L.i,L.e);
for(let j=list.length- 1;j>=0;j--){
const a=list[j],xa=ssDaw.xOf(a.p),xz=ssDaw.xOf(a.p+ a.l);
if(x<xa- 1||x>xz+ 1)continue;
return{a,mode:xz- xa>edge*3&&xz- x<edge?'ai_resize':'ai_move'};
}
return null;
}
const isSelAI=(L,a)=>!!(selAI&&selAI.i===L.i&&selAI.e===L.e&&selAI.n===a.n);
function pointAt(L,x,y,touch){
let best=null,bd=touch?16:8;
for(const p of shown(L.i,L.e)){
if(p.ovr)continue;
const d=Math.hypot(ssDaw.xOf(p.t)- x,valY(L,p.v)- y);
if(d<bd){bd=d;best=p;}
}
return best;
}
const named=(L)=>({lane:L.i,e:L.env.i,name:L.env.n,g:L.env.g,tg:L.tg});
function addPoint(L,t,v){
ovr={i:L.i,e:L.e,n:-1,t,v,sh:L.env.k==='mute'?1:0};
sel={i:L.i,e:L.e,g:L.env.g,t};
edit(Object.assign({op:'add',t,v},named(L)));
ssDaw.redraw();
}
function delPoint(L,p){
ovr={i:L.i,e:L.e,n:p.n,gone:true};
sel=null;
edit(Object.assign({op:'delete',n:p.n,t:p.t,was:p.v},named(L)));
ssDaw.redraw();
}
X.autoDown=(e,touch)=>{
const L=laneAt(e.offsetX,e.offsetY);
const p=L&&pointAt(L,e.offsetX,e.offsetY,touch);
if(p&&(!touch||isSel(L.i,L.e,p))){
sel={i:L.i,e:L.e,g:L.env.g,t:p.t};selAI=null;
grab={L,p};
ssDaw.redraw();
return true;
}
const h=!p&&L&&aiAt(L,e.offsetX,e.offsetY,touch);
if(!h||(touch&&!isSelAI(L,h.a)))return false;
selAI={i:L.i,e:L.e,n:h.a.n,t:h.a.p};sel=null;
grab={L,ai:h.a,mode:h.mode,t0:ssDaw.timeAt(e.offsetX)};
ssDaw.redraw();
return true;
};
X.autoMove=(e)=>{
if(!grab)return;
if(grab.ai){
const{L,ai,mode}=grab,dt=ssDaw.timeAt(e.offsetX)- grab.t0;
aiOvr=mode==='ai_move'?{i:L.i,e:L.e,n:ai.n,p:ssDaw.snapT(ai.p+ dt),l:ai.l}
:{i:L.i,e:L.e,n:ai.n,p:ai.p,l:Math.max(0.01,ssDaw.snapT(ai.p+ ai.l+ dt)- ai.p)};
ssDaw.redraw();
return;
}
const{L,p}=grab;
ovr={i:L.i,e:L.e,n:p.n,t:ssDaw.snapT(ssDaw.timeAt(e.offsetX)),v:valAt(L,e.offsetY),sh:p.sh};
ssDaw.redraw();
};
X.autoUp=(e,ok)=>{
const g=grab;
grab=null;
if(g&&g.ai){
const o=aiOvr,ai=g.ai;
if(!ok||!o||(Math.abs(o.p- ai.p)<1e-4&&Math.abs(o.l- ai.l)<1e-4)){aiOvr=null;ssDaw.redraw();return;}
selAI={i:g.L.i,e:g.L.e,n:ai.n,t:o.p};
edit(Object.assign(g.mode==='ai_move'?{op:'ai_move',n:ai.n,t:ai.p,to:o.p}:{op:'ai_resize',n:ai.n,t:ai.p,len:o.l},named(g.L)));
ssDaw.redraw();
return;
}
if(!g||!ok||!ovr||(Math.abs(ovr.t- g.p.t)<1e-4&&Math.abs(ovr.v- g.p.v)<1e-4)){ovr=null;ssDaw.redraw();return;}
sel={i:g.L.i,e:g.L.e,g:g.L.env.g,t:ovr.t};
edit(Object.assign({op:'move',n:g.p.n,t:g.p.t,was:g.p.v,to:ovr.t,v:ovr.v},named(g.L)));
ssDaw.redraw();
};
X.autoTap=(x,y,touch)=>{
grab=null;
const L=laneAt(x,y);
if(!L)return false;
const p=pointAt(L,x,y,touch),h=!p&&aiAt(L,x,y,touch);
sel=p?{i:L.i,e:L.e,g:L.env.g,t:p.t}:null;
selAI=h?{i:L.i,e:L.e,n:h.a.n,t:h.a.p}:null;
if(p)ssDaw.say(L.env.n+ ': '+ label(L.env,p.v)+ ' at '+ ssDaw.where(p.t));
else if(h)ssDaw.say('Automation item on '+ L.env.n+ ', '+ ssDaw.where(h.a.p)+ ' for '+ h.a.l.toFixed(2)+ ' s'+ (h.a.m?' (muted)':'')+ ': drag to move it, its right edge to resize.');
ssDaw.redraw();
return true;
};
X.autoAdd=(x,y)=>{
const L=laneAt(x,y);
if(!L)return false;
if(!pointAt(L,x,y,coarse()))addPoint(L,ssDaw.snapT(ssDaw.timeAt(x)),valAt(L,y));
return true;
};
X.autoMenu=(x,y,add)=>{
const L=laneAt(x,y);
if(!L)return false;
const p=pointAt(L,x,y,true),h=!p&&aiAt(L,x,y,true);
if(h){
selAI={i:L.i,e:L.e,n:h.a.n,t:h.a.p};sel=null;
add(h.a.m?'Unmute automation item':'Mute automation item',()=>edit(Object.assign({op:'ai_mute',n:h.a.n,t:h.a.p,on:!h.a.m},named(L))));
}
if(p){
sel={i:L.i,e:L.e,g:L.env.g,t:p.t};
add('Delete point ('+ label(L.env,p.v)+ ')',()=>delPoint(L,p));
}else{
const t=ssDaw.snapT(ssDaw.timeAt(x)),v=valAt(L,y);
add('Add a point here ('+ label(L.env,v)+ ')',()=>addPoint(L,t,v));
}
ssDaw.redraw();
return true;
};
document.addEventListener('keydown',(e)=>{
if(!sel||pend||!ssDaw.onSong()||!ssDaw.editing()||(e.key!=='Delete'&&e.key!=='Backspace'))return;
if(/^(INPUT|SELECT|TEXTAREA)$/.test((e.target&&e.target.tagName)||''))return;
const pr=document.querySelector('.proll');
if(pr&&!pr.hidden)return;
const env=arr(envs[sel.i])[sel.e],p=env&&env.g===sel.g&&pointsOf(sel.i,sel.e).find((x)=>Math.abs(x.t- sel.t)<0.002);
if(!p)return;
e.preventDefault();
delPoint({i:sel.i,e:sel.e,env,tg:ssDaw.head.tracks[sel.i].g},p);
});
ssDaw.redraw();
})();
