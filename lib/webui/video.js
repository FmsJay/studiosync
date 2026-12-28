'use strict';
(()=>{
const FH=54;
const MAX_FRAMES=400;
const MAX_QUEUE=48;
const srcs=new Map();
const frames=new Map();
const hooks=new Set();
let poked=false;
function poke(){
if(poked)return;
poked=true;
requestAnimationFrame(()=>{poked=false;for(const f of hooks)f();});
}
function keep(key,c){
frames.delete(key);frames.set(key,c);
while(frames.size>MAX_FRAMES)frames.delete(frames.keys().next().value);
}
function grab(s,el){
const c=document.createElement('canvas');
c.width=Math.max(1,Math.round(FH*s.ar));c.height=FH;
try{c.getContext('2d').drawImage(el,0,0,c.width,c.height);}catch(e){return null;}
return c;
}
function pump(id,s){
if(s.busy!=null||!s.ready||s.failed||!s.queue.length)return;
s.busy=s.queue.shift();
let t=Math.max(0,Math.min(s.busy,(s.dur||s.busy)- 0.05));
if(Math.abs(s.el.currentTime- t)<1e-3)t+=0.002;
s.el.currentTime=t;
}
function source(id,kind){
let s=srcs.get(id);
if(s&&s.failed&&performance.now()- (s.failedAt||0)>20000){srcs.delete(id);s=null;}
if(s)return s;
s={kind,ready:false,failed:false,ar:16/ 9,dur:0,queue:[],busy:null};
const url='api/file?id='+ encodeURIComponent(id);
if(kind==='i'){
s.el=new Image();
s.el.decoding='async';
s.el.onload=()=>{s.ready=true;s.ar=s.el.naturalWidth/ Math.max(1,s.el.naturalHeight)||s.ar;const c=grab(s,s.el);if(c)keep(id+ '@i',c);poke();};
s.el.onerror=()=>{s.failed=true;s.failedAt=performance.now();};
s.el.src=url;
}else{
const v=document.createElement('video');
v.muted=true;v.playsInline=true;v.preload='metadata';
v.addEventListener('loadedmetadata',()=>{
s.ar=v.videoWidth/ Math.max(1,v.videoHeight)||s.ar;s.dur=isFinite(v.duration)?v.duration:0;s.ready=true;pump(id,s);
});
v.addEventListener('seeked',()=>{
const t=s.busy;
s.busy=null;
if(t!=null){const c=grab(s,v);if(c){keep(id+ '@'+ t,c);poke();}}
pump(id,s);
});
v.addEventListener('error',()=>{s.failed=true;s.failedAt=performance.now();s.busy=null;});
v.src=url;
s.el=v;
}
srcs.set(id,s);
return s;
}
function stepFor(secPerPx,px,rate){
const want=secPerPx*px*Math.abs(rate||1);
let st=1/ 8;
while(st<want&&st<4096)st*=2;
return st;
}
function draw(g,it,x,y,w,h,xa,xz){
const v=it&&it.v;
if(!v||typeof v.id!=='string'||!/^[0-9a-f]{1,32}$/.test(v.id)||!(it.l>0)||w<2||h<6)return false;
const s=source(v.id,v.k==='i'?'i':'v');
if(s.failed)return false;
const fw=Math.max(8,h*s.ar);
g.save();
g.beginPath();g.rect(xa,y,Math.max(0,xz- xa),h);g.clip();
g.globalAlpha=0.85;
if(s.kind==='i'){
const c=frames.get(v.id+ '@i');
if(c){keep(v.id+ '@i',c);for(let px=x;px<Math.min(x+ w,xz);px+=fw)if(px+ fw>=xa)g.drawImage(c,px,y,fw,h);}
}else{
const pps=w/ it.l,rate=v.r>0?v.r:1,o=+v.o||0;
const st=stepFor(1/ pps,fw,rate);
const t0=o+ Math.max(0,(xa- x)/ pps)*rate,t1=o+ Math.min(it.l,(xz- x)/ pps)*rate;
const want=[];
for(let t=Math.floor(t0/ st)*st;t<=t1;t+=st){
const key=v.id+ '@'+ t,c=frames.get(key);
const px=x+ (t- o)/ rate*pps;
if(c){keep(key,c);g.drawImage(c,px,y,st/ rate*pps,h);}
else want.push(t);
}
if(want.length){
s.queue=want.concat(s.queue.filter((t)=>!want.includes(t))).slice(0,MAX_QUEUE);
pump(v.id,s);
}
}
g.restore();
return true;
}
window.ssVideo={draw,onFrame:(f)=>hooks.add(f),_state:()=>({files:srcs.size,frames:frames.size})};
})();
