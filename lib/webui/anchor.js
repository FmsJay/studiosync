'use strict';
(()=>{
const okNum=(x,lim)=>Number.isFinite(x)&&Math.abs(x)<=lim;
function anchorOk(a){
if(!a||typeof a!=='object')return false;
if('t'in a)return okNum(a.t,1e7)&&typeof a.k==='string'&&a.k.length<=80&&okNum(a.d,1000);
return Number.isFinite(a.fx)&&Number.isFinite(a.fy)&&a.fx>=0&&a.fx<=1&&a.fy>=0&&a.fy<=1;
}
function toPic(v,a){
if(!a)return null;
if(!('t'in a))return{x:a.fx,y:a.fy};
if(!v||!v.crop)return null;
const tr=v.tracks.find((t)=>t[0]===a.k);
if(!tr)return null;
const ax=(a.t- v.t0)/ (v.t1- v.t0)*v.aw,ay=tr[1]+ a.d*tr[2];
return{x:v.crop.x+ ax/ v.aw*v.crop.w,y:v.crop.y+ ay/ v.ah*v.crop.h};
}
function fromPic(v,x,y){
if(v&&v.crop&&v.tracks.length){
const ax=(x- v.crop.x)/ v.crop.w*v.aw,ay=(y- v.crop.y)/ v.crop.h*v.ah;
if(ax>=0&&ax<=v.aw&&ay>=0&&ay<=v.ah){
let tr=v.tracks[0];
for(const t of v.tracks)if(t[1]<=ay)tr=t;
return{t:v.t0+ ax/ v.aw*(v.t1- v.t0),k:tr[0],d:Math.max(-1000,Math.min(1000,(ay- tr[1])/ tr[2]))};
}
}
return{fx:Math.max(0,Math.min(1,x)),fy:Math.max(0,Math.min(1,y))};
}
globalThis.ssAnchor={okNum,anchorOk,toPic,fromPic};
})();
