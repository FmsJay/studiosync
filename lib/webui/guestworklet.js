'use strict';
const TARGET=0.08,TARGET_MAX=0.8,HOLD_MAX=1,GROW=0.02,SHRINK=0.01,NEED=60,NEED_MAX=960,OVER=0.2,FRESH_OVER=0.06,JUMP=0.05;
const N=1<<Math.ceil(Math.log2(sampleRate*2));
const PACE_WIN=0.5,PACE_KP=0.2,PACE_P=0.001,PACE_R=0.01,PACE_I=0.05,PACE_BACK=4,PACE_JUMP=0.03,PACE_AGE=1;
function ssPace(st,fill,target,dt,age){
if(age!=null)fill+=Math.max(0,Math.min(PACE_AGE,age));
st.sum=(st.sum||0)+ fill*dt;st.t=(st.t||0)+ dt;
if(st.t<PACE_WIN)return st.rate||1+ (st.r||0);
const e=st.sum/ st.t- target,T=st.t,h=st.h||(st.h=[]),was=Math.abs(st.p||0)*T;
st.sum=0;st.t=0;st.mean=e+ target;
if(h.length&&Math.abs(e- h[h.length- 1][0])>PACE_JUMP)h.length=0;
let did=was;
for(let i=1;i<h.length;i++)did+=h[i][1];
if(h.length>=2&&Math.abs(e)>Math.abs(h[0][0])- 0.5*did)
st.r=Math.max(-PACE_R,Math.min(PACE_R,(st.r||0)+ PACE_KP*PACE_KP/ 4*Math.max(-PACE_I,Math.min(PACE_I,e))*T));
h.push([e,was]);if(h.length>PACE_BACK)h.shift();
st.p=Math.max(-PACE_P,Math.min(PACE_P,PACE_KP*e));
return(st.rate=1+ (st.r||0)+ st.p);
}
function ssPaceAgain(st){st.sum=0;st.t=0;st.h=[];st.p=0;st.rate=1+ (st.r||0);}
function hermite(a,b,c,d,t){
const c1=0.5*(c- a),c2=a- 2.5*b+ 2*c- 0.5*d,c3=0.5*(d- a)+ 1.5*(b- c);
return((c3*t+ c2)*t+ c1)*t+ b;
}
class SsGuest extends AudioWorkletProcessor{
constructor(options){
super();
const o=(options&&options.processorOptions)||{};
this.pick=this.next=o.pick==null?0:o.pick;
this.l=new Float32Array(N);this.r=new Float32Array(N);
this.w=1;this.rd=1;
this.marks=[];
this.at=0;this.due=0;
this.playing=false;this.gain=1;this.blocks=0;this.rate=1;this.drops=0;this.under=0;
this.arr=0;this.dry=false;
this.size=TARGET;this.need=NEED;this.calm=0;this.shrunk=1e9;this.fresh=0;this.pace={};
this.n=0;this.live=new Int16Array(512);this.take=new Float32Array(1024);this.f0=0;
this.clicks=[];
this.port.onmessage=(e)=>{
const d=e.data;
if(d.mix){
const p=d.mix;
this.marks.push([this.w,d.t]);
if(this.dry){
const held=(currentFrame- this.arr)/ sampleRate;
if(held<HOLD_MAX)this.size=Math.min(TARGET_MAX,Math.max(this.size,held)+ GROW);
this.dry=false;
}
this.arr=currentFrame;
while(this.marks.length>1&&this.marks[1][0]<=this.rd)this.marks.shift();
for(let i=0;i+ 1<p.length;i+=2,this.w++){const at=this.w%N;this.l[at]=p[i]/ 32768;this.r[at]=p[i+ 1]/ 32768;}
if(this.w- this.rd>N- 4)this.rd=this.w- Math.round(this.size*sampleRate);
}
if(d.gain!=null)this.gain=d.gain;
if(d.pick!=null)this.next=d.pick;
if(d.click){
const at=currentFrame+ Math.round(sampleRate*0.3);
for(let i=0;i<d.click;i++)this.clicks.push(at+ Math.round(i*sampleRate*0.5));
}
if(d.stats)this.port.postMessage({stats:{rate:this.rate,fill:this.w- this.rd,avg:(this.pace.mean||0)*sampleRate,drops:this.drops,under:this.under,
target:this.size,ratio:this.pace.r||0}});
};
}
tAt(pos){
let m=null;
for(const x of this.marks)if(x[0]<=pos)m=x;
return m?m[1]+ (pos- m[0])/ sampleRate:null;
}
process(inputs,outputs){
const ins=inputs[0]||[],out=outputs[0],L=out[0],R=out[1]||out[0],len=L.length;
const a=ins[0],b=ins[1]||ins[0];
if(a){
if(this.n===0)this.f0=currentFrame;
let stereo=this.pick==='stereo';
for(let i=0;i<len;i++){
if(this.n===0&&this.pick!==this.next){this.pick=this.next;stereo=this.pick==='stereo';}
const v1=a[i],v2=b[i];
const mono=stereo||this.pick==='sum'?(v1+ v2)*0.5:this.pick===1?v2:v1;
this.live[this.n]=Math.max(-32768,Math.min(32767,Math.round(mono*32767)));
if(stereo){this.take[2*this.n]=v1;this.take[2*this.n+ 1]=v2;}else this.take[this.n]=mono;
if(++this.n===512){
this.port.postMessage({f:this.f0,live:this.live,take:stereo?this.take:this.take.slice(0,512)});
this.live=new Int16Array(512);this.take=new Float32Array(1024);this.n=0;this.f0=currentFrame+ i+ 1;
}
}
}
if(this.clicks.length){
for(let i=0;i<len;i++){
const f=currentFrame+ i,c=this.clicks[0],k=f- c;
L[i]=R[i]=k>=0&&k<96?(k<48?0.8:-0.8):0;
if(k===0)this.port.postMessage({clickAt:f});
if(k>=96)this.clicks.shift();
if(!this.clicks.length)break;
}
this.rd=Math.min(this.w,this.rd+ len);
return true;
}
const dt=len/ sampleRate,target=this.size*sampleRate;
let have=this.w- this.rd;
if(!this.playing&&have>=target+ len){
this.playing=true;this.fresh=0;
this.rd=this.w- target- len;have=target+ len;
ssPaceAgain(this.pace);
}
if(this.fresh<1&&have>target+ FRESH_OVER*sampleRate){this.rd=this.w- target;have=target;ssPaceAgain(this.pace);}
this.fresh+=dt;
if(have>(this.size+ OVER)*sampleRate){this.rd=this.w- target;have=target;this.drops++;ssPaceAgain(this.pace);}
if(!this.playing||have<len*(1+ PACE_R+ PACE_P)+ 3){
if(this.playing){
this.under++;
if(this.shrunk<this.need)this.need=Math.min(NEED_MAX,this.need*2);
this.calm=0;this.dry=true;
}
this.playing=false;L.fill(0);if(R!==L)R.fill(0);return true;
}
this.calm+=dt;this.shrunk+=dt;
if(this.calm>this.need&&this.size>TARGET){this.size=Math.max(TARGET,this.size- SHRINK);this.calm=0;this.shrunk=0;}
this.rate=ssPace(this.pace,have/ sampleRate,this.size,dt,(currentFrame- this.arr)/ sampleRate);
const t0=this.tAt(this.rd);
if(this.rd!==this.at||Math.abs(t0- this.due)>JUMP)this.blocks=0;
if(this.blocks++ %16===0&&t0!=null)this.port.postMessage({map:[currentFrame,t0,this.blocks===1]});
const g=this.gain,l=this.l,r=this.r;
let p=this.rd;
for(let i=0;i<len;i++,p+=this.rate){
const k=Math.floor(p),t=p- k,k0=(k- 1)%N,k1=k%N,k2=(k+ 1)%N,k3=(k+ 2)%N;
L[i]=hermite(l[k0],l[k1],l[k2],l[k3],t)*g;
if(R!==L)R[i]=hermite(r[k0],r[k1],r[k2],r[k3],t)*g;
}
this.due=t0+ (p- this.rd)/ sampleRate;
this.rd=this.at=p;
return true;
}
}
registerProcessor('ss-guest',SsGuest);
