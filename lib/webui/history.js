'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const nameOf=(u)=>(window.ssProfiles?ssProfiles.name(u):u),namesOf=(us)=>(window.ssProfiles?ssProfiles.names(us):us);
const arr=(x)=>(Array.isArray(x)?x:[]);
const SVG='http://www.w3.org/2000/svg';
const svg=(tag,attrs)=>{const e=document.createElementNS(SVG,tag);for(const k in attrs||{})e.setAttribute(k,attrs[k]);return e;};
const KINDS=['Takes','Edits','Mix moves','MIDI','Tempo and markers'];
const KIND_ONE=['take','edit','mix move','MIDI edit','tempo or marker change'];
const SPEEDS=[0.5,1,2,4,8,16];
const FPS=8;
const GLOW=4;
const FADE=4;
const SPARE=['#008300','#8e5bd6','#7a7a80','#b0412e','#2a9cb0','#a8781a'];
const mmss=(s)=>{s=Math.max(0,Math.round(s));const h=Math.floor(s/ 3600),m=Math.floor((s%3600)/ 60),r=s%60;return(h?h+ ':'+ String(m).padStart(2,'0'):m)+ ':'+ String(r).padStart(2,'0');};
const dayOf=(t)=>{const d=new Date(t*1000);return d.getFullYear()+ '-'+ String(d.getMonth()+ 1).padStart(2,'0')+ '-'+ String(d.getDate()).padStart(2,'0');};
const when=(t)=>new Date(t*1000).toLocaleString([],{weekday:'short',month:'short',day:'numeric',hour:'2-digit',minute:'2-digit'});
const dateShort=(t)=>new Date(t*1000).toLocaleDateString([],{month:'short',day:'numeric'});
const plural=(n,one,many)=>n+ ' '+ (n===1?one:(many||one+ 's'));
const page=mk('section','history');
page.setAttribute('aria-label','History');
const said=mk('p','hssaid');
said.setAttribute('role','status');
const play=mk('button','hsplay','Play');
play.type='button';
play.setAttribute('aria-pressed','false');
const speedSel=mk('select');
speedSel.setAttribute('aria-label','Speed');
for(const s of SPEEDS){const o=mk('option','',s+ '×');o.value=String(s);if(s===2)o.selected=true;speedSel.append(o);}
const whenL=mk('span','hswhen');
const ctl=mk('div','hsctl');
ctl.append(play,speedSel,whenL);
const byBox=mk('span','seg');
byBox.setAttribute('role','group');
byBox.setAttribute('aria-label','Colour by');
const byWho=mk('button','','By person'),byKind=mk('button','','By kind');
for(const b of[byWho,byKind]){b.type='button';byBox.append(b);}
const chips=mk('span','hslegend');
const legend=mk('div','hslegend');
legend.append(byBox,chips);
const stage=mk('div','hsstage');
const cv=mk('canvas','hscanvas');
cv.setAttribute('role','img');
stage.append(cv);
const count=mk('div','hscount');
count.setAttribute('aria-live','off');
const strip=mk('canvas','hsstrip');
strip.setAttribute('aria-hidden','true');
const range=mk('input','hsrange');
range.type='range';
range.min='0';
range.setAttribute('aria-label','Point in the project’s history');
const sessH=mk('h3','','Sessions');
const sess=mk('div','hssess');
const sumH=mk('h2','','Summary');
const sum=mk('div','hssum');
page.append(mk('h2','','Playback'),
mk('p','dim hsnote','The project’s life as a time lapse: every track, take and edit as it happened. Watching changes nothing; Restore below asks first.'),
said,ctl,legend,stage,count,strip,range,sessH,sess,sumH,sum);
let H=null,F=[],stats=[],cols=[],places=[];
let by='who';
try{if(localStorage.getItem('ss-hist-by')==='kind')by='kind';}catch(e){}
const hideU=new Set(),hideK=new Set();
let st;
function reset(){st={f:-1,tracks:new Map(),items:new Map(),gone:new Map(),mix:new Map(),plays:new Map(),regions:[],order:null,marks:[],tempo:[],tl:-99};}
reset();
function apply(i){
const fr=F[i];
for(const x of arr(fr.ta))st.tracks.set(x,i);
for(const x of arr(fr.tg))st.tracks.delete(x);
for(const x of arr(fr.g)){const it=st.items.get(x);if(it){st.gone.set(x,{a:it.a,f:i});st.items.delete(x);}}
for(const x of arr(fr.i)){st.items.set(x[0],{a:x,f:i});st.gone.delete(x[0]);}
for(const x of arr(fr.m))st.mix.set(x[0],{u:x[1],k:x[2],f:i});
for(const x of arr(fr.p)){if(x[1])st.plays.set(x[0],String(x[1]).split(','));else st.plays.delete(x[0]);}
if(fr.r)st.regions=arr(fr.r);
if(fr.o)st.order=arr(fr.o);
if(fr.mk)st.marks=arr(fr.mk);
if(fr.tp)st.tempo=arr(fr.tp);
if(fr.r||fr.mk||fr.tp)st.tl=i;
st.f=i;
}
function seek(i){
i=Math.max(-1,Math.min(F.length- 1,Math.floor(i)));
if(i<st.f)reset();
while(st.f<i)apply(st.f+ 1);
}
const plays=(a)=>{const p=st.plays.get(a[1]);return!p||!(a[6]>=0)||p[a[6]]!=='0';};
const src=(a)=>(Number.isInteger(a[7])&&a[7]>=0?a[7]:-1);
const comp=(a)=>{if(src(a)>=0)return true;const p=st.plays.get(a[1]);return!!p&&a[6]>=0&&p[a[6]]==='2';};
const songLen=()=>{let m=0;for(const it of st.items.values())if(plays(it.a))m=Math.max(m,it.a[2]+ it.a[3]);return m;};
const compNow=()=>{let n=0;for(const it of st.items.values())if(comp(it.a)&&st.tracks.has(it.a[1]))n++;return n;};
const itemsNow=()=>{let n=0;for(const it of st.items.values())if(plays(it.a)&&st.tracks.has(it.a[1]))n++;return n;};
const colourOf=(u,k)=>(by==='kind'?kindCols[k]:cols[u])||'#888';
const shows=(u,k)=>!hideU.has(u)&&!hideK.has(k);
let kindCols=[];
function themeCols(){
const cs=getComputedStyle(document.documentElement);
kindCols=[0,1,2,3,4].map((k)=>cs.getPropertyValue('--hk'+ k).trim()||SPARE[k]);
return{panel:cs.getPropertyValue('--panel').trim(),line:cs.getPropertyValue('--line').trim(),text:cs.getPropertyValue('--text').trim(),
dim:cs.getPropertyValue('--dim').trim(),accent:cs.getPropertyValue('--accent').trim(),bg:cs.getPropertyValue('--bg').trim()};
}
function fit(c){
const r=c.getBoundingClientRect(),d=window.devicePixelRatio||1;
const w=Math.max(1,Math.round(r.width*d)),h=Math.max(1,Math.round(r.height*d));
if(c.width!==w||c.height!==h){c.width=w;c.height=h;}
const g=c.getContext('2d');
g.setTransform(d,0,0,d,0,0);
return{g,w:r.width,h:r.height};
}
const current=new Map();
let previews=new WeakMap();
function indexItems(T){
current.clear();
const head=T.daw;
if(!head||!head.key||head.key!==T.hist.key)return;
for(let k=0;k<head.chunks;k++){
const c=T['dawc'+ k];
if(!c||c.key!==head.key||c.gone)continue;
for(const lane of arr(c.tr))for(const it of arr(lane)){
if(it.g)current.set(it.g,current.has(it.g)?null:it);
}
}
}
function preview(g,a,x,y,w,h){
const it=current.get(a[8]);
if(!it||it.w||it.p!==a[2]||it.l!==a[3]||!it.l||!(it.k||it.x&&arr(it.nt).length))return;
const d=window.devicePixelRatio||1,width=Math.round(w*d),height=Math.round(h*d);
let mask=previews.get(it);
if(!mask||mask.width!==width||mask.height!==height){
mask=document.createElement('canvas');
mask.width=width;mask.height=height;
const pen=mask.getContext('2d');
pen.scale(1,d);
ssDaw.drawPreview(pen,it,width,height/ d);
previews.set(it,mask);
}
g.globalAlpha=0.48;
g.drawImage(mask,x,y,w,h);
}
function draw(frac){
if(!shown)return;
const C=themeCols();
const{g,w,h}=fit(cv);
g.clearRect(0,0,w,h);
if(!H||!F.length){
g.fillStyle=C.dim;g.font='14px system-ui, sans-serif';g.textAlign='center';
g.fillText(H?'No changes recorded in this room yet.':'Asking Live sync…',w/ 2,h/ 2);
return;
}
const age=(f)=>st.f- f+ (frac||0);
const LW=Math.min(130,Math.max(64,w*0.2)),RH=30,R=w- 8;
const maxLen=Math.max(30,...stats.map((s)=>s.len));
const X=(p)=>LW+ (p/ maxLen)*(R- LW);
const oi=new Map(arr(st.order).map((t,i)=>[t,i]));
const rank=(t)=>(oi.has(t)?oi.get(t):1e6+ (places[t]??1e9+ t));
const lanes=[...st.tracks.keys()].sort((a,z)=>rank(a)- rank(z));
const row=new Map(lanes.map((t,i)=>[t,i]));
const lh=Math.max(4,Math.min(28,(h- RH- 6)/ Math.max(1,lanes.length)));
const Y=(i)=>RH+ 3+ i*lh;
const step=[5,10,15,30,60,120,300,600,1800,3600,7200].find((s)=>(s/ maxLen)*(R- LW)>=60)||14400;
g.font='12px system-ui, sans-serif';g.textAlign='left';g.textBaseline='middle';
for(let s=0;s<=maxLen;s+=step){
const x=X(s);
g.fillStyle=C.line;g.fillRect(Math.round(x),RH,1,h- RH);
g.fillStyle=C.dim;g.fillText(mmss(s),x+ 3,7);
}
for(const r of st.regions){
const x=X(r[0]),x2=X(r[1]);
g.fillStyle=C.accent;g.globalAlpha=0.18;g.fillRect(x,15,Math.max(2,x2- x),RH- 15);
g.globalAlpha=0.06;g.fillRect(x,RH,Math.max(2,x2- x),h- RH);
g.globalAlpha=1;g.fillStyle=C.text;
g.save();g.beginPath();g.rect(x,15,Math.max(2,x2- x),RH- 15);g.clip();g.fillText(r[2]||'',x+ 3,22.5);g.restore();
}
if(age(st.tl)<GLOW&&age(st.tl)>=0&&shows(-1,4)){g.fillStyle=kindCols[4]||C.accent;g.globalAlpha=0.35*(1- age(st.tl)/ GLOW);g.fillRect(LW,0,R- LW,RH);g.globalAlpha=1;}
g.font='12px system-ui, sans-serif';
const plate=(text,x,y,col)=>{
const wd=Math.min(90,g.measureText(text).width+ 6);
g.fillStyle=C.panel||C.bg;g.globalAlpha=0.9;g.fillRect(x,y- 6,wd,12);g.globalAlpha=1;
g.save();g.beginPath();g.rect(x,y- 6,wd,12);g.clip();g.fillStyle=col;g.fillText(text,x+ 3,y);g.restore();
};
for(const m of st.marks){
const x=X(m[0]);
if(x<LW||x>R)continue;
g.fillStyle=C.text;g.fillRect(Math.round(x),0,1,RH);
g.beginPath();g.moveTo(x,0);g.lineTo(x+ 5,3);g.lineTo(x,6);g.fill();
if(m[1])plate(m[1],x+ 6,6,C.text);
}
st.tempo.forEach((m,i)=>{
const x=X(m[0]);
if(x>R||(i>0&&st.tempo[i- 1][1]===m[1]&&st.tempo[i- 1][2]===m[2]))return;
if(i>0){g.fillStyle=C.dim;g.fillRect(Math.round(x),RH,1,6);}
plate('♩ '+ Math.round(m[1]*10)/ 10+ (m[2]?'  '+ m[2]+ '/'+ m[3]:''),Math.max(LW,x)+ 2,RH+ 8,C.dim);
});
g.font='12px system-ui, sans-serif';
g.textBaseline='middle';
for(const[t,i]of row){
const y=Y(i);
if(i%2){g.fillStyle=C.line;g.globalAlpha=0.35;g.fillRect(0,y,w,lh);g.globalAlpha=1;}
const born=age(st.tracks.get(t)),mx=st.mix.get(t);
if(born<GLOW&&born>=0){g.fillStyle=C.accent;g.globalAlpha=0.5*(1- born/ GLOW);g.fillRect(0,y,LW- 4,lh);g.globalAlpha=1;}
if(mx&&age(mx.f)<GLOW&&shows(mx.u,mx.k)){
g.fillStyle=colourOf(mx.u,mx.k);g.globalAlpha=1- age(mx.f)/ GLOW;g.fillRect(0,y+ 1,4,lh- 2);g.globalAlpha=1;
}
if(lh>=13||(lh>=8&&i%2===0)){g.fillStyle=C.text;g.save();g.beginPath();g.rect(6,y- 3,LW- 12,lh+ 6);g.clip();g.fillText(H.tracks[t]?H.tracks[t][0]||'(unnamed)':'?',7,y+ lh/ 2);g.restore();}
}
g.fillStyle=C.line;g.fillRect(LW- 2,RH,1,h- RH);
const pad=lh>8?2:1;
const lit=[];
for(const it of st.items.values()){
const a=it.a,i=row.get(a[1]);
if(i==null||!plays(a))continue;
const on=shows(a[4],a[5]);
const x=X(a[2]),wd=Math.max(2,X(a[2]+ a[3])- x),y=Y(i)+ pad,ht=lh- pad*2;
g.fillStyle=on?colourOf(a[4],a[5]):C.dim;
g.globalAlpha=on?0.78:0.14;
g.fillRect(x,y,wd,ht);
if(on&&a[8]&&wd>=8&&ht>=7)preview(g,a,x,y,wd,ht);
if(on&&comp(a)){g.save();g.globalAlpha=0.9;g.strokeStyle=C.text;g.setLineDash([2,2]);g.lineWidth=1;g.strokeRect(x+ 0.5,y+ 0.5,Math.max(1,wd- 1),Math.max(1,ht- 1));g.restore();}
if(on&&src(a)>=0&&ht>=12&&wd>=24){
g.save();g.beginPath();g.rect(x,y,wd,ht);g.clip();g.globalAlpha=1;g.fillStyle=C.text;g.textAlign='left';g.textBaseline='middle';
g.fillText((wd>=70?'from lane ':'L')+ (src(a)+ 1),x+ 3,y+ ht/ 2);g.restore();
}
if(on&&age(it.f)<GLOW)lit.push([x,y,wd,ht,1- age(it.f)/ GLOW]);
}
g.globalAlpha=1;
g.strokeStyle=C.text;
for(const[x,y,wd,ht,p]of lit){g.globalAlpha=p;g.lineWidth=1+ 2*p;g.strokeRect(x- 1,y- 1,wd+ 2,ht+ 2);}
g.setLineDash([3,3]);g.lineWidth=1;
for(const[iid,it]of st.gone){
const a=it.a,i=row.get(a[1]),p=age(it.f);
if(p>=FADE){st.gone.delete(iid);continue;}
if(i==null||!shows(a[4],a[5])||!plays(a))continue;
g.globalAlpha=1- p/ FADE;g.strokeStyle=C.dim;
g.strokeRect(X(a[2]),Y(i)+ pad,Math.max(2,X(a[2]+ a[3])- X(a[2])),lh- pad*2);
}
g.setLineDash([]);g.globalAlpha=1;
if(!lanes.length){g.fillStyle=C.dim;g.textAlign='center';g.fillText('Before the first track',(LW+ R)/ 2,h/ 2);}
if(ph&&ph.pos>=0){
const x=Math.min(R,X(ph.pos));
g.fillStyle=C.accent;g.fillRect(Math.round(x)- 1,0,2,h);
g.textAlign='left';g.fillStyle=C.text;g.font='12px system-ui, sans-serif';
g.fillText(mmss(ph.pos),Math.min(x+ 4,R- 30),RH+ 22);
}
if(window.ssDrawLayer)window.ssDrawLayer.hist(g,{t:F[st.f]?F[st.f].t:0,last:st.f>=F.length- 1,X,Y,lh,row,places,clip:[LW,RH,R- LW,h- RH]});
drawStrip(C);
}
function drawStrip(C){
const{g,w,h}=fit(strip);
g.clearRect(0,0,w,h);
if(!F.length)return;
const bw=w/ F.length;
const maxN=Math.max(1,...F.map((f)=>f.n));
for(let i=0;i<F.length;i++){
const bh=Math.max(1,(F[i].n/ maxN)*(h- 10));
g.fillStyle=(F[i].s%2)?C.dim:C.accent;
g.globalAlpha=i<=st.f?0.85:0.3;
g.fillRect(i*bw,h- bh,Math.max(1,bw- (bw>3?1:0)),bh);
}
g.globalAlpha=1;g.fillStyle=C.text;
for(const v of arr(H.versions)){
const i=frameAt(v[0]);
const x=(i+ 0.5)*bw;
g.beginPath();g.moveTo(x- 4,0);g.lineTo(x+ 4,0);g.lineTo(x,6);g.fill();
}
if(st.f>=0){g.fillStyle=C.text;g.fillRect(Math.min(w- 2,(st.f+ 1)*bw- 1),0,2,h);}
}
const frameAt=(t)=>{let lo=0,hi=F.length- 1;while(lo<hi){const m=(lo+ hi)>>1;if(F[m].t<t)lo=m+ 1;else hi=m;}return lo;};
let ph=null;
const frameOf=(t)=>{let k=-1;for(let i=0;i<F.length;i++){if(F[i].t<=t)k=i;else break;}return k;};
function playhead(pos,at){
ph=pos==null?null:{pos:Number(pos)||0};
if(at!=null&&F.length){const i=at==='end'?F.length- 1:frameOf(Number(at));if(i!==st.f){setPlaying(false);seek(i);label();hold();}}
if(shown&&!playing)draw(0);
}
let kept=null,keptT=0;
const pointT=()=>F[st.f].t;
window.ssHistory={page,range,playhead,point:()=>(st.f>=0&&F[st.f]?{t:pointT(),when:when(pointT())}:null)};
function label(){
dispatchEvent(new CustomEvent('ss-hist-point'));
const s=stats[st.f];
range.value=String(Math.max(0,st.f));
count.replaceChildren();
const add=(k,v)=>{const x=mk('span','',k+ ' ');x.append(mk('b','',v));count.append(x);};
if(!s){whenL.textContent=F.length?'Before it began':'';return;}
const fr=F[st.f],S=arr(H.sessions);
whenL.textContent=when(pointT())+ ' · session '+ (fr.s+ 1)+ ' of '+ S.length;
add('Tracks',String(s.nt));add('Items',String(s.ni));if(s.nc)add('Comp pieces',String(s.nc));add('Length',mmss(s.len));add('Changes',s.done+ ' of '+ H.changes);
const tp=arr(st.tempo);
if(tp.length)add('Tempo',Math.round(tp[0][1]*10)/ 10+ (tp.length>1?' to '+ Math.round(tp[tp.length- 1][1]*10)/ 10:'')+ ' bpm');
cv.setAttribute('aria-label','The arrangement on '+ when(fr.t)+ ': '+ plural(s.nt,'track')+ ', '+ plural(s.ni,'item')+ ', '+ mmss(s.len)+ ' long');
for(const b of sess.children){
const cur=Number(b.dataset.s)===fr.s;
if(cur&&b.getAttribute('aria-current')!=='true')sess.scrollLeft=b.offsetLeft- sess.offsetLeft- 8;
b.setAttribute('aria-current',String(cur));
}
}
let playing=false,acc=0,lastTs=0;
function setPlaying(on){
playing=on&&F.length>0;
if(playing)kept=null;
play.textContent=playing?'Pause':'Play';
play.setAttribute('aria-pressed',String(playing));
if(playing){lastTs=0;acc=0;requestAnimationFrame(loop);}
else draw(0);
}
function loop(ts){
if(!playing)return;
const dt=lastTs?Math.min(0.25,(ts- lastTs)/ 1000):0;
lastTs=ts;
acc+=dt*FPS*Number(speedSel.value);
let moved=false;
while(acc>=1&&st.f<F.length- 1){apply(st.f+ 1);acc-=1;moved=true;}
if(moved)label();
if(st.f>=F.length- 1){draw(0);setPlaying(false);return;}
draw(Math.min(acc,1));
if(shown&&!document.hidden)requestAnimationFrame(loop);else setPlaying(false);
}
play.addEventListener('click',()=>{
if(!playing&&st.f>=F.length- 1){reset();label();}
setPlaying(!playing);
if(!playing)hold();
});
function jump(i){
setPlaying(false);seek(i);label();draw(0);hold();
}
function hold(){
kept=st.f>=0&&st.f<F.length- 1?F[st.f].t:null;
clearTimeout(keptT);if(kept!=null)keptT=setTimeout(want,300);
}
range.addEventListener('input',()=>jump(Number(range.value)));
let dragging=false;
const stripSeek=(e)=>{const r=strip.getBoundingClientRect();jump(((e.clientX- r.left)/ r.width)*F.length);};
strip.addEventListener('pointerdown',(e)=>{if(!F.length)return;dragging=true;strip.setPointerCapture(e.pointerId);stripSeek(e);});
strip.addEventListener('pointermove',(e)=>{if(dragging)stripSeek(e);});
strip.addEventListener('pointerup',()=>{dragging=false;});
cv.addEventListener('keydown',(e)=>{
if(e.key===' '){e.preventDefault();play.click();}
else if(e.key==='ArrowRight'||e.key==='ArrowLeft'){e.preventDefault();jump(st.f+ (e.key==='ArrowRight'?1:-1)*(e.shiftKey?10:1));}
});
cv.tabIndex=0;
function setBy(b){
by=b;
try{localStorage.setItem('ss-hist-by',b);}catch(e){}
byWho.setAttribute('aria-pressed',String(b==='who'));
byKind.setAttribute('aria-pressed',String(b==='kind'));
buildChips();
draw(0);
}
byWho.addEventListener('click',()=>setBy('who'));
byKind.addEventListener('click',()=>setBy('kind'));
function buildChips(){
chips.replaceChildren();
if(!H)return;
themeCols();
const list=by==='kind'?KINDS.map((n,k)=>[n,kindCols[k],hideK,k]):namesOf(arr(H.users)).map((n,u)=>[n,cols[u],hideU,u]);
for(const[name,c,set,id]of list){
const b=mk('button','hschip');
b.type='button';
b.style.setProperty('--c',c);
b.append(mk('i'),document.createTextNode(name));
b.setAttribute('aria-pressed',String(!set.has(id)));
b.title=(set.has(id)?'Show ':'Hide ')+ name;
b.addEventListener('click',()=>{if(set.has(id))set.delete(id);else set.add(id);buildChips();draw(0);});
chips.append(b);
}
const hidden=by==='kind'?hideU.size:hideK.size;
if(hidden)chips.append(mk('span','dim','('+ plural(hidden,by==='kind'?'person':'kind',by==='kind'?'people':'kinds')+ ' hidden)'));
}
function buildSessions(){
sess.replaceChildren();
const S=arr(H.sessions);
sessH.hidden=!S.length;
S.forEach((s,i)=>{
const b=mk('button','',dateShort(s.a)+ ' · '+ mmss(Math.max(60,s.z- s.a)).replace(/:\d\d$/,'')+ (s.z- s.a>=3600?' h':' min'));
b.type='button';
b.dataset.s=String(i);
b.append(mk('span','',plural(s.n,'change')+ ' · '+ [...new Set(arr(s.u).map((u)=>nameOf(H.users[u])))].join(', ')));
b.title=when(s.a)+ ' to '+ when(s.z);
b.addEventListener('click',()=>{jump(Math.min(F.length- 1,s.f));if(!playing)setPlaying(true);});
sess.append(b);
});
}
function bars(title,note,rows,total){
const fig=mk('figure','hschart');
fig.append(mk('h3','',title));
if(note)fig.append(mk('p','dim',note));
for(const r of rows){
const line=mk('div','hsrow');
const nm=mk('span','hsname');
nm.style.setProperty('--c',r.c);
nm.append(mk('i'),mk('span','',r.name));
const bar=mk('span','hsbar');
for(const seg of r.segs){
if(!seg.v)continue;
const i=mk('i');
i.style.setProperty('--c',seg.c);
i.style.width=(seg.v/ Math.max(1,total))*100+ '%';
i.title=r.name+ ': '+ seg.t;
bar.append(i);
}
line.append(nm,bar,mk('span','hsval',String(r.total)));
fig.append(line);
}
return fig;
}
function lineChart(title,ys,fmt){
const fig=mk('figure','hschart');
fig.append(mk('h3','',title));
const W=600,Hh=120,n=ys.length,max=Math.max(1,...ys);
const s=svg('svg',{viewBox:'0 0 '+ W+ ' '+ Hh,preserveAspectRatio:'none',role:'img',
'aria-label':title+ ': from '+ fmt(ys[0]||0)+ ' to '+ fmt(ys[n- 1]||0)+ ', at most '+ fmt(max)});
const px=(i)=>(n>1?(i/ (n- 1))*W:0),py=(v)=>Hh- 4- (v/ max)*(Hh- 8);
for(const q of[0.5,1])s.append(svg('line',{class:'gr',x1:0,x2:W,y1:py(max*q),y2:py(max*q)}));
let d='';
ys.forEach((v,i)=>{d+=(i?'L':'M')+ px(i).toFixed(1)+ ' '+ py(v).toFixed(1);});
s.append(svg('path',{class:'ar',d:d+ 'L'+ W+ ' '+ Hh+ 'L0 '+ Hh+ 'Z'}),svg('path',{class:'ln',d}));
const xh=svg('line',{class:'xh',y1:0,y2:Hh,x1:0,x2:0,visibility:'hidden'});
s.append(xh);
const tip=mk('div','hstip');
tip.hidden=true;
const top=mk('div','hsaxis');
top.append(mk('span','',fmt(max)+ ' at most'));
const axis=mk('div','hsaxis');
axis.append(mk('span','',F.length?dateShort(F[0].t):''),mk('span','',F.length?dateShort(F[F.length- 1].t):''));
fig.append(top,s,axis,tip);
const at=(e)=>{const r=s.getBoundingClientRect();return Math.max(0,Math.min(n- 1,Math.round(((e.clientX- r.left)/ r.width)*(n- 1))));};
s.addEventListener('pointermove',(e)=>{
if(!n)return;
const i=at(e),r=s.getBoundingClientRect(),fr=fig.getBoundingClientRect();
xh.setAttribute('x1',px(i));xh.setAttribute('x2',px(i));xh.setAttribute('visibility','visible');
tip.hidden=false;
tip.textContent=fmt(ys[i])+ ' · '+ when(F[i].t);
tip.style.left=(r.left- fr.left+ (px(i)/ W)*r.width)+ 'px';
tip.style.top=(r.top- fr.top+ (py(ys[i])/ Hh)*r.height)+ 'px';
});
s.addEventListener('pointerleave',()=>{tip.hidden=true;xh.setAttribute('visibility','hidden');});
s.addEventListener('click',(e)=>{if(n)jump(at(e));});
return fig;
}
function buildSummary(){
sum.replaceChildren();
if(!H||!F.length){sumH.hidden=true;return;}
sumH.hidden=false;
themeCols();
const who=arr(H.who),users=namesOf(arr(H.users)),S=arr(H.sessions),days=arr(H.days),last=stats[stats.length- 1];
const takes=who.reduce((a,w)=>a+ (w[0]||0),0);
const tiles=mk('div','hstiles');
const tile=(v,k)=>{const t=mk('div','hstile');t.append(mk('b','',v),mk('span','',k));tiles.append(t);};
tile(String(S.length),S.length===1?'session':'sessions');
tile(String(days.length),days.length===1?'day worked on':'days worked on');
tile(String(H.changes),'changes');
tile(String(takes),takes===1?'take':'takes');
tile(String(last.nt),last.nt===1?'track now':'tracks now');
tile(String(last.ni),last.ni===1?'item now':'items now');
tile(mmss(last.len),'long now');
sum.append(tiles);
const grid=mk('div','hsgrid');
const totals=who.map((w)=>w.slice(0,5).reduce((a,x)=>a+ x,0));
const order=users.map((_,u)=>u).filter((u)=>totals[u]>0).sort((a,z)=>totals[z]- totals[a]);
grid.append(bars('Who did what','Changes by kind: takes, edits, mix moves, MIDI, tempo and markers.',
order.map((u)=>({name:users[u],c:cols[u],total:totals[u],
segs:[0,1,2,3,4].map((k)=>({v:who[u][k],c:kindCols[k],t:plural(who[u][k],KIND_ONE[k],k===2?'mix moves':k===3?'MIDI edits':k===4?'tempo or marker changes':null)}))})),
Math.max(1,...totals)));
const tk=users.map((_,u)=>u).filter((u)=>who[u][0]>0).sort((a,z)=>who[z][0]- who[a][0]);
const tfig=bars('Takes per person',tk.length?null:'No recorded takes yet.',tk.map((u)=>({name:users[u],c:cols[u],total:who[u][0],
segs:[{v:who[u][0],c:cols[u],t:plural(who[u][0],'take')}]})),Math.max(1,...tk.map((u)=>who[u][0])));
grid.append(tfig);
const dfig=mk('figure','hschart');
const top3=days.slice().sort((a,z)=>z[1]- a[1]).slice(0,3).map((d)=>d[0]);
dfig.append(mk('h3','','Busiest days'),mk('p','dim',top3.length?'Most changes on '+ top3.join(', ')+ '.':''));
const cols3=mk('div','hsdays');
const dmax=Math.max(1,...days.map((d)=>d[1]));
for(const[d,n]of days){
const b=mk('button');
b.type='button';
b.style.height=Math.max(3,(n/ dmax)*100)+ '%';
b.title=d+ ': '+ plural(n,'change');
b.setAttribute('aria-label',d+ ': '+ plural(n,'change'));
if(top3.includes(d)){b.classList.add('top');b.append(mk('em','',d.slice(5)));}
b.addEventListener('click',()=>{let i=-1;F.forEach((f,j)=>{if(dayOf(f.t)<=d)i=j;});jump(i);});
cols3.append(b);
}
const dax=mk('div','hsaxis');
dax.append(mk('span','',days.length?days[0][0]:''),mk('span','',days.length?days[days.length- 1][0]:''));
dfig.append(cols3,dax);
grid.append(dfig);
grid.append(lineChart('Project length',stats.map((s)=>s.len),mmss),lineChart('Tracks',stats.map((s)=>s.nt),(v)=>String(v)));
sum.append(grid);
const det=mk('details','hstable');
det.append(mk('summary','','Show as a table'));
const wrap=mk('div','wrap'),tbl=mk('table'),hr=mk('tr');
for(const c of['Person',...KINDS,'Tracks added','Notes','First','Last'])hr.append(mk('th','',c));
tbl.append(hr);
for(const u of users.map((_,i)=>i)){
const w=who[u],tr=mk('tr');
tr.append(mk('td','',users[u]));
for(let k=0;k<7;k++)tr.append(mk('td','',String(w[k]||0)));
tr.append(mk('td','',w[7]?dayOf(w[7]):''),mk('td','',w[8]?dayOf(w[8]):''));
tbl.append(tr);
}
wrap.append(tbl);
det.append(wrap);
sum.append(det);
}
function take(h){
if(H&&h.key!==H.key){H=null;kept=null;}
const atEnd=kept==null&&(!H||st.f>=F.length- 1),was=kept!=null?kept:!atEnd&&F[st.f]?F[st.f].t:null;
H=h;
F=arr(h.frames);
cols=arr(h.users).map((_,u)=>(h.cols||[])[u]||SPARE[u%SPARE.length]);
places=arr(h.tracks).map((t)=>(t[1]>=0?t[1]:null));
reset();
stats=[];
let done=0;
for(let i=0;i<F.length;i++){apply(i);done+=F[i].n;stats.push({nt:st.tracks.size,ni:itemsNow(),nc:compNow(),len:songLen(),done});}
reset();
seek(atEnd?F.length- 1:was==null?-1:Math.max(0,frameOf(was)));
range.max=String(Math.max(0,F.length- 1));
const rd=h.read||{},ln=h.lengths||{};
said.textContent=!rd.done?'Reading the room’s history: '+ (rd.got||0)+ ' of '+ (rd.of||'?')+ ' changes so far.'
:(ln.need&&ln.have<ln.need)?'Reading item lengths: '+ ln.have+ ' of '+ ln.need+ ' (items not read yet show their last known length).':'';
buildChips();
buildSessions();
buildSummary();
label();
draw(0);
}
let shown=false,last=null;
const want=()=>{if(shown&&!document.hidden&&!document.body.dataset.win)ssTabs.act('history',kept==null?{want:true}:{want:true,at:kept}).catch(()=>{});};
setInterval(want,10000);
document.addEventListener('visibilitychange',want);
addEventListener('ss-shrunk',want);
function onState(e){
const T=ssTabs.topics;
if(!shown||!T.hist)return;
if(T.hist!==last){
indexItems(T);
last=T.hist;
take(T.hist);
}else if(e&&e.detail&&Object.keys(e.detail.topics||{}).some((k)=>/^daw(c[0-9]+)?$/.test(k))){
indexItems(T);
if(!playing)draw(0);
}
}
ssTabs.add('history','History',page,(on)=>{
shown=on;
want();
if(!on){setPlaying(false);current.clear();previews=new WeakMap();return;}
setBy(by);
last=null;
onState();
draw(0);
});
addEventListener('ss-state',onState);
addEventListener('ss-tabs',onState);
addEventListener('ss-profiles',()=>{if(shown&&H){buildChips();buildSessions();buildSummary();draw(0);}});
addEventListener('resize',()=>{if(shown&&!playing)draw(0);});
matchMedia('(prefers-color-scheme: dark)').addEventListener('change',()=>{if(shown){buildChips();buildSummary();draw(0);}});
new MutationObserver(()=>{if(shown){buildChips();buildSummary();draw(0);}}).observe(document.documentElement,{attributes:true,attributeFilter:['data-theme']});
})();
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const btn=(text,cls)=>{const b=mk('button',cls,text);b.type='button';return b;};
const arr=(x)=>(Array.isArray(x)?x:[]);
const when=(t)=>(t?new Date(t*1000).toLocaleString([],{weekday:'short',month:'short',day:'numeric',hour:'2-digit',minute:'2-digit'}):'');
const mmss=(s)=>{s=Math.max(0,Math.round(s||0));return Math.floor(s/ 60)+ ':'+ String(s%60).padStart(2,'0');};
const nameOf=(u)=>(window.ssProfiles?ssProfiles.name(u):u),namesOf=(us)=>(window.ssProfiles?ssProfiles.names(us):us);
const HERE=!window.ssEnv||window.ssEnv.where!=='remote';
const saids=[];
const said=()=>{const p=mk('p','hcsaid');p.setAttribute('role','status');saids.push(p);return p;};
const act=(o)=>ssTabs.act('history',o).catch(()=>{for(const p of saids)p.textContent='Live sync didn’t answer: is it running?';});
const ch=(o,project)=>act({changes:o,...project});
const WIN=Math.random().toString(36).slice(2,12);
let M={},X={},L={},shownC=false,shownV=false,shownM=false;
const ask=mk('div','hcask');
ask.setAttribute('role','alertdialog');
ask.setAttribute('aria-label','Are you sure?');
ask.hidden=true;
const askTime=mk('div','hctime'),askWords=mk('p');
const yes=btn('','danger hcyes'),no=btn('Not now');
const VERB={whole:'Restore for everyone',tracks:'Restore for everyone',undo:'Undo for everyone',letgo:'Discard'};
ask.append(askTime,askWords,no,yes);
let asked=null,onScreen=null,before=null,askN=0,answered=false,waiting=false;
function askFor(o,under){answered=false;asked=WIN+ (++askN);before=M.ask&&M.ask.id;onScreen=null;ask.hidden=true;under.append(ask);ch(Object.assign({q:asked},o));}
yes.addEventListener('click',()=>{const id=onScreen;ask.hidden=true;onScreen=null;if(id){answered=true;before=id;asked=WIN+ (++askN);ch({yes:id,confirm:true,q:asked});}});
const dropAsk=()=>{ask.hidden=true;asked=onScreen=null;};
no.addEventListener('click',()=>{dropAsk();drawChanges();});
function showAsk(){
const a=M.ask,was=waiting;
waiting=!!(asked&&M.wait&&M.wait.q===asked);
if(waiting){askTime.textContent='';askWords.textContent=M.wait.words;yes.hidden=true;ask.hidden=false;return;}
if(answered&&(!a||a.id!==before)){answered=false;if(!a||a.q!==asked)asked=null;}
if(a&&asked&&a.q===asked){onScreen=a.id;asked=null;askTime.textContent=when(a.t);askWords.textContent=a.words||'';yes.hidden=false;yes.textContent=VERB[a.what]||'Change it for everyone';yes.disabled=!a.n;ask.hidden=false;no.focus();}
else if(onScreen?!a||a.id!==onScreen:asked&&a&&a.id!==before){
ask.hidden=true;asked=onScreen=null;
for(const p of saids)p.textContent='That question ran out, or another window asked something since. Nothing was changed: press the button again.';
}else if(was)dropAsk();
}
function trackPicker(go){
const box=mk('div','hctracks');
for(const[oid,name]of arr(M.tracks_now)){
const l=mk('label','hhtrack'),c=mk('input');
c.type='checkbox';c.value=oid;
l.append(c,document.createTextNode(' '+ (name||'(unnamed)')));
box.append(l);
}
const check=btn('Check what changes');
check.addEventListener('click',()=>{
const tracks=[...box.querySelectorAll('input:checked')].map((i)=>i.value);
if(!tracks.length){cSaid.textContent=vSaid.textContent='Tick the tracks to put back first.';return;}
go(tracks);
});
box.append(check);
return box;
}
function restoreButtons(row,o,old){
const whole=btn('Restore the whole project to here'),some=btn('Restore chosen tracks to here…');
whole.disabled=some.disabled=!!old;
if(!M.driver){whole.disabled=true;whole.title='Only the person in control can restore the whole project: ask them, or take control.';}
if(old)whole.title=some.title='This version is older than every change kept in History, so it can’t be rebuilt from it.';
whole.addEventListener('click',()=>askFor({restore:o},row));
some.addEventListener('click',()=>{
const was=row.querySelector('.hctracks');
if(was){was.remove();return;}
row.append(trackPicker((tracks)=>askFor({restore:Object.assign({tracks},o)},row)));
});
return[whole,some];
}
function openButtons(o,old){
if(!HERE)return[];
const fork=btn('Open in a new room…');
fork.title='The project as it was then, in a room of its own: to look, or to go on from there. Nothing changes for anyone else.';
fork.disabled=!!old;
fork.addEventListener('click',()=>{
const project=ssAsk.project(),t=new Date(),two=(n)=>String(n).padStart(2,'0');
ssAsk.prompt('Name of the new room','Check '+ two(t.getHours())+ two(t.getMinutes())+ two(t.getSeconds()),{yes:'Open'}).then((n)=>{if(n&&n.trim())ch({open:Object.assign({fork:n.trim()},o)},project);});
});
return[fork];
}
function options(sel,list,first,cur){
const sig=JSON.stringify(list);
if(sel.dataset.sig!==sig){
sel.dataset.sig=sig;
sel.replaceChildren(...[first,...list].map(([v,t])=>{const o=mk('option','',t);o.value=String(v);return o;}));
}
sel.value=String(cur);
}
const keepAsk=(page)=>(!ask.hidden||!!asked)&&page.contains(ask);
const cPage=mk('section','sspage hchanges');
cPage.setAttribute('aria-label','Changes');
const fWho=mk('div','seg hcwho'),fKind=mk('select'),fTrack=mk('select'),fText=mk('input');
fWho.setAttribute('role','group');fWho.setAttribute('aria-label','Whose changes');
fWho.value='';
fWho.addEventListener('click',(e)=>{const b=e.target.closest('button');if(b&&fWho.value!==b.value){fWho.value=b.value;setFilter();}});
fKind.setAttribute('aria-label','Only this kind of change');
fTrack.setAttribute('aria-label','Only changes on this track');
fText.type='search';fText.placeholder='Search changes';fText.maxLength=80;
fText.setAttribute('aria-label','Search changes');
const fClear=btn('Clear filters');
fClear.hidden=true;
const fNew=mk('input'),fNewL=mk('label','hhopt'),fNewT=document.createTextNode(' New');
const nShow=btn('Show me'),nAll=btn('Mark all as seen');
fNew.type='checkbox';
fNewL.append(fNew,fNewT);
const newAct=(b,o)=>b.addEventListener('click',()=>ssTabs.act('history',{new:o},b).catch(()=>{}));
newAct(nShow,{show:true});
newAct(nAll,{all:true});
const filters=mk('div','hcfilters'),fPeople=mk('div','hcfilters');
fPeople.append(fWho);
filters.append(fKind,fTrack,fText,fNewL,nShow,nAll,fClear);
const cList=mk('ul','hclist'),cMore=mk('p','dim'),cAsk=mk('div'),cFoot=mk('div','hcfoot'),cWait=mk('p','hcwait'),cWarm=mk('p','hcwarm');
const cSaid=said();
cFoot.append(cWait,cWarm,cSaid);
cPage.append(mk('h2','','Changes'),mk('p','dim hsnote','Every change, newest first. To take back what someone did: pick them, then press Undo on the change. An undo is a new change for everyone, so it can be taken back too. Open a change to restore to it.'),
fPeople,filters,cList,cAsk,cMore,cFoot);
let F={who:'',kind:1,track:'',text:''};
let told=false;
const unseen=()=>document.hidden||!!document.body.dataset.win;
const want=()=>{
if(!shownC&&!shownV)return;
if(!unseen()){told=true;ch({want:true,filter:F,win:WIN,inside:openRow||undefined});}else if(told){told=false;ch({want:false,win:WIN});}
};
function setFilter(){
F={who:fWho.value,kind:parseInt(fKind.value,10)||1,track:fTrack.value,text:fText.value.trim(),new:fNew.checked||undefined};
fClear.hidden=!(F.who||F.kind>1||F.track||F.text||F.new);want();
drawChanges();
}
for(const s of[fKind,fTrack,fNew])s.addEventListener('change',setFilter);
let tTimer=0;
fText.addEventListener('input',()=>{clearTimeout(tTimer);tTimer=setTimeout(setFilter,400);});
fClear.addEventListener('click',()=>{fWho.value='';fKind.value='1';fTrack.value='';fText.value='';fNew.checked=false;setFilter();});
let openRow=null,openIn=null,I=null;
function changeRow(r,keep,inner){
const open=(inner?openIn:openRow)===r.id;
const li=mk('li','hcrow'+ (r.tint?' hc'+ r.tint:''));
const head=btn('','hchead');
head.setAttribute('aria-expanded',String(open));
head.append(mk('span','hctime',when(r.t)),...(r.new?[mk('span','chip accent hcnew','New')]:[]),mk('b','',nameOf(r.who||'?')+ ': '),mk('span','',r.words));
head.addEventListener('click',()=>{
dropAsk();
if(inner)openIn=open?null:r.id;else{openRow=open?null:r.id;openIn=null;}
if(r.new)ch({seen:r.id});
if(r.n)want();
drawChanges();
});
const line=mk('div','hcline');
line.append(head);
if(r.mix){
const link=btn('Saved mixes');
link.addEventListener('click',()=>{ssTabs.go('project/mixer');dispatchEvent(new Event('ss-saved-mixes'));});
line.append(link);
}
if(r.undo&&(!inner||inner.apart)){
const undo=btn('Undo','hcundo');
undo.setAttribute('aria-label','Undo '+ nameOf(r.who||'?')+ ': '+ r.words);
if(window.ssTip)ssTip(undo,{name:'Undo this change',does:'Only this one (and what was made with it). Asks first.'});
undo.addEventListener('click',()=>{if(inner)openIn=r.id;else{openRow=r.id;openIn=null;if(r.n)want();}drawChanges();const row=cList.querySelector(inner?'.hcinside .hcopts':'.hcopts');if(row)askFor({undo:r.id},row);});
line.append(undo);
}
li.append(line);
if(open){
const row=mk('div','hcopts');
if(HERE&&r.undo){const go=btn('Go to it');go.title='Selects what this changed in REAPER, scrolls to it and flashes it.';go.addEventListener('click',()=>ch({go:r.id}));row.append(go);}
if(r.apart)row.append(mk('span','dim','Made together, on several lanes: each change below has its own Undo.'));
else if(r.n)row.append(mk('span','dim','Made together: Undo takes back all of it.'));
else if(!r.undo)row.append(mk('span','dim','This kind of change (tempo, a handover, a note) isn’t undone on its own: restore the whole project to here instead.'));
row.append(...restoreButtons(row,{to:r.id}),...openButtons({to:r.id}));
if(keep===(inner?'in':'row'))row.append(ask);
li.append(row);
if(r.n){
const ul=mk('ul','hclist hcinside');
ul.setAttribute('aria-label','The '+ r.n+ ' changes in it');
ul.append(...(I?arr(I.rows).map((x)=>changeRow(x,keep,r)):[mk('li','dim','Asking Live sync…')]));
if(I&&I.more)ul.append(mk('li','dim',I.more+ (I.more===1?' older change is in it too.':' older changes are in it too.')));
li.append(ul);
}
}
return li;
}
let over=false,H=null,drawn={};
cList.addEventListener('pointerenter',(e)=>{over=e.pointerType!=='touch';});
cList.addEventListener('pointerleave',()=>{if(over){over=false;drawChanges();onState();}});
function held(was,now){
const a=arr(was.rows),b=arr(now.rows),ids=new Set(a.map((r)=>r.id)),last=b.findIndex((r)=>r.id===a[a.length- 1].id),first=b.findIndex((r)=>ids.has(r.id));
return Object.assign({},now,{rows:last<0||F.new?a:a.concat(b.slice(last+ 1)),newer:first<0?b.length:first});
}
function drawChanges(){
if(!shownC)return;
const still=(over||(!ask.hidden&&cPage.contains(ask)))&&H&&H.key===L.key&&arr(H.rows).length>0;
H=still?held(H,L):L;
if(!still)drawFilters();
const n=still?H.newer:0,now=(M.inside||{})[WIN],had=I&&I.id===openRow?I:null;
I=now&&now.id===openRow?(still&&had&&arr(had.rows).length?held(had,now):now):had;
cWait.textContent=n?n+ (n===1?' new change':' new changes')+ ' came in: shown at the top once '+ (over?'the mouse is off the list.':'you’ve answered.'):'';
cWarm.textContent=M.warm?'Reading older changes: '+ (M.warm.read||0).toLocaleString()+ ' of '+ (M.warm.total||0).toLocaleString()+ ' so far…':'';
const rows=arr(H.rows),sigs=rows.map((r)=>JSON.stringify(r)),base=JSON.stringify([openRow,openIn,I,F.new,M.driver]),n0=(drawn.sigs||[]).length;
const same=drawn.base===base&&drawn.sigs.every((s,i)=>s===sigs[i])&&(!F.new||n0===sigs.length);
drawn={base,sigs};
if(same)cList.append(...rows.slice(n0).map((r)=>changeRow(r,false)));else drawRows(rows);
const filtered=F.who||F.kind>1||F.track||F.text||F.new;
cMore.textContent=L.more?L.more+ (L.more===1?' older change matches':' older changes match')+ ' too: narrow the filters to see them.'
:(L.rows&&!M.warm&&!rows.length?(filtered?'Nothing matches.':'Nothing has happened in this room yet: every change anyone makes shows here, with a way back.'):'');
drawAsk();
cSaid.textContent=saidNow();
}
const drawAsk=()=>{if(L.rows||M.warm)cAsk.replaceChildren();else ssTabs.asking(cAsk,'this song’s changes');};
const saidNow=()=>(M.wait&&!M.wait.q?M.wait.words:M.said)||'';
function drawFilters(){
const people=[['','Everyone'],...namesOf(arr(M.users)).map((n,i)=>[M.users[i],n])],psig=JSON.stringify(people);
if(fWho.dataset.sig!==psig){
fWho.dataset.sig=psig;
fWho.replaceChildren(...people.map(([v,t])=>{const b=btn(t);b.value=v;return b;}));
}
for(const b of fWho.children)b.setAttribute('aria-pressed',String(b.value===F.who));
options(fKind,arr(M.kinds).slice(1).map((k,i)=>[i+ 2,k]),[1,arr(M.kinds)[0]||'Every kind'],F.kind);
options(fTrack,arr(M.tracks).map((t)=>[t,t]),['','Every track'],F.track);
const left=(ssTabs.topics.news||{}).left||0;
fNew.disabled=!left&&!F.new;
fNewT.nodeValue=left?' New ('+ left+ (left===1?' thing)':' things)'):' New';
fNewL.title=left?'Only what the others changed that you haven’t seen yet':'Nothing new: you’ve seen everything the others changed.';
nShow.hidden=!(HERE&&F.new&&left);
nAll.hidden=!(F.new&&left);
}
function drawRows(rows){
const keep=keepAsk(cPage)&&(ask.closest('.hcinside')?'in':'row');
if(F.new&&rows.length){
const by=new Map();
for(const r of rows){const w=nameOf(r.who||'?');if(!by.has(w))by.set(w,[]);by.get(w).push(r);}
const out=[];
for(const[w,rs]of by){
out.push(mk('li','hcgroup',w+ ': '+ rs.length+ (rs.length===1?' change':' changes')));
for(const r of rs)out.push(changeRow(r,keep));
}
cList.replaceChildren(...out);
}else cList.replaceChildren(...rows.map((r)=>changeRow(r,keep)));
}
const vPage=mk('section','sspage hversions');
vPage.setAttribute('aria-label','Versions');
const vName=mk('input'),vKeep=mk('input'),vSave=btn('Save this version','btn primary');
vName.type='text';vName.maxLength=80;vName.placeholder='name this version (e.g. “chorus with double guitars”)';
vName.setAttribute('aria-label','Name of the version');
vKeep.type='checkbox';
const vKeepL=mk('label','hhopt');
vKeepL.append(vKeep,document.createTextNode(' Never clear out'));
vKeepL.title='It’s never cleared out to save room, and the project goes to your cloud drive too if you use it.';
const vRow=mk('div','hcfilters');
vRow.append(vName,vSave,vKeepL);
const vBefore=btn('Open it as it was before StudioSync');
vBefore.title='Opens the copy saved when this project was first published, in a new tab in REAPER (it isn’t shared).';
vBefore.hidden=true;
const vList=mk('ul','hclist'),vAuto=mk('details'),vAutoN=mk('summary'),vAutoList=mk('ul','hclist'),kBox=mk('div','hckept');
vAuto.append(vAutoN,vAutoList);
const vSaid=said();
const vRecap=mk('details','hcrecap');
vRecap.hidden=true;
const vMore=mk('details'),vMoreP=mk('p','dim','To render, compare mixes or save a template, go to '),vMixes=mk('a','','Mixes');
vMixes.href='#history/mixes';
vMoreP.append(vMixes,'.');
vMore.append(mk('summary','','More'),vBefore,vMoreP);
vPage.append(mk('h2','','Versions'),vRecap,vRow,vSaid,vList,vAuto,kBox,vMore);
vSave.addEventListener('click',()=>{ch({save:{label:vName.value.trim(),keep:vKeep.checked}});vName.value='';});
vBefore.addEventListener('click',()=>ch({before:true}));
let openVer=null;
function drawVersions(){
if(!shownV)return;
vBefore.hidden=!(HERE&&M.before);
const rc=M.recap;
vRecap.hidden=!rc;
if(rc&&vRecap.dataset.sig!==JSON.stringify(rc)){
vRecap.dataset.sig=JSON.stringify(rc);
const ul=mk('ul');
for(const l of arr(rc.lines)){const li=mk('li',String(l).startsWith('  ')?'hcsub':'',String(l).trim());ul.append(li);}
vRecap.replaceChildren(mk('summary','','Last session: '+ when(rc.t)+ ' (as '+ (rc.by||'?')+ ' saw it)'),ul);
}
const keep=keepAsk(vPage);
const verRow=(v)=>{
const li=mk('li','hcrow'+ (v.keep?' hcback':''));
const head=btn('','hchead');
head.setAttribute('aria-expanded',String(openVer===v.file));
head.append(mk('span','hctime',when(v.t)),mk('b','',(v.by||'?')+ ': '),
mk('span','',(v.label||v.file)+ (v.keep?' (never cleared out)':'')+ (v.behind?' · saved while still catching up: restores by time':'')+ (v.takes?' · '+ v.takes+ ' takes':'')));
head.addEventListener('click',()=>{dropAsk();openVer=openVer===v.file?null:v.file;drawVersions();});
li.append(head);
if(openVer===v.file){
const row=mk('div','hcopts');
row.append(...restoreButtons(row,{file:v.file},v.old),...openButtons({file:v.file},v.old));
if(keep&&ask.parentNode!==vPage)row.append(ask);
li.append(row);
}
return li;
};
const mine=arr(M.versions).filter((v)=>v.named),auto=arr(M.versions).filter((v)=>!v.named);
vList.replaceChildren(...(mine.length?mine.map(verRow):[mk('li','dim','None yet. Save one before you try something, to come back to it.')]));
vAutoList.replaceChildren(...auto.map(verRow));
vAutoN.textContent='Saved automatically ('+ auto.length+ ')';
vAuto.hidden=!auto.length;
kBox.replaceChildren();
if(arr(M.kept).length){
kBox.append(mk('h3','','Your automation that wasn’t shared'),mk('p','dim','Someone else had the track when you changed it.'));
for(const k of M.kept){
const row=mk('div','hcopts');
const back=btn('Put mine back'),go=btn('Discard');
back.disabled=!k.here;
back.title=k.here?'Puts your automation back on the track; if it’s yours to change now, it goes to the others like any change.':'Its track isn’t in this project.';
back.addEventListener('click',()=>ch({putback:k.id}));
go.addEventListener('click',()=>askFor({letgo:k.id},vPage));
row.append(mk('span','',k.name+ ' · '+ when(k.t)+ (k.back?' · put back':'')),back,go);
kBox.append(row);
}
}
vSaid.textContent=saidNow();
}
const mPage=mk('section','sspage hmixes');
mPage.setAttribute('aria-label','Mixes');
const mx=(o,project)=>act({mixes:o,...project});
const bRender=btn('Mix','btn primary'),bStems=btn('Stems'),bDry=btn('Dry stems');
bRender.title='The whole project as your master has it: 24-bit WAV, with a safety limiter.';
bStems.title='One file per shared track, all starting together.';
const whereSel=mk('select'),eachSel=mk('select'),selBox=mk('input'),selL=mk('label','hhopt'),whereNote=mk('p','dim hsnote');
if(HERE)whereSel.append(new Option('On this computer','here'));
whereSel.append(new Option('On a free computer','free'));
whereSel.setAttribute('aria-label','Where to render');
eachSel.append(new Option('A stem for each track','track'),new Option('A stem for each folder','folder'));
eachSel.setAttribute('aria-label','What each stem holds');
selBox.type='checkbox';
selL.append(selBox,document.createTextNode(' Time selection only'));
const bLine=mk('p','dim');
const bPrac=btn('Make practice mixes'),bPracNo=btn('Cancel'),pracLine=mk('p','dim');
pracLine.setAttribute('role','status');
const bCredits=btn('Credits draft'),tName=mk('input'),bTemplate=btn('Save as studio template'),bCopy=btn('Save a copy outside the studio');
const wavBox=mk('input'),wavL=mk('label','hhopt');
tName.type='text';tName.maxLength=80;tName.placeholder='template name';
tName.setAttribute('aria-label','Template name');
wavBox.type='checkbox';
wavL.append(wavBox,document.createTextNode(' With WAV files'));
bCredits.title='Who started which tracks, recorded which takes and made which changes: a draft to agree the splits on, written to the shared folder (credits.txt).';
bTemplate.title='This project’s tracks, routing, plug-ins, colours and tempo, without its recordings: everyone in the studio can start a new project from it.';
bCopy.title='A plain REAPER project in a folder you pick, with every file it uses, that opens anywhere with no StudioSync. Nothing in the studio changes.';
const abA=mk('select'),abB=mk('select'),playA=btn('Play A'),playB=btn('Play B'),abStop=btn('Stop'),abPos=mk('span','hswhen');
abA.setAttribute('aria-label','Mix A');
abB.setAttribute('aria-label','Mix B');
const abNote=mk('p','dim'),mList=mk('ul','hclist'),sList=mk('ul','hclist');
const mSaid=said();
const row=(here,...els)=>{const d=mk('div','hcfilters');d.append(...els);if(here&&!HERE)d.hidden=true;return d;};
const abBox=row(true,abA,abB,playA,playB,abStop,abPos);
const rvMix=mk('select'),rvMake=btn('Make a client link'),rvNote=mk('p','dim'),rvList=mk('ul','hclist');
rvMix.setAttribute('aria-label','The mix the client hears');
rvMake.title='A folder in the studio’s cloud copy with this mix, the studio’s notes and a comments file, for someone outside the studio to listen and comment. You share that folder from the cloud service; their comments come into Notes here.';
const rvBox=row(true,rvMix,rvMake);
rvMake.addEventListener('click',()=>{if(rvMix.value)mx({review:{make:rvMix.value}});else mSaid.textContent='Pick the mix the client hears.';});
const cardOf=(title,...els)=>{const c=mk('section','card'),h=mk('h3','',title);c.setAttribute('aria-label',title);c.append(h,...els);return c;};
const rvCard=cardOf('Client review links',rvNote,rvBox,rvList);
const freeRow=row(false,eachSel,selL);
const cards=mk('div','sscards');
mPage.append(mk('h2','','Rendered audio mixes'),mSaid,cards);
cards.append(
cardOf('Render',row(false,bRender,bStems,bDry,whereSel),freeRow,whereNote,bLine),
cardOf('Practice mixes',mk('p','dim hsnote','For everyone with claimed parts: a mix without their own tracks, and one with everyone. They show on the phone’s Record page and the listening page.'),
row(false,bPrac,bPracNo),pracLine),
cardOf('Finishing up',row(false,bCredits),row(false,tName,bTemplate),row(true,bCopy,wavL)),
cardOf('Compare two mixes (A/B)',abNote,abBox),rvCard,
cardOf('Every mix',mList),cardOf('Stems',sList));
const drawWhere=()=>{
const free=whereSel.value==='free';
freeRow.hidden=!free;
bDry.disabled=free;
bDry.title=free?'Only on the computer you work on, for now.':'The same, without each track’s effects (instruments still play): what a mixer usually asks for.';
whereNote.textContent=free?'A computer nobody is using does it in the background. It never touches anyone’s session.'+ (HERE?'':' Dry stems: on the studio’s computer.')
:'Opens REAPER’s Render window with everything set: you press Render.';
};
whereSel.addEventListener('change',drawWhere);
drawWhere();
const free=(what,o)=>mx(whereSel.value==='free'?{bounce:{what,sel:selBox.checked}}:o);
bRender.addEventListener('click',()=>free('mix',{render:true}));
bStems.addEventListener('click',()=>free(eachSel.value,{stems:{dry:false}}));
bDry.addEventListener('click',()=>mx({stems:{dry:true}}));
bPrac.addEventListener('click',async()=>{
const p=X.practice||{},who=arr(p.people);
if(!p.n)return mx({practice:{start:true}});
const project=ssAsk.project();
if(await ssAsk.confirm('Make '+ p.n+ ' practice mix'+ (p.n>1?'es':'')+ ' for '+ who.length+ (who.length>1?' people':' person')+ ' ('+ who.join(', ')+ ')? Older ones are replaced.',{yes:'Make the practice mixes',danger:true}))mx({practice:{start:true}},project);
});
bPracNo.addEventListener('click',()=>mx({practice:{cancel:true}}));
bCredits.addEventListener('click',()=>mx({credits:true}));
bTemplate.addEventListener('click',()=>{if(!tName.value.trim()){mSaid.textContent='Give the template a name.';return;}mx({template:{name:tName.value.trim()}});});
bCopy.addEventListener('click',()=>mx({copy:{wav:wavBox.checked}}));
playA.addEventListener('click',()=>mx({ab:{play:'a',a:abA.value,b:abB.value}}));
playB.addEventListener('click',()=>mx({ab:{play:'b',a:abA.value,b:abB.value}}));
abStop.addEventListener('click',()=>mx({ab:{stop:true}}));
function drawMixes(){
if(!shownM)return;
const mixes=arr(X.mixes),ab=X.ab||{};
for(const[sel,cur,dflt]of[[abA,ab.a,mixes[1]],[abB,ab.b,mixes[0]]])options(sel,mixes.map((m)=>[m.name,m.name]),['','(pick a mix)'],sel.value||cur||(dflt&&dflt.name)||'');
abBox.hidden=!(HERE&&X.sws&&mixes.length>=2);
abNote.textContent=!HERE?'A/B plays through REAPER on the studio’s computer: compare there.':!X.sws?'Comparing mixes needs SWS (Extensions > ReaPack, or sws-extension.org).'
:mixes.length<2?'Render the mix at least twice to compare two.':'Each plays at the same loudness, from where the other was, through REAPER.';
playA.setAttribute('aria-pressed',String(ab.play==='a'&&!!ab.on));
playB.setAttribute('aria-pressed',String(ab.play==='b'&&!!ab.on));
abPos.textContent=ab.play?mmss(ab.pos)+ (ab.len?' / '+ mmss(ab.len):''):'';
bLine.textContent=X.bounce||'';
const pr=X.practice||{};
bPrac.disabled=!!pr.making;
bPracNo.hidden=!pr.making;
pracLine.textContent=pr.text||'';
const rv=X.review||{};
rvCard.hidden=HERE&&!X.review;
options(rvMix,mixes.map((m)=>[m.name,m.name]),['','(the mix the client hears)'],rvMix.value||'');
rvBox.hidden=!(HERE&&rv.cloud&&mixes.length);
rvNote.textContent=!HERE?'Client links are made and checked on the studio’s computer.':!X.review?'':!rv.cloud?'A client link lives in the studio’s cloud folder, and this computer has none (Settings > This computer > Cloud copy).'
:!mixes.length?'No mixes yet: render one first.':'';
rvList.replaceChildren(...arr(rv.links).map((l)=>{
const li=mk('li','hcrow');
li.append(mk('span','',l.mix+ ', by '+ nameOf(l.by)+ ', '+ l.from+ ' '));
if(HERE){
const of=btn('Open folder'),look=btn('Look for comments');
of.addEventListener('click',()=>mx({review:{open:l.name}}));
look.disabled=!l.mine;
look.title=l.mine?'Brings the client’s new comments into Notes':nameOf(l.by)+ ' made this link: their StudioSync brings its comments in.';
look.addEventListener('click',()=>mx({review:{check:l.name}}));
li.append(of,look);
}
return li;
}));
if(X.review&&!arr(rv.links).length)rvList.append(mk('li','dim','None yet.'));
const line=(r)=>{const li=mk('li','hcrow');li.append(mk('span','hctime',when(r.t)),mk('b','',nameOf(r.who||'?')+ ': '),mk('span','',r.name));return li;};
mList.replaceChildren(...(mixes.length?mixes.map(line):[mk('li','dim','No mixes yet.')]));
sList.replaceChildren(...(arr(X.stems).length?X.stems.map(line):[mk('li','dim','No stems yet.')]));
mSaid.textContent=X.said||'';
}
const wantM=()=>{if(shownM&&!unseen())mx({want:true});};
setInterval(()=>{want();wantM();},10000);
document.addEventListener('visibilitychange',()=>{want();wantM();});
addEventListener('ss-shrunk',()=>{want();wantM();});
const saveAny=btn('Save a version…');
saveAny.hidden=true;
if(window.ssShell)ssShell.fold(saveAny,'Save a version…');
function freeName(){
const day=new Date().toLocaleDateString('en-US',{weekday:'long'}),has=(n)=>arr(M.versions).some((v)=>v.label===n);
return['Before ','After '].map((w)=>w+ day+ '’s session').find((n)=>!has(n))||day+ ' '+ new Date().toTimeString().slice(0,5);
}
async function askSave(){
const project=ssAsk.project();
if(ssTabs.route()!=='history/versions')ssTabs.go('history/versions');
for(let i=0;i<10&&!M.versions;i++)await new Promise((r)=>setTimeout(r,100));
const name=freeName(),said=await ssAsk.prompt('Name this version',name,{yes:'Save this version'});
if(said!=null)ch({save:{label:said.trim()||name}},project);
}
saveAny.addEventListener('click',askSave);
const nBox=mk('section','ssnew'),nWords=mk('div','ssnewwords'),nBtns=mk('div','ssnewbtns');
nBox.setAttribute('aria-label','What’s new');
nWords.setAttribute('role','status');
nBox.hidden=true;
const news=(text,o,does,cls)=>{const b=btn(text,cls);newAct(b,o);if(window.ssTip)ssTip(b,{does});nBtns.append(b);return b;};
const nGo=news('Show me',{show:true},'Goes to the first one in REAPER: scrolls to it, selects it and flashes it.','btn primary');
const nPrev=news('Previous',{step:-1},'Back to the one before, in REAPER.'),nNext=news('Next',{step:1},'On to the next one you haven’t seen, in REAPER.','btn primary');
news('Mark all as seen',{all:true},'For you only: nothing changes for the others.');
news('Hide',{fold:true},'Folds this away. What’s new stays in History > Changes.','btn quiet');
nBox.append(nWords,nBtns);
const nTop=document.querySelector('.ssbody');
if(nTop&&!(window.ssEnv||{}).pop)nTop.before(nBox);
let N=null;
function drawNews(){
const lines=N.at?[N.said||N.at+ ' of '+ N.n+ ': '+ N.who+ ' '+ N.what+ '.']:arr(N.card).concat(N.said||[]);
nBox.hidden=!lines.length;
if(nWords.textContent!==lines.join(''))nWords.replaceChildren(...lines.map((l)=>mk('p','',l)));
nGo.hidden=!HERE||!!N.at;
nPrev.hidden=nNext.hidden=!HERE||!N.at;
nPrev.disabled=!(N.at>1);
nNext.disabled=!N.left;
}
let navSeen=null;
function navVersion(n){
if(!n||n.id===navSeen||typeof n.version!=='string')return;
navSeen=n.id;
const E=window.ssEnv||{};
if(E.where!=='reaper'||E.pop||Math.abs(Date.now()/ 1000- n.at)>(n.version==='new'?20:5))return;
if(n.version==='new'){askSave();return;}
openVer=n.version;
if(arr(M.versions).some((v)=>v.file===openVer&&!v.named))vAuto.open=true;
drawVersions();
const row=[...vPage.querySelectorAll('.hchead')].find((h)=>h.getAttribute('aria-expanded')==='true');
if(row)row.scrollIntoView({block:'center'});
}
function onState(){
const T=ssTabs.topics;
navVersion(T.nav);
if(shownC&&!L.rows)drawAsk();
saveAny.hidden=!((T.env||{}).front||{}).shared;
if(T.news&&T.news!==N&&!over){
N=T.news;drawNews();drawChanges();}
if(T.hchanges&&T.hchanges!==M){
const l=arr(T.hchanges.lists)[((T.hchanges.win||{})[WIN]||0)- 1];
if(T.hchanges.key!==M.key)H=null;
if(l||T.hchanges.key!==M.key)L=l||{};
M=T.hchanges;drawChanges();drawVersions();showAsk();
}
if(T.hmixes&&T.hmixes!==X){X=T.hmixes;drawMixes();}
}
ssTabs.sub('history','changes','Changes',cPage,(on)=>{shownC=on;over=false;if(on){want();drawChanges();}else if(!shownV)ch({want:false,win:WIN});});
ssTabs.sub('history','versions','Versions',vPage,(on)=>{shownV=on;if(on){want();drawVersions();}else if(!shownC)ch({want:false,win:WIN});});
ssTabs.sub('history','mixes','Mixes',mPage,(on)=>{shownM=on;if(on){wantM();drawMixes();}});
addEventListener('ss-state',onState);
addEventListener('ss-tabs',onState);
addEventListener('ss-profiles',()=>{drawn={};drawChanges();drawMixes();});
onState();
})();
