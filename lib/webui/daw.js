'use strict';
(()=>{
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const arr=(x)=>(Array.isArray(x)?x:[]);
const clamp=(v,a,z)=>Math.max(a,Math.min(z,v));
const namesOf=(us)=>(window.ssProfiles?ssProfiles.names(us):us);
const PEAK={};
'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_'.split('').forEach((c,i)=>{PEAK[c]=i/ 63;});
const KIND={a:'added an item',c:'changed an item',d:'deleted something',r:'brought something back',t:'changed the track',
f:'changed plug-ins',e:'changed automation or settings',m:'changed tempo or markers'};
const page=mk('div','song');
page.id='song';
page.hidden=true;
page.innerHTML=
'<div class="dbar" inert>'+
'<button type="button" class="dplay" aria-label="Play together"></button>'+
'<button type="button" class="dstop" aria-label="Stop together"></button>'+
'<span class="dtime" aria-live="off"></span>'+
'<button type="button" class="dmoreb" aria-expanded="false">Tools</button>'+
'<label class="dskip"><input type="checkbox"> Skip selection</label>'+
'<label class="dfollow">Watch <select aria-label="Watch a collaborator"></select></label>'+
'<button type="button" class="dfit">Fit</button>'+
'<button type="button" class="dhistb" aria-pressed="false">Changes on the timeline</button>'+
'<button type="button" class="dq quiet" aria-expanded="false" aria-controls="dhelp" aria-label="About the Arrange view"></button>'+
'</div>'+
'<div class="dhelp" id="dhelp" hidden>'+
'<p>View: a click selects, a drag scrolls, the wheel zooms. Nothing changes. Edit, top left: your changes go to everyone. It goes back to View after 5 minutes without an edit, and each time the Project tab opens.</p>'+
'<p>Play together starts everyone from your edit cursor after a bar’s count-in. Skip selection jumps over the time selection on every computer, as REAPER’s Play (skip time selection).</p>'+
'<p>Watch keeps the view on the play cursor, on this REAPER’s view, or on a collaborator’s. Changes on the timeline shows saved versions and who changed what, over the tracks.</p>'+
'<p>Keyboard: Tab to the tracks, then Up and Down for another track, Left and Right for another item on it.</p>'+
'<p>Add note pins a note at the cursor for everyone, until someone ticks it Done. Click a note to open or collapse it, drag it to move it. Hold the microphone beside it to say one instead, and let go to send it.</p>'+
'<p>Draw: draw over the tracks for everyone in the room. A drawing stays on its place in the song.</p></div>'+
'<div class="dhist" hidden><canvas class="dstrip" height="36" aria-label="When things changed: saved versions and changes over time"></canvas>'+
'<div class="dlegend"></div><div class="dvers"><ol></ol><div class="ddetail"></div></div></div>'+
'<div class="dwrap"><canvas class="dcv" tabindex="0" role="application" aria-label="Tracks and items. Up and Down: another track. Left and Right: another item on it."></canvas><div class="dtip" hidden></div>'+
'<div class="dstate state" hidden role="status"><p></p><span class="later"></span><button type="button"></button></div></div>'+
'<div class="dmsg dim" role="status"></div>';
const q=(s)=>page.querySelector(s);
const cv=q('.dcv'),wrap=q('.dwrap'),tip=q('.dtip'),msg=q('.dmsg'),sel=q('.dfollow select');
const strip=q('.dstrip'),histBox=q('.dhist'),histBtn=q('.dhistb'),vlist=q('.dvers ol'),detail=q('.ddetail');
const moreB=q('.dmoreb');
moreB.addEventListener('click',()=>{const on=page.classList.toggle('dmoreon');moreB.setAttribute('aria-expanded',String(on));});
q('.dplay').append(ssIcon('play'));q('.dstop').append(ssIcon('stop'));q('.dq').append(ssIcon('help'));
ssTip(q('.dskip'),{name:'Skip selection',does:'Play together jumps over the time selection on every computer'});
ssTip(q('.dfollow'),{name:'Watch',does:'Keep the view on the play cursor, this REAPER or a collaborator'});
ssTip(q('.dfit'),{name:'Fit',does:'Zoom out to the whole project'});
ssTip(histBtn,{name:'Changes on the timeline',does:'Saved versions and who changed what, over the tracks'});
q('.dq').addEventListener('click',(e)=>{const h=q('.dhelp');h.hidden=!h.hidden;e.currentTarget.setAttribute('aria-expanded',String(!h.hidden));});
const ctx=cv.getContext('2d');
let onSong=false;
function showPage(song){
onSong=song;
if(song){want();resize();}else pins.clear();
}
const EDITS=['edit','note','auto','send'];
let editing=false,editAt=0;
function act(o,el){
const k=EDITS.find((n)=>o[n]&&typeof o[n]==='object');
if(k){
if(!editing)return Promise.reject(new Error('View'));
o=Object.assign({},o,{[k]:Object.assign({},o[k],{edit:true})},!('showing'in o)&&head&&head.showing?{showing:head.showing}:{});
editAt=performance.now();
}else if(o.look)o=Object.assign({showing:undefined},o);
return ssTabs.act('daw',o,el);
}
let histOn=false;
function want(){if(onSong&&!document.hidden)act({want:true,history:histOn||undefined,watch:watched()}).catch(()=>{});}
setInterval(want,10000);
document.addEventListener('visibilitychange',want);
const T={};
let engine=false,head=null,lanes=[],cur=null,curAt=0,hist=null,songEnd=10;
function model(){
head=T.daw&&T.daw.key?T.daw:null;
lanes=[];
if(!head)return;
songEnd=Math.max(10,head.len||0);
for(let k=0;k<(head.chunks||0);k++){
const c=T['dawc'+ k];
if(!c||c.key!==head.key||c.gone)continue;
arr(c.tr).forEach((items,j)=>{
lanes[c.from+ j]=arr(items);
for(const it of arr(items))songEnd=Math.max(songEnd,it.p+ it.l);
});
}
layout();
}
function take(s,seed){
const t=s.topics||{};
engine=!!s.engine;
let song=false;
for(const k in t){
if(seed&&k in T)continue;
T[k]=t[k];
if(k==='daw'||/^dawc\d+$/.test(k))song=true;
}
if(song){const first=!head;model();if(first&&head)fit();dirty=true;roCheck();}
if(t.dawdrag||(song&&drags.size))receiveDrags(t.dawdrag,song);
if(t.dawptr){
pins.receive(T.dawptr);
if(Object.keys(t).length===1)return;
}
if(!seed)edTake(t,song);
if(t.dawsend||t.daw)renderSends();
if(t.dawcur){cur=t.dawcur;curAt=performance.now();followView();followList();}
if(t.dawhist){hist=t.dawhist;histPanel();dirty=true;}
bar();
draw();
}
addEventListener('ss-state',(e)=>take(e.detail||{},false));
addEventListener('ss-profiles',()=>{pins.clear();pins.layout();followList();if(hist)histPanel();draw();});
fetch('api/state').then((r)=>r.json()).then((s)=>take(s,true)).catch(()=>{});
let x0=0,pps=20,y0=0,W=300,H=200,dirty=true,follow='off';
const off=document.createElement('canvas'),octx=off.getContext('2d');
const narrow=()=>W<480;
const HEAD=()=>(narrow()?64:140),TOP=34,LANE=()=>(narrow()?30:40);
const xOf=(t)=>HEAD()+ (t- x0)*pps;
const X={};
let tops=[0];
let hk=0;
function laneH(i){
const h=hk&&head&&head.tracks[i]&&head.tracks[i].h;
return h?clamp(Math.round(h*hk),16,LANE()*4):LANE();
}
function itemBox(i,it){
const y=laneY(i),h=laneH(i),tr=head&&head.tracks[i],nl=(tr&&tr.nl)||1,r=it&&it.ln<nl?it.ln||0:0;
return nl>1?[y+ 1+ r*(h- 2)/ nl,(h- 2)/ nl]:[y+ 2,h- 4];
}
function layout(){
const n=head?head.tracks.length:0;
const hs=head?head.tracks.map((t)=>t&&t.h).filter((h)=>h>0).sort((a,z)=>a- z):[];
hk=hs.length?LANE()/ hs[hs.length>>1]:0;
tops=[0];
for(let i=0;i<n;i++)tops[i+ 1]=tops[i]+ laneH(i)+ (X.extra?X.extra(i):0);
}
const laneY=(i)=>TOP+ (i<tops.length?tops[i]:tops[tops.length- 1]+ (i- tops.length+ 1)*LANE())- y0;
function trackAt(y){
const c=y- TOP+ y0,n=tops.length- 1;
if(c<0)return-1;
if(c>=tops[n])return n;
let lo=0,hi=n- 1;
while(lo<hi){const m=(lo+ hi+ 1)>>1;if(tops[m]<=c)lo=m;else hi=m- 1;}
return lo;
}
function clampView(){
const span=W- HEAD();
pps=clamp(pps,span/ (songEnd*4),4000);
x0=clamp(x0,-span/ pps*0.5,songEnd);
y0=clamp(y0,0,Math.max(0,tops[tops.length- 1]- (H- TOP)+ 8));
}
function fit(){x0=0;pps=(W- HEAD())/ (songEnd*1.02);y0=0;clampView();dirty=true;}
function resize(){
const r=wrap.getBoundingClientRect(),dpr=window.devicePixelRatio||1;
if(r.width<10||r.height<10)return;
const was=W- HEAD();
W=r.width;H=r.height;
for(const c of[cv,off]){c.width=Math.round(W*dpr);c.height=Math.round(H*dpr);}
cv.style.width=W+ 'px';cv.style.height=H+ 'px';
ctx.setTransform(dpr,0,0,dpr,0,0);octx.setTransform(dpr,0,0,dpr,0,0);
if(was>0)pps*=(W- HEAD())/ was;
clampView();
dirty=true;
draw();
}
new ResizeObserver(()=>{if(onSong)resize();}).observe(wrap);
new MutationObserver(()=>{dirty=true;draw();drawStrip();}).observe(document.documentElement,{attributes:true,attributeFilter:['data-theme']});
matchMedia('(prefers-color-scheme: dark)').addEventListener('change',()=>{dirty=true;draw();drawStrip();});
function barAt(t){
const b=arr(head&&head.bars);
let lo=0,hi=b.length- 1;
if(!b.length||t<b[0])return-1;
while(lo<hi){const m=(lo+ hi+ 1)>>1;if(b[m]<=t)lo=m;else hi=m- 1;}
return lo;
}
function sigAt(bar){let s=[0,4,4];for(const x of arr(head&&head.sigs)){if(x[0]<=bar)s=x;else break;}return s;}
function barLen(i){const b=head.bars;return i+ 1<b.length?b[i+ 1]- b[i]:(i>0?b[i]- b[i- 1]:2);}
function mmss(t){const neg=t<0;t=Math.abs(t);const m=Math.floor(t/ 60),s=t- m*60;return(neg?'-':'')+ m+ ':'+ (s<10?'0':'')+ s.toFixed(1);}
const timeRuler=()=>!!head&&[0,3,4,5,8].includes(head.rf);
const pad2=(n)=>(n<10?'0':'')+ n;
function tfmt(t,short){
const rf=head?head.rf:0,v=t+ ((head&&head.to)||0),fps=(head&&head.fps)||30;
if(rf===3)return short?String(+v.toFixed(3)):v.toFixed(3);
if(rf===4)return String(Math.round(v*((head&&head.sr)||48000)));
if(rf===8)return String(Math.floor(v*fps+ 1e-6));
if(rf===5){
const a=Math.abs(v),s=Math.floor(a+ 1e-9),f=Math.floor((a- s)*fps+ 1e-6);
return(v<0?'-':'')+ Math.floor(s/ 3600)+ ':'+ pad2(Math.floor(s/ 60)%60)+ ':'+ pad2(s%60)+ ':'+ pad2(f);
}
const m=mmss(v);
return short?m.replace(/\.0$/,''):m;
}
function where(t){
let i=head?barAt(t):-1;
if(i<0||timeRuler())return tfmt(Math.max(0,t));
const len=barLen(i),num=sigAt(i)[1];
let into=t- head.bars[i];
if(i===head.bars.length- 1){const k=Math.floor(into/ len+ 1e-6);i+=k;into=Math.max(0,into- k*len);}
const bb=(i+ 1)+ '.'+ (Math.floor(into/ (len/ num))+ 1);
return head.rf===2?bb:bb+ '  '+ tfmt(t);
}
function playPos(){
if(!cur||!cur.play)return null;
const p=cur.play;
return p.on?p.pos+ (performance.now()- curAt)/ 1000*(p.rate||1):null;
}
let C={};
function colours(){
const cs=getComputedStyle(document.documentElement),v=(n)=>cs.getPropertyValue(n).trim();
C={bg:v('--bg'),panel:v('--panel'),text:v('--text'),dim:v('--dim'),line:v('--line'),accent:v('--accent'),rec:v('--rec'),play:v('--play')};
}
function personCol(name,given){
if(given)return given;
let h=0;
for(const ch of String(name))h=(h*31+ ch.charCodeAt(0))>>>0;
return'hsl('+ (h%360)+ ',65%,55%)';
}
function drawSong(g){
colours();
const head_w=HEAD();
g.fillStyle=C.bg;g.fillRect(0,0,W,H);
if(!head)return;
layout();
const t0=x0,t1=x0+ (W- head_w)/ pps;
const first=clamp(trackAt(TOP),0,head.tracks.length- 1),last=Math.min(head.tracks.length- 1,trackAt(H));
for(let i=first;i<=last;i++){
if(i%2){g.fillStyle=C.panel;g.globalAlpha=0.5;g.fillRect(head_w,laneY(i),W- head_w,laneH(i));g.globalAlpha=1;}
}
const bars=arr(head.bars);
let from=Math.max(0,barAt(t0)),labelEvery=1;
const bl=bars.length>1?barLen(from)*pps:100;
while(bl*labelEvery<34)labelEvery*=2;
g.font='12px system-ui, sans-serif';
for(let i=from;i<bars.length&&bars[i]<=t1;i++){
const x=xOf(bars[i]),len=barLen(i),s=sigAt(i),num=s[1],den=s[2];
g.fillStyle=C.line;g.fillRect(Math.round(x),TOP,1,H- TOP);
const beat=len/ num;
if(beat*pps>=10){
g.globalAlpha=0.45;
for(let k=1;k<num;k++)g.fillRect(Math.round(x+ k*beat*pps),TOP,1,H- TOP);
const qn=num*4/ den,per=head.grid>0?qn/ (head.grid*4):0,step=per>0?len/ per:0;
if(step>0&&step*pps>=8&&Math.abs(per- num)>1e-6){
g.globalAlpha=0.2;
for(let k=1;k<per;k++)g.fillRect(Math.round(x+ k*step*pps),TOP,1,H- TOP);
}
g.globalAlpha=1;
}
if(i%labelEvery===0){g.fillStyle=C.dim;g.fillText(String(i+ 1),x+ 3,12);}
}
for(let i=first;i<=last;i++){
const tr=head.tracks[i]||{};
arr(lanes[i]).forEach((it,j)=>{if(!(ovr&&ovr.lane===i&&ovr.idx===j)){const[y,h]=itemBox(i,it);drawItem(g,it,tr,y,h,it.p,it.p+ it.l);}});
}
edItems(g,first,last);
if(X.drawAuto)for(let i=first;i<=last;i++)if(X.extra(i))X.drawAuto(g,i,laneY(i)+ laneH(i),'body');
if(histOn&&hist)drawHistory(g);
g.fillStyle=C.panel;g.fillRect(0,TOP,head_w,H- TOP);
g.fillStyle=C.line;g.fillRect(head_w- 1,TOP,1,H- TOP);
g.font='12px system-ui, sans-serif';
for(let i=first;i<=last;i++){
const tr=head.tracks[i]||{},y=laneY(i),lh=laneH(i);
g.fillStyle=tr.c||C.line;g.fillRect(0,y+ 1,4,lh- 2);
const ind=6+ Math.min(tr.d||0,6)*(narrow()?4:8);
g.fillStyle=tr.m?C.dim:C.text;
g.save();g.beginPath();g.rect(ind,y,head_w- ind- (narrow()?14:30),lh);g.clip();
g.fillText((tr.f?'▾ ':'')+ (tr.n||'Track '+ (i+ 1)),ind,y+ lh/ 2+ 4);g.restore();
let bx=head_w- 4;
if(tr.s){bx-=12;g.fillStyle='#e8c547';g.fillText('S',bx,y+ lh/ 2+ 4);}
if(tr.m){bx-=12;g.fillStyle=C.rec;g.fillText('M',bx,y+ lh/ 2+ 4);}
if(tr.e){bx-=12;g.fillStyle=X.isOpen&&X.isOpen(i)?C.accent:C.dim;g.fillText('A',bx,y+ lh/ 2+ 4);}
g.fillStyle=C.line;g.fillRect(0,y+ lh- 1,head_w,1);
if(X.drawAuto&&X.extra(i))X.drawAuto(g,i,y+ lh,'head');
}
g.fillStyle=C.panel;g.fillRect(0,0,W,TOP);
g.fillStyle=C.line;g.fillRect(0,TOP- 1,W,1);
g.font='12px system-ui, sans-serif';
const tick=(x,label)=>{if(x>=head_w){g.fillStyle=C.dim;g.fillText(label,x+ 3,12);g.fillRect(Math.round(x),0,1,16);}};
if(timeRuler()){
const gap=head.rf===4||head.rf===5?80:50,st=[1,2,5,10,15,30,60,120,300,600,1800,3600,7200].find((v)=>v*pps>=gap)||14400;
for(let v=Math.max(0,Math.floor(t0/ st)*st);v<=t1;v+=st)tick(xOf(v),tfmt(v,true));
}else for(let i=from;i<bars.length&&bars[i]<=t1;i++)if(i%labelEvery===0)tick(xOf(bars[i]),String(i+ 1));
for(const m0 of arr(head.markers)){
const m=edMarker(m0),x=xOf(m.p);
if(m.e!=null){
const xz=xOf(m.e);
if(xz<head_w||x>W)continue;
g.globalAlpha=0.45;g.fillStyle=m.c||C.accent;g.fillRect(Math.max(head_w,x),17,Math.min(W,xz)- Math.max(head_w,x),15);g.globalAlpha=1;
if(m.n){g.fillStyle=C.text;g.save();g.beginPath();g.rect(Math.max(head_w,x),17,Math.max(0,Math.min(W,xz)- Math.max(head_w,x)- 2),15);g.clip();g.fillText(m.n,Math.max(head_w,x)+ 3,29);g.restore();}
}else if(x>=head_w&&x<=W){
g.fillStyle=m.c||C.rec;g.fillRect(Math.round(x),17,2,15);
if(m.n){g.fillStyle=C.text;g.fillText(m.n,x+ 4,29);}
}
}
edMarkSel(g);
g.fillStyle=C.panel;g.fillRect(0,0,head_w,TOP);
g.fillStyle=C.dim;g.fillText(head.tracks.length+ ' tracks',6,12);
}
function drawItem(g,it,tr,y,h,a,z){
const head_w=HEAD(),t0=x0,t1=x0+ (W- head_w)/ pps;
if(a>t1||z<t0)return;
const xa=Math.max(head_w,xOf(a)),xz=Math.min(W,xOf(z));
if(xz- xa<0.5)return;
const col=it.c||tr.c||C.dim,cut=a!==it.p||z!==it.p+ it.l,dim=it.m||tr.m||it.lo;
const opacity=it.previewOpacity??1;
g.globalAlpha=opacity*(dim?0.15:0.35);g.fillStyle=col;g.fillRect(xa,y,xz- xa,h);
g.globalAlpha=opacity*(dim?0.35:0.9);g.strokeStyle=col;g.strokeRect(xa+ 0.5,y+ 0.5,xz- xa- 1,h- 1);
g.fillStyle=C.text;g.globalAlpha=opacity*(dim?0.3:0.75);
if(cut){g.save();g.beginPath();g.rect(xa,y,xz- xa,h);g.clip();}
const tk=takeRows(it,h);
if(tk)drawTakes(g,it,tk,col,y,h,xa,xz,dim);
else{
if(it.v&&window.ssVideo&&window.ssVideo.draw(g,it,xOf(it.p),y,it.l*pps,h,xa,xz)){g.fillStyle=C.text;g.globalAlpha*=0.5;}
if(it.x)drawNotes(g,it,y,h);
else if(it.k)drawPeaks(g,it,y,h,xa,xz);
}
if(cut)g.restore();
drawFades(g,it,y,h,a,z,xa,xz);
if(!tk&&it.n&&xz- xa>44&&h>18){g.globalAlpha=opacity*0.8;g.save();g.beginPath();g.rect(xa,y,xz- xa- 2,h);g.clip();g.fillText(it.n,xa+ 3,y+ 11);g.restore();}
g.globalAlpha=1;
}
function takeRows(it,h){const tk=arr(it.tk);return head&&head.tl&&tk.length>1&&h/ tk.length>=10?tk:null;}
function drawTakes(g,it,tk,col,y,h,xa,xz,dim){
const rh=h/ tk.length,base=dim?0.3:0.75,opacity=it.previewOpacity??1;
tk.forEach((t,k)=>{
const ry=y+ k*rh,on=k===(it.ta||0),one=Object.assign({},it,{k:t.k,x:t.x,nt:t.nt});
if(on){g.globalAlpha=opacity*0.2;g.fillStyle=t.c||col;g.fillRect(xa,ry,xz- xa,rh);}
if(k){g.globalAlpha=opacity*0.6;g.fillStyle=col;g.fillRect(xa,Math.round(ry),xz- xa,1);}
g.fillStyle=C.text;g.globalAlpha=opacity*base*(on?1:0.45);
if(t.x)drawNotes(g,one,ry,rh);else if(t.k)drawPeaks(g,one,ry,rh,xa,xz);
if(t.n&&xz- xa>44&&rh>=13){g.globalAlpha=opacity*(on?0.85:0.5);g.save();g.beginPath();g.rect(xa,ry,xz- xa- 2,rh);g.clip();g.fillText(t.n,xa+ 3,ry+ Math.min(11,rh- 2));g.restore();}
});
}
function fadeGain(shape,u){
u=clamp(u,0,1);
switch(shape){
case 1:return 1- (1- u)*(1- u);
case 2:return u*u;
case 3:return 1- Math.pow(1- u,4);
case 4:return Math.pow(u,4);
case 5:return(1- Math.cos(Math.PI*u))/ 2;
case 6:return u<0.5?4*u*u*u:1- 4*Math.pow(1- u,3);
default:return u;
}
}
function drawFades(g,it,y,h,a,z,xa,xz){
const fi=it.fi||0,fo=it.fo||0;
if(!fi&&!fo&&!(selI&&selItem()===it))return;
const opacity=it.previewOpacity??1;
g.save();g.beginPath();g.rect(xa,y,xz- xa,h);g.clip();
g.fillStyle=C.bg;g.strokeStyle=C.text;
for(const side of[0,1]){
const len=side?fo:fi;
if(!len)continue;
const xs=side?xOf(z- len):xOf(a),xe=side?xOf(z):xOf(a+ len),shape=(side?it.fos:it.fis)||0;
const n=clamp(Math.ceil((xe- xs)/ 3),2,64),pts=[];
for(let k=0;k<=n;k++){const u=k/ n;pts.push([xs+ (xe- xs)*u,y+ h- h*fadeGain(shape,side?1- u:u)]);}
g.globalAlpha=opacity*0.55;g.beginPath();g.moveTo(xs,y);for(const[px,py]of pts)g.lineTo(px,py);g.lineTo(xe,y);g.closePath();g.fill();
g.globalAlpha=opacity*0.8;g.beginPath();pts.forEach(([px,py],k)=>(k?g.lineTo(px,py):g.moveTo(px,py)));g.stroke();
}
g.restore();
if(selI&&selItem()===it){
g.fillStyle=C.accent;g.globalAlpha=1;
for(const hx of[xOf(a+ fi),xOf(z- fo)])if(hx>=HEAD()&&hx<=W)g.fillRect(hx- 3,y,7,7);
}
g.globalAlpha=1;
}
function drawPeaks(g,it,y,h,xa,xz,left=xOf(it.p),scale=pps){
const k=it.k,n=k.length,colW=it.l*scale/ n,mid=y+ h/ 2;
const stride=Math.max(1,Math.floor(1/ colW));
for(let i=Math.max(0,Math.floor((xa- left)/ colW));i<n;i+=stride){
const x=left+ i*colW;
if(x>xz)break;
let v=0;
for(let j=i;j<i+ stride&&j<n;j++)v=Math.max(v,PEAK[k[j]]||0);
const a=v*(h/ 2- 2);
if(a>=0.5)g.fillRect(x,mid- a,Math.max(1,colW*stride- (colW>3?1:0)),a*2);
}
}
function drawNotes(g,it,y,h,left=xOf(it.p),scale=pps,edge=HEAD(),right=W){
const nt=arr(it.nt);
if(!nt.length)return;
let lo=127,hi=0;
for(let i=2;i<nt.length;i+=3){lo=Math.min(lo,nt[i]);hi=Math.max(hi,nt[i]);}
const span=Math.max(12,hi- lo+ 1),nh=Math.max(1,Math.min(4,(h- 4)/ span)),base=y+ h- 2- (h- 4- span*nh)/ 2;
for(let i=0;i+ 2<nt.length;i+=3){
const x=left+ nt[i]/ 1000*scale;
if(x>right)break;
g.fillRect(Math.max(edge,x),base- (nt[i+ 2]- lo+ 1)*nh,Math.max(1,nt[i+ 1]/ 1000*scale),nh);
}
}
const stEl=q('.dstate');
let stKey=null;
function paintState(){
const k=head?(head.tracks.length?'':'empty'):!engine?'off':'wait';
if(k===stKey)return;
stKey=k;
stEl.hidden=!k;
q('.dbar').inert=!head;
if(!k)return;
const[p,later,b]=stEl.children;
stEl.className='dstate state '+ (k==='off'?'offline':'loading');
b.hidden=k==='empty';
if(k==='empty'){stEl.className='dstate state';p.textContent='No tracks yet. Add one in REAPER and it shows here, for everyone in the project.';later.textContent='';return;}
p.textContent=k==='off'?'Live sync isn’t running on this computer, so the project can’t be shown.':'Loading the project…';
later.textContent=k==='off'?'':'Still nothing? Check that the project is open in REAPER and Live sync is on.';
b.textContent=k==='off'?'Open Health':'Ask again';
}
stEl.querySelector('button').addEventListener('click',()=>{if(stKey==='off')ssTabs.go('health');else want();});
let frame=0;
const drags=new Map();
function receiveDrags(packet,song=!packet){
const now=performance.now();
if(!head||packet&&packet.key!==head.key){drags.clear();return;}
const present=packet&&new Set();
for(const c of arr(packet&&packet.clips)){
if(!head.tracks[c.lane])continue;
present.add(c.id);
const d=drags.get(c.id)||{};
if(d.clip&&JSON.stringify(c)===JSON.stringify(d.clip))continue;
d.clip=c;
d.key=head.key;
d.start=now;
d.from=d.pos;
d.back=null;
d.fade=null;
drags.set(c.id,d);
}
const wanted=new Map();
for(const[id,d]of drags){
if(d.key!==head.key||!head.tracks[d.clip.lane]){drags.delete(id);continue;}
if(d.clip.g&&(song||!d.real))wanted.set(d.clip.g,null);
}
if(wanted.size)lanes.forEach((items,i)=>{
for(const it of items)if(wanted.has(it.g))wanted.set(it.g,{it,i});
});
for(const d of drags.values()){
const c=d.clip,real=wanted.has(c.g)?wanted.get(c.g):d.real;
d.real=real;
d.landed=false;
if(real){
const{it,i}=real;
if(!d.from)d.from=[it.p,it.l,i];
d.landed=i===c.lane&&Math.abs(it.p- c.p)<.001&&Math.abs(it.l- c.l)<.001&&
Math.abs((it.fi||0)- c.fi)<.001&&Math.abs((it.fo||0)- c.fo)<.001&&
Math.abs((it.gain??c.localGain??1)- c.gain)<=1e-6;
}
if(present)d.withdraw=present.has(c.id)?null:d.withdraw??now+ (c.g&&c.phase==='end'?300:0);
if(c.phase==='cancel'||c.phase==='end'&&d.landed)
d.fade??=Math.max(now,d.start+ 120);
}
}
function drawDrags(now){
ctx.save();
ctx.beginPath();ctx.rect(HEAD(),TOP,W- HEAD(),H- TOP);ctx.clip();
for(const[id,d]of drags){
const c=d.clip,real=d.real,item=real?real.it:{};
if(!d.fade&&now- d.start>=(c.phase==='move'?4000:3000)){
d.from=d.pos;d.start=now;d.fade=now+ 120;
if(real)d.back=[item.p,item.l,real.i];
}
const fade=d.fade??d.withdraw;
const alpha=fade==null?1:clamp(1- (now- fade)/ 100,0,1);
if(!alpha){drags.delete(id);continue;}
const to=d.back||[c.p,c.l,c.lane],k=clamp((now- d.start)/ 120,0,1);
d.pos=to.map((v,i)=>d.from?d.from[i]+ k*(v- d.from[i]):v);
const[p,l,lane]=d.pos,lo=Math.floor(lane),hi=Math.ceil(lane);
const[y,h]=itemBox(lo,item).map((v,i)=>v+ (lane- lo)*(itemBox(hi,item)[i]- v));
const height=head.tracks[c.last]?Math.max(h,laneY(c.last)+ laneH(c.last)- y- 2):h;
if(real&&!d.landed){
const[top,high]=itemBox(real.i,item);
ctx.fillStyle=C.panel;ctx.globalAlpha=.7*alpha;
ctx.fillRect(xOf(item.p),top,item.l*pps,high);
}
const person=arr(cur&&cur.people).find((v)=>v.user===c.user);
const col=personCol(c.user,person&&person.col);
const picture={...item,p,l,c:col,fi:c.fi,fo:c.fo,previewOpacity:alpha};
drawItem(ctx,picture,{},y,height,p,p+ l);
if(c.gain!==1){
ctx.globalAlpha=alpha;
ctx.fillStyle=col;ctx.fillRect(xOf(p),y+ height*(1- clamp(c.gain/ 2,0,1)),l*pps,1);
}
}
ctx.restore();
if(drags.size)frame=requestAnimationFrame(draw);
}
function draw(){
cancelAnimationFrame(frame);
if(!onSong)return;
if(dirty){drawSong(octx);dirty=false;pins.layout();}
ctx.clearRect(0,0,W,H);
ctx.drawImage(off,0,0,W,H);
if(drags.size)drawDrags(performance.now());
if(X.over)X.over();
paintState();
if(!sayUntil)ssTabs.text(msg,head&&!engine?'Live sync isn’t running on this computer: this is the last copy seen.':arr(cur&&cur.people).filter((p)=>p.ed).map((p)=>namesOf([p.user])[0]+ ' is editing '+ p.ed).join(' · '));
if(!head||!cur)return;
const head_w=HEAD();
ctx.font='12px system-ui, sans-serif';
const marks=[];
for(const p of arr(cur.people))if(p.cur!=null)marks.push([p.cur,personCol(p.user,p.col),namesOf([p.user])[0]]);
for(const[t,col,who]of marks){
const x=xOf(t);
if(x<head_w||x>W)continue;
ctx.fillStyle=col;ctx.globalAlpha=0.9;ctx.fillRect(Math.round(x),TOP,1,H- TOP);
ctx.globalAlpha=1;ctx.fillRect(Math.round(x)- 3,0,7,4);
const tw=ctx.measureText(who).width;
ctx.fillStyle=C.panel;ctx.fillRect(x+ 2,TOP- 13,tw+ 4,12);
ctx.fillStyle=col;ctx.fillText(who,x+ 4,TOP- 3);
}
if(cur.me&&cur.me.cur!=null){
const x=Math.round(xOf(cur.me.cur));
if(x>=head_w&&x<=W){
ctx.fillStyle=C.text;ctx.globalAlpha=0.9;ctx.fillRect(x,0,1,H);ctx.globalAlpha=1;
ctx.beginPath();ctx.moveTo(x- 5,0);ctx.lineTo(x+ 6,0);ctx.lineTo(x+ 0.5,7);ctx.closePath();ctx.fill();
}
}
const pp=playPos();
if(pp!=null){
const x=xOf(pp);
if(x>=head_w&&x<=W){ctx.fillStyle=cur.play.rec?C.rec:C.play;ctx.fillRect(Math.round(x)- 1,0,2,H);}
if(follow==='play'&&(x>W- 20||x<head_w)){x0=pp- (W- head_w)*0.05/ pps;clampView();dirty=true;}
bar();
if(!drags.size)frame=requestAnimationFrame(draw);
}
}
const pins=(()=>{
const nodes=new Map(),stamp=new Map(),overlay=mk('div','dpins');
wrap.append(overlay);
let packet,mouse,timer;
function clear(){
for(const o of nodes.values())o.el.remove();
nodes.clear();
clearTimeout(timer);
}
function create(p){
const el=mk('div','dpin'),pill=mk('span','dpill'),av=window.ssProfiles?ssProfiles.avatar(p.user,26):mk('span','av');
const name=window.ssProfiles?ssProfiles.bare(p.user):p.user;
const words=name.match(/[a-z0-9\u0080-\u{10ffff}]+/giu)||['?'];
const ini=(words[1]?Array.from(words[0])[0]+ Array.from(words[1])[0]:Array.from(words[0]).slice(0,2).join('')).replace(/[a-z]/g,c=>c.toUpperCase());
const pic=!!av.querySelector('img');
if(!pic){av.textContent=ini;av.style.color='inherit';}
const first=name.trim().split(/\s+/)[0]||'?';
const chars=typeof Intl.Segmenter==='function'?Array.from(new Intl.Segmenter().segment(first),x=>x.segment):Array.from(first);
pill.textContent=chars.length>14?chars.slice(0,13).join('')+ '…':first;
pill.dir='auto';
el.setAttribute('aria-hidden','true');
el.innerHTML='<svg width="36" height="36" viewBox="0 0 36 36"><path d="M.7 .7L18 1.6A16.4 16.4 0 1 1 1.6 18Z"/></svg>';
el.append(pill,av);
overlay.append(el);
return{el,pill,ini,pic,w:pill.offsetWidth};
}
function names(){
const count=new Map(),r=mouse&&wrap.getBoundingClientRect();
for(const o of nodes.values())if(!o.pic)count.set(o.ini,(count.get(o.ini)||0)+ 1);
for(const o of nodes.values()){
const near=mouse&&Math.hypot(mouse.clientX- r.left- o.x,mouse.clientY- r.top- o.y)<=40;
const show=o.named||(packet.mode==='auto'&&(near||(!o.pic&&count.get(o.ini)>1)));
o.pill.classList.toggle('shown',!!show);
}
}
function layout(){
if(!packet||!onSong||document.hidden)return;
const live=new Set(),now=performance.now();
let next=Infinity;
if(head&&packet.key===head.key)for(const p of arr(packet.list)){
const expiry=stamp.get(p.user)?.expiry||0;
if(now>=expiry)continue;
const x=p.panel!=null?p.panel*HEAD():xOf(p.time);
const y=p.lane!=null?laneY(p.lane)+ p.y*laneH(p.lane):TOP+ p.y*(H- TOP);
if(x<(p.panel!=null?0:HEAD())||x>=W||y<TOP||y>=H)continue;
live.add(p.user);
next=Math.min(next,expiry);
let o=nodes.get(p.user);
if(!o){o=create(p);nodes.set(p.user,o);}
const col=(window.ssProfiles&&ssProfiles.colour(p.user))||p.col||C.accent;
if(col!==o.col){
o.col=col;
o.el.style.setProperty('--person',col);
const rgb=parseInt(col.slice(1),16);
const linear=c=>{c=(c&255)/ 255;return c<=0.04045?c/ 12.92:((c+ 0.055)/ 1.055)**2.4;};
const l=0.2126*linear(rgb>>16)+ 0.7152*linear(rgb>>8)+ 0.0722*linear(rgb);
o.el.style.setProperty('--cursor-ink',l>0.179?'#000':'#fff');
}
if(o.order!==p.order){o.order=p.order;o.el.style.zIndex=String(p.order);}
o.el.style.transform='translate3d('+ x+ 'px,'+ y+ 'px,0)';
o.x=x;o.y=y;o.named=p.named;
const left=x+ 37+ o.w>W;
o.pill.style.left=clamp(left?-o.w- 2:37,-x,W- x- o.w)+ 'px';
o.pill.style.top=clamp(y+ 40>H?-24:7,-y,H- y- 22)+ 'px';
o.pill.classList.toggle('left',left);
}
for(const[user,o]of nodes)if(!live.has(user)){o.el.remove();nodes.delete(user);}
clearTimeout(timer);
if(nodes.size){names();timer=setTimeout(layout,next- now+ 1);}
}
function receive(data){
if(packet&&packet.key!==data.key){clear();stamp.clear();}
packet=data;
const seen=new Set();
for(const p of arr(data.list)){
seen.add(p.user);
if(stamp.get(p.user)?.at!==p.at)stamp.set(p.user,{at:p.at,expiry:performance.now()+ 4000});
}
for(const u of stamp.keys())if(!seen.has(u))stamp.delete(u);
layout();
}
wrap.addEventListener('pointermove',e=>{
mouse={clientX:e.clientX,clientY:e.clientY};
if(nodes.size)names();
});
wrap.addEventListener('pointerleave',()=>{mouse=null;if(nodes.size)names();});
document.addEventListener('visibilitychange',()=>document.hidden?clear():layout());
return{receive,layout,clear};
})();
let pick=-1;
function inPick(t){
if(pick<0||!hist)return true;
const v=hist.versions,a=pick>0?v[pick- 1].t:-Infinity;
return t>a&&t<=v[pick].t;
}
function userCol(u){return personCol(hist.users[u],hist.cols[u]);}
function drawHistory(g){
const head_w=HEAD();
for(const d of arr(hist.dots)){
const[t,lane,u,,pos]=d,chosen=inPick(t);
const x=pos===false?head_w+ 5:xOf(pos),y=lane<0?24:laneY(lane)+ laneH(lane)/ 2;
if(x<head_w||x>W||y<(lane<0?0:TOP)||y>H)continue;
g.globalAlpha=chosen?0.95:0.15;g.fillStyle=userCol(u);
g.beginPath();g.arc(x,y,chosen&&pick>=0?4:3,0,Math.PI*2);g.fill();
}
g.globalAlpha=1;
for(const n of arr(hist.notes)){
if(n.pos==null||(X.noted&&X.noted(n.id)))continue;
const x=xOf(n.pos),y=n.lane==null?24:laneY(n.lane)+ 4;
if(x<head_w||x>W)continue;
g.fillStyle=userCol(n.u);g.fillRect(x- 5,y- 5,10,8);g.beginPath();g.moveTo(x- 2,y+ 3);g.lineTo(x,y+ 6);g.lineTo(x+ 2,y+ 3);g.fill();
}
}
function drawStrip(){
if(!hist||histBox.hidden)return;
const r=strip.getBoundingClientRect(),dpr=window.devicePixelRatio||1,w=r.width,h=36;
strip.width=Math.round(w*dpr);strip.height=Math.round(h*dpr);
const g=strip.getContext('2d');
g.setTransform(dpr,0,0,dpr,0,0);
colours();
g.fillStyle=C.panel;g.fillRect(0,0,w,h);
const ts=arr(hist.dots).map((d)=>d[0]).concat(arr(hist.versions).map((v)=>v.t));
if(!ts.length)return;
const a=Math.min(...ts),z=Math.max(...ts,a+ 60),X=(t)=>8+ (t- a)/ (z- a)*(w- 16);
strip._x=X;
if(pick>=0){
const v=hist.versions;
g.fillStyle=C.accent;g.globalAlpha=0.18;
const xa=pick>0?X(v[pick- 1].t):0;
g.fillRect(xa,0,X(v[pick].t)- xa,h);g.globalAlpha=1;
}
for(const d of arr(hist.dots)){g.fillStyle=userCol(d[2]);g.fillRect(Math.round(X(d[0])),14,1,14);}
arr(hist.versions).forEach((v,i)=>{
const x=X(v.t);
g.fillStyle=i===pick?C.accent:C.text;g.fillRect(Math.round(x),2,2,h- 4);
g.beginPath();g.moveTo(x+ 1,2);g.lineTo(x+ 7,6);g.lineTo(x+ 1,10);g.fill();
});
}
strip.addEventListener('click',(e)=>{
if(!hist||!strip._x)return;
const x=e.clientX- strip.getBoundingClientRect().left;
let best=-1,bd=14;
arr(hist.versions).forEach((v,i)=>{const d=Math.abs(strip._x(v.t)- x);if(d<bd){bd=d;best=i;}});
choose(best);
});
const when=(t)=>new Date(t*1000).toLocaleString([],{month:'short',day:'numeric',hour:'2-digit',minute:'2-digit'});
function histPanel(){
if(!hist)return;
if(pick>=arr(hist.versions).length)pick=-1;
const lg=q('.dlegend');
lg.replaceChildren();
namesOf(arr(hist.users)).forEach((name,u)=>{const s=mk('span','who',name);s.style.setProperty('--c',userCol(u));lg.append(s);});
vlist.replaceChildren();
const vs=arr(hist.versions);
for(let i=vs.length- 1;i>=0;i--){
const v=vs[i],li=mk('li'),b=mk('button',i===pick?'on':'');
b.type='button';
b.append(mk('span','vl',v.label+ (v.keep?' (kept)':'')),mk('span','dim',' '+ (v.by?namesOf([v.by])[0]+ ', ':'')+ when(v.t)));
b.addEventListener('click',()=>choose(i===pick?-1:i));
li.append(b);
vlist.append(li);
}
if(!vs.length)vlist.append(mk('li','dim','No saved versions yet. Every handover saves one.'));
details();
drawStrip();
}
function choose(i){pick=i;histPanel();dirty=true;draw();}
function details(){
detail.replaceChildren();
if(pick<0||!hist){detail.append(mk('p','dim','Pick a saved version to see what changed since the one before it.'));return;}
const v=hist.versions[pick],prev=pick>0?hist.versions[pick- 1]:null;
const ds=arr(hist.dots).filter((d)=>inPick(d[0]));
detail.append(mk('h3','',v.label),mk('p','dim',(prev?'Since “'+ prev.label+ '” ('+ when(prev.t)+ ')':'Everything before it')+ ': '+
ds.length+ ' change'+ (ds.length===1?'':'s')+ (v.behind?'. Saved while catching up: it restores by time.':'')));
const by={};
for(const d of ds){const k=hist.users[d[2]]+ ' on '+ (d[1]>=0&&head&&head.tracks[d[1]]?head.tracks[d[1]].n||'a track':'the project');by[k]=(by[k]||0)+ 1;}
const ul=mk('ul','dsum');
Object.keys(by).sort((a,z)=>by[z]- by[a]).slice(0,12).forEach((k)=>ul.append(mk('li','',by[k]+ ' × '+ k)));
detail.append(ul);
const lines=mk('ol','dlines');
ds.slice(-30).reverse().forEach((d)=>lines.append(mk('li','',words(d))));
if(ds.length)detail.append(lines);
const b=mk('button','drestore primary','Restore this…');
b.type='button';
ssTip(b,{name:'Restore this',does:'Opens it under History > Versions, which asks before anything changes'});
b.addEventListener('click',()=>act({restore:v.f},b).then(()=>say('Opened under History > Versions: confirm there.')).catch(()=>{}));
detail.append(b);
}
function words(d){
const[t,lane,u,k,pos]=d;
const on=lane>=0&&head&&head.tracks[lane]?' on '+ (head.tracks[lane].n||'a track'):'';
return hist.users[u]+ ' '+ (KIND[k]||'changed something')+ on+ (pos!==false?' at '+ where(pos):'')+ ' · '+ when(t);
}
histBtn.addEventListener('click',()=>{
histOn=!histOn;
histBtn.setAttribute('aria-pressed',String(histOn));
histBox.hidden=!histOn;
want();
if(histOn)histPanel();
resize();
});
const playB=q('.dplay'),stopB=q('.dstop'),timeEl=q('.dtime');
let sayUntil=0,barWhy=null;
function say(t){msg.textContent=t;sayUntil=performance.now()+ 5000;}
function bar(){
const may=!!(head&&head.may),ok=engine&&!!head;
playB.disabled=stopB.disabled=!(ok&&may);
const why=!ok?'Live sync isn’t running on this computer':may?'':'Only whoever is in control starts and stops in this room';
if(why!==barWhy){
barWhy=why;
ssTip(playB,{name:'Play together',does:'Everyone starts from your edit cursor, after a bar’s count-in',why});
ssTip(stopB,{name:'Stop together',does:'Stops playback on every computer',why});
}
const pp=playPos();
ssTabs.text(timeEl,head?where(pp!=null?pp:cur&&cur.me?cur.me.cur||0:0):'');
timeEl.classList.toggle('rec',!!(cur&&cur.play&&cur.play.rec));
}
playB.addEventListener('click',()=>act({play:'start',skip:q('.dskip input').checked},playB).then(()=>say('Play together sent: everyone starts in a few seconds.')).catch(()=>{}));
stopB.addEventListener('click',()=>act({play:'stop'},stopB).then(()=>say('Stop together sent.')).catch(()=>{}));
q('.dfit').addEventListener('click',()=>{setFollow('off');fit();draw();});
function followList(){
const users=arr(cur&&cur.people).map((p)=>p.user),want=['off','play','me'].concat(users);
const words=['Nobody','Play cursor','This REAPER'].concat(namesOf(users).map((n)=>'Watch '+ n));
const have=Array.from(sel.options).map((o)=>o.value+ '\t'+ o.textContent);
if(want.map((v,i)=>v+ '\t'+ words[i]).join('\n')===have.join('\n'))return;
sel.replaceChildren(...want.map((v,i)=>{const o=mk('option','',words[i]);o.value=v;return o;}));
sel.value=want.includes(follow)?follow:'off';
}
function watched(){return follow==='off'||follow==='play'||follow==='me'?'':follow;}
function setFollow(v){const was=watched();follow=v;if(sel.value!==v)sel.value=v;if(watched()!==was)want();followView();}
sel.addEventListener('change',()=>setFollow(sel.value));
followList();
function followView(){
if(!cur||follow==='off'||follow==='play')return;
const p=follow==='me'?cur.me:arr(cur.people).find((x)=>x.user===follow);
const v=p&&p.view;
if(!v||!(v[1]>v[0])){if(p&&!v)say('Watching '+ namesOf([follow])[0]+ ': their view arrives once their StudioSync sends it.');return;}
x0=v[0];pps=(W- HEAD())/ (v[1]- v[0]);
if(p.top!=null&&p.top>=0&&p.top<tops.length)y0=tops[p.top];
clampView();dirty=true;
}
const pts=new Map();
let pinch=null,tapAt=0,moved=false;
function zoomAt(px,f){
const t=x0+ (px- HEAD())/ pps;
pps*=f;clampView();
x0=t- (px- HEAD())/ pps;clampView();
dirty=true;
}
function manual(){if(follow!=='off'&&follow!=='play')setFollow('off');}
cv.addEventListener('pointerdown',(e)=>{
cv.setPointerCapture(e.pointerId);
pts.set(e.pointerId,{x:e.offsetX,y:e.offsetY,x0:e.offsetX,y0:e.offsetY});
moved=false;
if(pts.size===2){const[a,b]=[...pts.values()];pinch={d:Math.hypot(a.x- b.x,a.y- b.y),mx:(a.x+ b.x)/ 2};}
edDown(e);
});
cv.addEventListener('pointermove',(e)=>{
const p=pts.get(e.pointerId);
if(!p){edHover(e);hover(e);return;}
const dx=e.offsetX- p.x,dy=e.offsetY- p.y;
p.x=e.offsetX;p.y=e.offsetY;
if(Math.hypot(p.x- p.x0,p.y- p.y0)>6)moved=true;
if(edMove(e))return;
if(pts.size===1&&moved){x0-=dx/ pps;y0-=dy;manual();clampView();dirty=true;draw();}
else if(pts.size===2&&pinch){
const[a,b]=[...pts.values()],d=Math.hypot(a.x- b.x,a.y- b.y),mx=(a.x+ b.x)/ 2;
if(pinch.d>10)zoomAt(mx,d/ pinch.d);
x0-=(mx- pinch.mx)/ pps;clampView();
pinch={d,mx};manual();dirty=true;draw();
}
});
const up=(e)=>{
const was=pts.get(e.pointerId);
pts.delete(e.pointerId);
if(pts.size<2)pinch=null;
if(edUp(e,was))return;
if(was&&!moved&&pts.size===0){
const now=performance.now();
if(now- tapAt<300){
const h=itemAt(e.offsetX,e.offsetY,e.pointerType!=='mouse');
if(e.offsetX<HEAD()){}
else if(editing&&X.autoAdd&&X.autoAdd(e.offsetX,e.offsetY)){}
else if(h&&h.it.x&&X.openMidi)X.openMidi(h);
else{setFollow('off');fit();draw();}
}else hover(e,true);
tapAt=now;
}
};
cv.addEventListener('pointerup',up);
cv.addEventListener('pointercancel',up);
cv.addEventListener('wheel',(e)=>{
e.preventDefault();
const k=e.deltaMode===1?16:e.deltaMode===2?H:1;
if(e.ctrlKey||e.metaKey)zoomAt(e.offsetX,Math.exp(-e.deltaY*k*0.0025));
else if(e.shiftKey)x0+=e.deltaY*k/ pps;
else{x0+=e.deltaX*k/ pps;y0+=e.deltaY*k;}
manual();clampView();dirty=true;draw();
},{passive:false});
cv.addEventListener('pointerleave',()=>{if(!pts.size)tip.hidden=true;});
function hover(e,tap){
if(!histOn||!hist||!head){tip.hidden=true;return;}
const x=e.offsetX,y=e.offsetY;
let best=null,bd=tap?14:8;
for(const n of arr(hist.notes)){
if(n.pos==null||(X.noted&&X.noted(n.id)))continue;
const nx=xOf(n.pos),ny=n.lane==null?24:laneY(n.lane)+ 4,d=Math.hypot(nx- x,ny- y);
if(d<bd){bd=d;best=hist.users[n.u]+ (n.client?' (from '+ n.client+ ')':'')+ ' · '+ when(n.t)+ '\n'+ n.text;}
}
for(const dd of arr(hist.dots)){
if(!inPick(dd[0]))continue;
const dx=dd[4]===false?HEAD()+ 5:xOf(dd[4]),dy=dd[1]<0?24:laneY(dd[1])+ laneH(dd[1])/ 2,d=Math.hypot(dx- x,dy- y);
if(d<bd){bd=d;best=words(dd);}
}
if(!best){tip.hidden=true;return;}
tip.textContent=best;
tip.hidden=false;
tip.style.left=Math.min(x+ 12,W- 220)+ 'px';
tip.style.top=Math.min(y+ 12,H- 60)+ 'px';
}
let selI=null;
let selM=null;
let grab=null;
let ovr=null;
let ovrM=null;
let pend=null;
let lp=null,lpFired=false,seq=0;
const ebar=mk('div','dedit'),esel=mk('span','esel dim');
esel.setAttribute('role','status');
const eb=(text,title)=>{const b=mk('button','',text);b.type='button';b.title=title;return b;};
const bSplit=eb('Split','Split the selected item at the edit cursor (the play cursor while playing), as REAPER’s S');
const bMute=eb('Mute','Mute or unmute the selected item');
const colIn=mk('input','ecol');
colIn.type='color';colIn.title='The selected item’s colour';colIn.setAttribute('aria-label','Item colour');
const bNoCol=eb('No colour','The selected item takes its track’s colour again');
const bAddM=eb('+ Marker','A marker at the edit cursor (the play cursor while playing), as REAPER’s M');
const bAddR=eb('+ Region','A region over the selected item, or a bar from the edit cursor');
const bName=eb('Rename','Rename the selected marker or region');
const shapeSel=(side)=>{
const s=mk('select','eshape');
s.title='The selected item’s fade '+ side+ ' shape (REAPER’s types 1 to 7; drag the square at the item’s top corner for its length)';
s.setAttribute('aria-label','Fade '+ side+ ' shape');
for(let i=0;i<7;i++){const o=mk('option','','Fade '+ side+ ': type '+ (i+ 1)+ (i?'':' (linear)'));o.value=String(i);s.append(o);}
return s;
};
const fadeIn=shapeSel('in'),fadeOut=shapeSel('out');
const bSends=eb('Sends','The selected item’s track’s sends: level, pan, mute, add and remove (or right-click or long-press a track’s name)');
const bPiano=eb('Piano roll','Open the selected MIDI item’s notes (or double-click it)');
const bDel=eb('Delete','Delete the selected item, marker or region, as REAPER’s Delete (Ctrl+Z in REAPER takes it back)');
const bTell=eb('','');
bTell.hidden=true;
const tellOf=(it)=>{const on=!((ssTabs.topics.tell||{}).asked||[]).includes(it.w);return{on,text:on?'Tell me when it’s here':'Don’t tell me'};};
const tellPress=(it,el)=>ssTabs.act('tell',{id:it.w,on:tellOf(it).on},el).catch(()=>{});
bTell.addEventListener('click',()=>{const it=selItem();if(it&&it.w)tellPress(it,bTell);});
ebar.append(esel,bTell,bSplit,bMute,colIn,bNoCol,bAddM,bAddR,bName,bPiano,fadeIn,fadeOut,bSends,bDel);
for(const b of[bSplit,bMute,colIn,bNoCol,bAddM,bAddR,bName,fadeIn,fadeOut,bDel])b.classList.add('eonly');
q('.dbar').append(ebar);
const menu=mk('div','dmenu');
menu.hidden=true;
menu.setAttribute('role','menu');
wrap.append(menu);
const timeAt=(x)=>x0+ (x- HEAD())/ pps;
const trackId=(lane)=>(head&&head.tracks[lane]?head.tracks[lane].g:undefined);
const ref=(s)=>({lane:s.lane,idx:s.idx,p:s.p,l:s.l,g:s.g,tg:s.tg});
const selOf=(h)=>({lane:h.lane,idx:h.idx,p:h.it.p,l:h.it.l,g:h.it.g,tg:h.tg});
const sameM=(m,s)=>m.i===s.i&&(m.e!=null)===s.r&&m.g===s.g;
const keyOf=(lane)=>'dawc'+ Math.floor(lane/ ((head&&head.per)||4));
const selItem=()=>(selI&&selI.idx>=0&&lanes[selI.lane]?lanes[selI.lane][selI.idx]:null);
const markerOf=(s)=>(s&&head?arr(head.markers).find((m)=>sameM(m,s)):null);
const cursorNow=()=>{const pp=playPos();return pp!=null?pp:cur&&cur.me?cur.me.cur||0:0;};
function snapT(t){
t=Math.max(0,t);
const b=arr(head&&head.bars);
if(!head||!head.snap||!b.length)return t;
const i=Math.max(0,barAt(t)),s=sigAt(i),per=head.grid>0?(s[1]*4/ s[2])/ (head.grid*4):1;
const step=per>=1?barLen(i)/ per:barLen(i);
return Math.max(0,b[i]+ Math.round((t- b[i])/ step)*step);
}
function itemAt(x,y,touch){
if(!head||y<TOP||x<HEAD())return null;
const lane=trackAt(y);
if(lane<0||y>laneY(lane)+ laneH(lane))return null;
const list=arr(lanes[lane]),rows=((head.tracks[lane]||{}).nl||1)>1;
for(let j=list.length- 1;j>=0;j--){
const it=list[j],xa=xOf(it.p),xz=xOf(it.p+ it.l),edge=touch?14:6;
if(x<xa- 1||x>xz+ 1)continue;
if(rows){const[by,bh]=itemBox(lane,it);if(y<by||y>by+ bh)continue;}
let mode=xz- xa<edge*3?'move':x- xa<edge?'trim_start':xz- x<edge?'trim_end':'move';
if(xz- xa>=30&&y- itemBox(lane,it)[0]<12){
const din=Math.abs(x- xOf(it.p+ (it.fi||0))),dout=Math.abs(x- xOf(it.p+ it.l- (it.fo||0))),reach=touch?14:7;
if(Math.min(din,dout)<=reach)mode=din<=dout?'fade_in':'fade_out';
}
return{lane,idx:j,it,mode,tg:trackId(lane)};
}
return null;
}
function markerAt(x,y,touch){
if(!head||y<15||y>TOP||x<HEAD())return null;
let best=null,bd=touch?14:8;
for(const m of arr(head.markers))if(m.i!=null&&m.e==null&&Math.abs(xOf(m.p)- x)<bd){bd=Math.abs(xOf(m.p)- x);best=m;}
return best||arr(head.markers).find((m)=>m.i!=null&&m.e!=null&&x>=xOf(m.p)&&x<=xOf(m.e))||null;
}
function select(h,m){
selI=h?selOf(h):null;
selM=m?{i:m.i,r:m.e!=null,p:m.p,g:m.g}:null;
if((h||m)&&X.autoClear)X.autoClear();
edBar();dirty=true;draw();
}
function edItems(g,first,last){
if(ovr&&ovr.tolane>=first&&ovr.tolane<=last){
let it=ovr.shift?Object.assign({},ovr.it,{p:ovr.it.p+ ovr.shift}):ovr.it;
if(ovr.fade)it=Object.assign({},it,ovr.fade==='fade_in'?{fi:ovr.to}:{fo:ovr.to});
const[y,h]=itemBox(ovr.tolane,it);
drawItem(g,it,head.tracks[ovr.tolane]||{},y,h,ovr.a,ovr.z);
}
const it=selItem(),s=ovr?{lane:ovr.tolane,a:ovr.a,z:ovr.z,it:ovr.it}:it?{lane:selI.lane,a:it.p,z:it.p+ it.l,it}:null;
if(!s||s.lane<first||s.lane>last)return;
const[by,bh]=itemBox(s.lane,s.it),sx=xOf(s.a)+ 1,sw=Math.max(2,xOf(s.z)- xOf(s.a)- 2);
g.fillStyle=C.text;g.globalAlpha=0.14;g.fillRect(sx,by,sw,bh);
g.globalAlpha=1;g.strokeStyle=C.text;g.lineWidth=1.5;
g.strokeRect(sx,by+ 0.75,sw,bh- 1.5);
g.lineWidth=1;
}
function edMarker(m){
return ovrM&&sameM(m,ovrM)?Object.assign({},m,{p:ovrM.to,e:m.e!=null?m.e+ ovrM.to- m.p:m.e}):m;
}
function edMarkSel(g){
const m0=markerOf(selM);
if(!m0)return;
const m=edMarker(m0),x=xOf(m.p);
g.strokeStyle=C.accent;g.lineWidth=2;
if(m.e!=null)g.strokeRect(Math.max(HEAD(),x),17,Math.max(2,xOf(m.e)- Math.max(HEAD(),x)),15);else g.strokeRect(x- 3,16,8,17);
g.lineWidth=1;
}
function edit(o,keys,project){
if(!editing){say(VIEW_SAY);return;}
const id='e'+ Date.now().toString(36)+ (seq++);
pend={id,keys,until:performance.now()+ 4000,sel:pend?pend.sel:selI&&Object.assign({},selI),selM:pend?pend.selM:selM&&Object.assign({},selM)};
act({edit:Object.assign({id},o),...project}).catch(()=>snapBack('couldn’t reach Live sync'));
}
function snapBack(why){
if(pend){selI=pend.sel;selM=pend.selM;}
pend=null;ovr=ovrM=null;
if(why)say('Not changed: '+ why+ '.');
edBar();dirty=true;draw();
}
function reselect(){
if(selI&&lanes[selI.lane]){
const list=lanes[selI.lane],j=list.findIndex((it)=>it.g===selI.g&&Math.abs(it.p- selI.p)<0.002&&Math.abs(it.l- selI.l)<0.002);
if(j>=0)selI=selOf({lane:selI.lane,idx:j,it:list[j],tg:trackId(selI.lane)});else if(!pend)selI=null;
}else if(selI&&!pend)selI=null;
if(selM&&!pend){const m=markerOf(selM);if(m)selM.p=m.p;else selM=null;}
}
function edTake(t,song){
const r=t.dawedit;
if(sendPend&&r&&r.id===sendPend.id){sendPend=null;if(r.why){say('Not changed: '+ r.why+ '.');renderSends(true);}}
if(pend&&r&&r.id===pend.id){if(r.why){snapBack(r.why);return;}if(r.ask)say('Asked '+ r.ask+ ' for it (they claimed it): your edit waits for their answer, and goes back if they keep it.');}
if(pend&&pend.keys.some((k)=>k in t)){pend=null;ovr=ovrM=null;dirty=true;}
if(song||!pend)reselect();
edBar();
}
setInterval(()=>{if(pend&&performance.now()>pend.until){pend=null;ovr=ovrM=null;reselect();edBar();dirty=true;draw();}},1000);
function edBar(){
const it=selItem(),m=markerOf(selM),ok=engine&&!!head,ed=ok&&editing;
for(const b of[bSplit,bMute,colIn,bNoCol])b.disabled=!(ed&&it);
bName.disabled=!(ed&&m);
bDel.disabled=!(ed&&(it||m));
bSends.disabled=!(ok&&it);
for(const s of[fadeIn,fadeOut])s.disabled=!(ed&&it);
fadeIn.value=String(it&&it.fi?it.fis||0:0);
fadeOut.value=String(it&&it.fo?it.fos||0:0);
bPiano.disabled=!(ok&&it&&it.x&&X.openMidi);
bAddM.disabled=bAddR.disabled=!ed;
ssTabs.text(bMute,it&&it.m?'Unmute':'Mute');
if(it&&it.c)colIn.value=it.c;
bTell.hidden=!(engine&&it&&it.w);
if(!bTell.hidden){
const t=tellOf(it);
ssTabs.text(bTell,t.text);
bTell.title='Still arriving: you can play it, not change it yet. '+ (t.on?'One message when it’s all here':'Press to take the ask back');
}
const tr=it&&head.tracks[selI.lane];
ssTabs.text(esel,it?(tr&&tr.n?tr.n+ ': ':'')+ (it.n||'item'):m?(m.e!=null?'Region ':'Marker ')+ (m.n||''):'');
}
const itemOp=(op,more)=>{const it=selItem();if(it)edit(Object.assign({op},ref(selI),more),[keyOf(selI.lane)]);};
function doDelete(){
if(pend||!editing)return;
const it=selItem(),m=markerOf(selM);
if(it)itemOp('delete');
else if(m)edit({op:'delete_marker',i:m.i,r:m.e!=null,p:m.p,g:m.g},['daw']);
}
bDel.addEventListener('click',doDelete);
let byKey=false;
cv.addEventListener('focus',()=>{byKey=cv.matches(':focus-visible');});
cv.addEventListener('pointerdown',()=>{byKey=false;});
cv.addEventListener('keydown',(e)=>{
const dy=e.key==='ArrowDown'?1:e.key==='ArrowUp'?-1:0,dx=e.key==='ArrowRight'?1:e.key==='ArrowLeft'?-1:0;
if(!(dx||dy)||e.ctrlKey||e.metaKey||e.altKey||e.shiftKey||!head||(window.ssEnv&&ssEnv.where==='reaper'&&!byKey))return;
e.preventDefault();
const it=selItem();
const along=(i)=>arr(lanes[i]).map((x,idx)=>({it:x,idx})).sort((a,z)=>a.it.p- z.it.p||a.idx- z.idx);
let lane=it?selI.lane:-1,to=null;
if(it&&dx){const l=along(lane);to=l[l.findIndex((x)=>x.idx===selI.idx)+ dx];}
else{
const d=it?dy:1;
for(lane+=d;lane>=0&&lane<head.tracks.length&&!arr(lanes[lane]).length;)lane+=d;
const at=it?it.p:0;
to=along(lane).reduce((a,x)=>(a&&Math.abs(a.it.p- at)<=Math.abs(x.it.p- at)?a:x),null);
}
if(!to)return;
const a=xOf(to.it.p),z=xOf(to.it.p+ to.it.l),y=laneY(lane),h=laneH(lane);
if(a<HEAD()||(z>W&&a>HEAD()+ 24)){x0=to.it.p- 24/ pps;manual();}
if(y<TOP)y0-=TOP- y;else if(y+ h>H)y0+=y+ h- H;
clampView();
select({lane,idx:to.idx,it:to.it,tg:trackId(lane)},null);
});
document.addEventListener('keydown',(e)=>{
if(!onSong||!editing||(e.key!=='Delete'&&e.key!=='Backspace')||!(selI||selM))return;
if(/^(INPUT|SELECT|TEXTAREA)$/.test((e.target&&e.target.tagName)||''))return;
const pr=document.querySelector('.proll');
if(pr&&!pr.hidden)return;
e.preventDefault();
doDelete();
});
fadeIn.addEventListener('change',()=>itemOp('fade',{side:'in',shape:+fadeIn.value}));
fadeOut.addEventListener('change',()=>itemOp('fade',{side:'out',shape:+fadeOut.value}));
bSplit.addEventListener('click',()=>itemOp('split'));
bMute.addEventListener('click',()=>{const it=selItem();if(it)itemOp('mute',{on:!it.m});});
colIn.addEventListener('change',()=>itemOp('colour',{c:colIn.value}));
bNoCol.addEventListener('click',()=>itemOp('colour',{c:''}));
function addMarker(at,region){
const it=selItem();
const a=region&&it?it.p:at,z=region&&it?it.p+ it.l:null;
let to=z;
if(region&&z==null){const i=barAt(a);to=a+ (i>=0?barLen(i):2);}
edit(region?{op:'add_marker',at:a,to,region:true,name:''}:{op:'add_marker',at:a,name:''},['daw']);
}
bAddM.addEventListener('click',()=>addMarker(cursorNow(),false));
bAddR.addEventListener('click',()=>addMarker(cursorNow(),true));
function rename(){
const m=markerOf(selM);
if(!m)return;
const project=ssAsk.project();
ssAsk.prompt(m.e!=null?'Region name':'Marker name',m.n||'',{yes:'Rename'}).then((n)=>{
if(n!=null&&n!==(m.n||''))edit({op:'rename_marker',i:m.i,r:m.e!=null,p:m.p,g:m.g,name:n},['daw'],project);
});
}
bName.addEventListener('click',rename);
bSends.addEventListener('click',()=>{if(selI)openSends(selI.lane);});
bPiano.addEventListener('click',()=>{const it=selItem();if(it&&it.x&&X.openMidi)X.openMidi({lane:selI.lane,idx:selI.idx,it});});
function closeMenu(){menu.hidden=true;}
function openMenu(x,y){
const touch=matchMedia('(pointer: coarse)').matches,m=markerAt(x,y,touch),h=m?null:itemAt(x,y,touch);
select(h,m);
menu.replaceChildren();
const add=(text,fn)=>{const b=mk('button','',text);b.type='button';b.setAttribute('role','menuitem');b.addEventListener('click',()=>{closeMenu();fn();});menu.append(b);};
if(h&&h.it.w)add(tellOf(h.it).text,()=>tellPress(h.it,bTell));
if(!editing){if(h&&h.it.x&&X.openMidi)add('Piano roll',()=>X.openMidi(h));}
else if(X.autoMenu&&X.autoMenu(x,y,add)){}
else if(h){
if(h.it.x&&X.openMidi)add('Piano roll',()=>X.openMidi(h));
add('Split at cursor',()=>itemOp('split'));
add(h.it.m?'Unmute':'Mute',()=>itemOp('mute',{on:!h.it.m}));
add('Colour…',()=>colIn.click());
if(h.it.c)add('No colour',()=>itemOp('colour',{c:''}));
add('Region over it',()=>addMarker(h.it.p,true));
add('Delete',doDelete);
}else if(m){add('Rename…',rename);add('Delete',doDelete);}
else if(head&&x>=HEAD()){const t=snapT(timeAt(x));add('Marker here',()=>addMarker(t,false));add('Region here (a bar)',()=>addMarker(t,true));}
else if(head&&y>=TOP){const i=trackAt(y);if(i>=0&&i<head.tracks.length)add('Sends…',()=>openSends(i));}
if(X.noteMenu&&head&&x>=HEAD()&&!h&&!m)X.noteMenu(x,y,add);
if(!menu.childElementCount)return;
add('Close',()=>{});
menu.hidden=false;
menu.style.left=Math.max(4,Math.min(x,W- menu.offsetWidth- 4))+ 'px';
menu.style.top=Math.max(4,Math.min(y,H- menu.offsetHeight- 4))+ 'px';
}
cv.addEventListener('contextmenu',(e)=>{e.preventDefault();openMenu(e.offsetX,e.offsetY);});
document.addEventListener('pointerdown',(e)=>{if(!menu.hidden&&!menu.contains(e.target)&&e.target!==cv)closeMenu();});
function edDown(e){
closeMenu();
clearTimeout(lp);lp=null;lpFired=false;grab=null;
if(pts.size!==1||!head)return;
const x=e.offsetX,y=e.offsetY,touch=e.pointerType!=='mouse';
if(touch)lp=setTimeout(()=>{lp=null;lpFired=true;grab=null;openMenu(x,y);},550);
if(e.button>0)return;
if(!editing)return;
if(X.autoDown&&X.autoDown(e,touch)){grab={kind:'auto'};if(selI||selM)select(null,null);return;}
const m=markerAt(x,y,touch),h=m?null:itemAt(x,y,touch);
const mine=(h&&selI&&selI.lane===h.lane&&selI.idx===h.idx)||(m&&selM&&sameM(m,selM));
if(touch&&!mine)return;
if(m)grab={kind:'marker',m,t0:timeAt(x)};
else if(h)grab={kind:'item',h,t0:timeAt(x),y};
if(grab&&!touch)select(h,m);
}
function edMove(e){
if(moved&&lp){clearTimeout(lp);lp=null;}
if(!grab||pts.size!==1)return false;
if(!moved)return true;
if(grab.kind==='auto'){X.autoMove(e);return true;}
const dt=timeAt(e.offsetX)- grab.t0;
if(grab.kind==='marker')ovrM={i:grab.m.i,r:grab.m.e!=null,g:grab.m.g,to:snapT(grab.m.p+ dt)};
else{
const{lane,idx,it,mode}=grab.h,end=it.p+ it.l;
if(mode==='move'){
const to=snapT(it.p+ dt),tolane=clamp(trackAt(e.offsetY),0,head.tracks.length- 1);
ovr={lane,idx,it,a:to,z:to+ it.l,shift:to- it.p,tolane,tog:trackId(tolane),to};
}else if(mode==='fade_in'||mode==='fade_out'){
const other=(mode==='fade_in'?it.fo:it.fi)||0,t=snapT(timeAt(e.offsetX));
ovr={lane,idx,it,a:it.p,z:end,shift:0,tolane:lane,to:clamp(mode==='fade_in'?t- it.p:end- t,0,Math.max(0,it.l- other)),fade:mode};
}else if(mode==='trim_start'){
const to=Math.min(snapT(it.p+ dt),end- 0.01);
ovr={lane,idx,it,a:to,z:end,shift:0,tolane:lane,to};
}else{
const to=Math.max(snapT(end+ dt),it.p+ 0.01);
ovr={lane,idx,it,a:it.p,z:to,shift:0,tolane:lane,to};
}
}
dirty=true;draw();
return true;
}
function edUp(e,was){
clearTimeout(lp);lp=null;
if(lpFired){lpFired=false;grab=null;return true;}
const g=grab;
grab=null;
if(g&&g.kind==='auto'&&moved){X.autoUp(e,e.type==='pointerup');return true;}
if(g&&moved){
if(e.type!=='pointerup'){ovr=ovrM=null;dirty=true;draw();return true;}
if(g.kind==='marker'){
if(!ovrM||Math.abs(ovrM.to- g.m.p)<1e-4){ovrM=null;dirty=true;draw();return true;}
edit({op:'move_marker',i:g.m.i,r:g.m.e!=null,p:g.m.p,g:g.m.g,to:ovrM.to},['daw']);
return true;
}
if(g.h.mode==='fade_in'||g.h.mode==='fade_out'){
const h=g.h,o=ovr,inn=h.mode==='fade_in';
if(!o||!o.fade||Math.abs(o.to- ((inn?h.it.fi:h.it.fo)||0))<1e-3){ovr=null;dirty=true;draw();return true;}
edit(Object.assign({op:'fade',side:inn?'in':'out',len:o.to},ref(selOf(h))),[keyOf(h.lane)]);
return true;
}
const h=g.h,o=ovr,from=h.mode==='trim_end'?h.it.p+ h.it.l:h.it.p;
if(!o||(Math.abs(o.to- from)<1e-4&&o.tolane===h.lane)){ovr=null;dirty=true;draw();return true;}
const body=Object.assign({op:h.mode,to:o.to},ref(selOf(h)));
if(o.tolane!==h.lane){body.tolane=o.tolane;body.tog=o.tog;}
edit(body,[keyOf(h.lane),keyOf(o.tolane)]);
selI={lane:o.tolane,idx:-1,p:o.a,l:o.z- o.a,g:h.it.g};
return true;
}
if(was&&!moved&&pts.size===0&&e.type==='pointerup'){
const touch=e.pointerType!=='mouse',m=markerAt(e.offsetX,e.offsetY,touch);
if(e.offsetX<HEAD()&&e.offsetY>TOP){const i=trackAt(e.offsetY);if(X.header&&head&&i>=0&&i<head.tracks.length)X.header(i);return false;}
if(X.autoTap&&X.autoTap(e.offsetX,e.offsetY,touch)){if(selI||selM)select(null,null);return false;}
select(m?null:itemAt(e.offsetX,e.offsetY,touch),m);
}
return false;
}
function edHover(e){
if(e.pointerType!=='mouse')return;
const h=!markerAt(e.offsetX,e.offsetY,false)&&itemAt(e.offsetX,e.offsetY,false);
cv.style.cursor=h?(h.mode==='move'?'move':'ew-resize'):markerAt(e.offsetX,e.offsetY,false)?'pointer':'';
}
edBar();
let sendLane=-1,sendG='',sendPend=null,sendSig='';
const sbox=mk('div','dsends'),sTitle=mk('span','stitle'),sClose=eb('Close','Close the sends'),sList=mk('div','slist'),sSel=mk('select','eshape');
const sAddB=eb('Add send','Send this track’s sound to the track picked');
sbox.hidden=true;
sbox.setAttribute('role','region');
sbox.setAttribute('aria-label','Sends');
sSel.setAttribute('aria-label','Track to send to');
const sHead=mk('div','shead'),sAdd=mk('div','sadd');
sHead.append(sTitle,sClose);
sAdd.append(sSel,sAddB);
sbox.append(sHead,sList,sAdd);
wrap.append(sbox);
const dbOf=(v)=>(v>0.0005?20*Math.log10(v):-Infinity);
const dbText=(v)=>(v>0.0005?(dbOf(v)>0.05?'+':'')+ dbOf(v).toFixed(1)+ ' dB':'-inf');
const panText=(p)=>(Math.abs(p)<0.005?'centre':Math.round(Math.abs(p)*100)+ '% '+ (p<0?'left':'right'));
const sendPos=(v)=>clamp(v>0.0005?Math.round(dbOf(v)*10):-600,-600,120);
const sendVal=(pos)=>(pos<=-600?0:Math.pow(10,pos/ 200));
function sendEdit(o){
if(!editing){say(VIEW_SAY);return;}
const id='s'+ Date.now().toString(36)+ (seq++);
sendPend={id,until:performance.now()+ 4000};
act({send:Object.assign({id,lane:sendLane,tg:sendG},o)}).catch(()=>{sendPend=null;say('Not changed: couldn’t reach Live sync.');renderSends(true);});
}
function lookSends(){if(sendLane>=0&&onSong&&!document.hidden)act({look:{send:sendLane}}).catch(()=>{});}
setInterval(lookSends,10000);
setInterval(()=>{if(sendPend&&performance.now()>sendPend.until){sendPend=null;renderSends(true);}},1000);
document.addEventListener('visibilitychange',lookSends);
function openSends(lane){
if(!head||lane<0||lane>=head.tracks.length)return;
sendLane=lane;sendG=head.tracks[lane].g;sendSig='';
sbox.hidden=false;
renderSends(true);
lookSends();
}
function closeSends(){if(sendLane<0)return;sendLane=-1;sbox.hidden=true;act({look:{send:false}}).catch(()=>{});}
sClose.addEventListener('click',closeSends);
sAddB.addEventListener('click',()=>{const o=sSel.selectedOptions[0];if(o)sendEdit({op:'add',to:+o.value,tog:o.dataset.g});});
function renderSends(force){
if(sendLane<0)return;
const at=head?head.tracks.findIndex((x)=>x.g===sendG):-1;
if(at<0){closeSends();return;}
if(at!==sendLane){sendLane=at;lookSends();}
const tr=head.tracks[sendLane],d=T.dawsend&&T.dawsend.key===head.key&&T.dawsend.lane===sendLane&&T.dawsend.g===sendG?T.dawsend:null;
sTitle.textContent='Sends from '+ (tr.n||'track '+ (sendLane+ 1));
const want=head.tracks.map((x)=>x.g+ '='+ (x.n||'')).join('\n');
if(sSel.dataset.sig!==want+ '#'+ sendLane){
const was=sSel.selectedOptions[0]&&sSel.dataset.of===sendG?sSel.selectedOptions[0].dataset.g:null;
sSel.dataset.sig=want+ '#'+ sendLane;sSel.dataset.of=sendG;
sSel.replaceChildren();
head.tracks.forEach((x,i)=>{if(i!==sendLane){const o=mk('option','',x.n||'Track '+ (i+ 1));o.value=String(i);o.dataset.g=x.g;sSel.append(o);}});
if(was!=null)sSel.selectedIndex=[...sSel.options].findIndex((o)=>o.dataset.g===was);
}
sAddB.disabled=!engine||!sSel.options.length||!editing;
if(!d){if(sendSig!=='wait'){sendSig='wait';sList.replaceChildren(mk('div','dim','Loading the sends…'));}return;}
const list=arr(d.sends),sig=list.map((s)=>s.i+ ':'+ s.to+ ':'+ s.g+ ':'+ (s.c||1)+ ':'+ s.n).join('|')+ '#'+ sendLane;
if(force||sig!==sendSig){
sendSig=sig;
sList.replaceChildren();
if(!list.length)sList.append(mk('div','dim','No sends yet: pick a track below.'));
for(const s of list){
const row=mk('div','srow'),nm=mk('span','sname','→ '+ (s.n||'track '+ (s.to+ 1)));
const mu=mk('input'),lv=mk('input'),lt=mk('span','sval'),pn=mk('input'),pt=mk('span','sval'),rm=eb('Remove','Remove this send');
mu.type='checkbox';mu.title='Mute this send';mu.setAttribute('aria-label','Mute send to '+ s.n);
lv.type='range';lv.min='-600';lv.max='120';lv.step='5';lv.title='Level, -60 to +12 dB (the far left is off)';lv.setAttribute('aria-label','Level of the send to '+ s.n);
pn.type='range';pn.min='-100';pn.max='100';pn.step='1';pn.title='Pan';pn.setAttribute('aria-label','Pan of the send to '+ s.n);
const at={i:s.i,to:s.to,tog:s.g,c:s.c};
mu.addEventListener('change',()=>sendEdit(Object.assign({op:'mute',on:mu.checked},at)));
lv.addEventListener('input',()=>{lt.textContent=dbText(sendVal(+lv.value));});
lv.addEventListener('change',()=>sendEdit(Object.assign({op:'vol',v:sendVal(+lv.value)},at)));
pn.addEventListener('input',()=>{pt.textContent=panText(+pn.value/ 100);});
pn.addEventListener('change',()=>sendEdit(Object.assign({op:'pan',p:+pn.value/ 100},at)));
rm.addEventListener('click',()=>sendEdit(Object.assign({op:'remove'},at)));
const m=mk('label','smute');m.append(mu,document.createTextNode(' Mute'));
for(const el of[mu,lv,pn])hold(el);
for(const el of[mu,lv,pn,rm])el.disabled=!editing;
row.append(nm,m,lv,lt,pn,pt,rm);
row.__s={s,mu,lv,lt,pn,pt};
sList.append(row);
}
}
for(const row of sList.children){
const r=row.__s;
if(!r)continue;
const v=list.find((x)=>x.i===r.s.i);
if(!v)continue;
if(!handOn(r.lv)){r.lv.value=String(sendPos(v.v));r.lt.textContent=dbText(v.v);}
if(!handOn(r.pn)){r.pn.value=String(Math.round(v.p*100));r.pt.textContent=panText(v.p);}
if(!handOn(r.mu))r.mu.checked=!!v.m;
}
}
const HAND_MS=1500;
function hold(el){
el.addEventListener('pointerdown',()=>{
el.__down=true;
const up=()=>{el.__down=false;el.__t=performance.now();window.removeEventListener('pointerup',up);window.removeEventListener('pointercancel',up);};
window.addEventListener('pointerup',up);
window.addEventListener('pointercancel',up);
});
el.addEventListener('input',()=>{el.__t=performance.now();});
}
function handOn(el){return!!el.__down||performance.now()- (el.__t||-Infinity)<HAND_MS;}
const VIEW_SAY='View: nothing changes from here. Switch to Edit, top left, to change things.';
const modes=[],editFns=[];
const EDIT_TITLE='Change the project from here: your edits go to everyone';
function roWhy(){return(head&&head.ro)||'';}
function paintMode(m){
m.v.setAttribute('aria-pressed',String(!editing));
m.e.setAttribute('aria-pressed',String(editing));
m.note.hidden=!editing;
const why=roWhy();
m.e.disabled=!!why;
m.e.title=why?why+ ': Edit is off here':EDIT_TITLE;
m.why.textContent=why;
m.why.hidden=!why||editing;
if(m.host)m.host.classList.toggle('ssediting',editing);
}
function roCheck(){
for(const m of modes)paintMode(m);
if(editing&&roWhy())setEdit(false,'Back to View: '+ roWhy()+ '.');
}
function modeSwitch(host){
const box=mk('div','dmode'),seg=mk('span','seg'),v=mk('button','dmv','View'),e=mk('button','dme','Edit'),note=mk('span','dmnote','Editing: changes go to everyone');
const why=mk('span','dmwhy dim');
box.setAttribute('role','group');
box.setAttribute('aria-label','View or edit the project');
v.type=e.type='button';
ssTip(v,{name:'View',does:'Look around: nothing changes from here'});
v.addEventListener('click',()=>setEdit(false));
e.addEventListener('click',()=>setEdit(true));
note.setAttribute('role','status');
seg.append(v,e);
box.append(seg,note,why);
const m={v,e,note,why,host};
modes.push(m);
paintMode(m);
return box;
}
function setEdit(on,why){
on=!!on;
if(on&&roWhy()){on=false;why=why||roWhy()+ ': Edit is off here.';}
if(on)editAt=performance.now();
if(on!==editing){
editing=on;
if(!on){grab=null;if(!pend)ovr=ovrM=null;closeMenu();}
for(const m of modes)paintMode(m);
for(const f of editFns)try{f(on);}catch(e){console.error(e);}
edBar();renderSends(true);dirty=true;draw();
}
if(why)say(why);
}
setInterval(()=>{if(editing&&performance.now()- editAt>window.ssDaw.EDIT_IDLE_MS)setEdit(false,'Back to View: 5 minutes without an edit.');},1000);
let routeTab='';
addEventListener('ss-route',(e)=>{const t=String(e.detail||'').split('/')[0];if(t!=='project'||routeTab!=='project')setEdit(false);routeTab=t;});
q('.dbar').prepend(modeSwitch(page));
window.ssDaw={X,act,say,snapT,where,barAt,sigAt,barLen,laneY,trackAt,timeAt,xOf,cursorNow,playPos,page,wrap,lane:()=>(selI?selI.lane:-1),
drawPreview(g,it,w,h){
if(it.x)drawNotes(g,it,0,h,0,w/ it.l,0,w);
else if(it.k)drawPeaks(g,it,0,h,0,w,0,w/ it.l);
},
get head(){return head;},get lanes(){return lanes;},get engine(){return engine;},get cur(){return cur;},
onSong:()=>onSong,view:()=>({x0,pps,W,H,y0,HEAD:HEAD(),TOP,LANE:LANE()}),colours:()=>{colours();return C;},
redraw:()=>{layout();clampView();dirty=true;draw();edBar();},
look:(t,i)=>{manual();layout();x0=t- (W- HEAD())*0.2/ pps;if(i>=0&&(laneY(i)<TOP||laneY(i)+ laneH(i)>H))y0+=laneY(i)- TOP;clampView();dirty=true;draw();},
laneH,editing:()=>editing,setEdit,onEdit:(f)=>{editFns.push(f);},modeSwitch,edited:()=>{editAt=performance.now();},
fadeGain,tfmt,
VIEW_SAY,EDIT_IDLE_MS:5*60*1000};
if(window.ssVideo)window.ssVideo.onFrame(()=>{if(onSong){dirty=true;draw();}});
setInterval(()=>{if(sayUntil&&performance.now()>sayUntil){sayUntil=0;draw();}},1000);
ssTabs.sub('project','arrange','Arrange',page,showPage);
})();
