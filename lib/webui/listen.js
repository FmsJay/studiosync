'use strict';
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
window.ssListenPace=(st,ahead,lead)=>ssPace(st,ahead,lead,0.02);
window.ssListenPaceAgain=ssPaceAgain;
const LEAD=0.25,LEAD_MAX=0.8,LEAD_STEP=0.05,NEED=60,NEED_MAX=960,OVER=0.25,FRESH_OVER=0.06;
window.ssListenRules={OVER,FRESH_OVER};
(()=>{
const $=(id)=>document.getElementById(id);
const code=new URLSearchParams(location.search).get('l')||'';
const ui={song:$('song'),dot:$('dot'),state:$('stateText'),who:$('who'),go:$('go'),vol:$('vol'),note:$('note'),mixBox:$('mixBox'),mix:$('mix')};
const RATE=48000;
let info={},ws=null,fails=0,ended=false,lastPacket=0,ctx=null,gain=null,dec=null,next=0,lead=LEAD,on=false;
let gaps=0,under=0,lastSeq=-1,mixSet=false,pace={},need=NEED,calm=0,shrunk=1e9,drops=0,fresh=-1e9;
const canLive=typeof AudioDecoder==='function'&&typeof EncodedAudioChunk==='function'&&window.isSecureContext;
if(!canLive)ui.note.textContent='This browser can’t play the live stream (it needs a recent Chrome, Edge, Firefox or Safari on an https link). The latest mix still plays.';
function draw(){
const live=!!info.live&&performance.now()- lastPacket<1500;
ui.song.textContent=info.song||'…';
document.title=(info.song?info.song+ ' · ':'')+ (live?'live':'listening');
ui.dot.className='dot'+ (live?' live':'');
ui.state.textContent=ended?'This listening link has ended.':!ws||ws.readyState!==1?(fails>2?'Can’t reach the studio right now. Trying again…':'Connecting…')
:live?'Live now':info.paused?'The studio has another project in front right now. It goes on by itself when they’re back.':'Nobody’s playing right now';
const who=Array.isArray(info.who)?info.who.filter((n)=>typeof n==='string'):[];
ui.who.hidden=!who.length;
ui.who.textContent=who.length?'Playing: '+ who.join(', '):'';
const hasMix=!!info.mix;
if(hasMix&&!mixSet){ui.mix.src='mix?l='+ encodeURIComponent(code);mixSet=true;}
ui.mixBox.hidden=!hasMix||(live&&ui.mix.paused);
ui.go.disabled=!canLive||ended;
ui.go.textContent=on?'Stop listening':'Listen live';
ui.go.setAttribute('aria-pressed',on?'true':'false');
}
function connect(){
if(ended||!code)return;
ws=new WebSocket((location.protocol==='https:'?'wss://':'ws://')+ location.host+ '/listen/live?l='+ encodeURIComponent(code));
ws.binaryType='arraybuffer';
ws.onopen=()=>{fails=0;draw();};
ws.onmessage=(e)=>{
if(typeof e.data==='string'){
try{const j=JSON.parse(e.data);if(j&&typeof j==='object'){if(j.paused){j.mix=info.mix;next=0;lastSeq=-1;}info=j;}}catch(_){}
draw();
return;
}
if(e.data.byteLength<5)return;
const seq=new DataView(e.data).getUint32(0,true);
if(lastSeq>=0&&seq!==lastSeq+ 1)gaps++;
lastSeq=seq;
const was=performance.now()- lastPacket>1500;
lastPacket=performance.now();
if(was)draw();
if(on&&dec&&dec.state==='configured'){
try{dec.decode(new EncodedAudioChunk({type:'key',timestamp:seq*20000,data:new Uint8Array(e.data,4)}));}catch(_){gaps++;}
}
};
ws.onclose=(e)=>{
ws=null;
if(e.code===1008){ended=true;stop();draw();return;}
fails++;
draw();
setTimeout(connect,Math.min(10000,1000*fails));
};
}
function play(data){
const n=data.numberOfFrames,ch=Math.min(2,data.numberOfChannels);
if(!ctx||!n){data.close();return;}
const now=ctx.currentTime,dur=n/ data.sampleRate;
if(next<now+ 0.02){
if(next){under++;if(shrunk<need)need=Math.min(NEED_MAX,need*2);lead=Math.min(LEAD_MAX,lead+ LEAD_STEP);calm=0;}
next=now+ lead;fresh=now;
ssPaceAgain(pace);
}
if(next>now+ lead+ (now- fresh<1?FRESH_OVER:OVER)){data.close();drops++;return;}
calm+=dur;shrunk+=dur;
if(calm>need&&lead>LEAD){lead=Math.max(LEAD,lead- LEAD_STEP);calm=0;shrunk=0;}
const buf=ctx.createBuffer(2,n,data.sampleRate);
for(let c=0;c<2;c++){
const plane=new Float32Array(n);
data.copyTo(plane,{planeIndex:Math.min(c,ch- 1),format:'f32-planar'});
buf.copyToChannel(plane,c);
}
data.close();
const src=ctx.createBufferSource();
src.buffer=buf;
const rate=window.ssListenPace(pace,next- now,lead);
src.playbackRate.value=rate;
src.connect(gain);
src.start(next);
next+=n/ buf.sampleRate/ rate;
}
function start(){
if(!canLive||on)return;
ctx=new AudioContext({sampleRate:RATE,latencyHint:'playback'});
gain=ctx.createGain();
gain.gain.value=Number(ui.vol.value);
gain.connect(ctx.destination);
dec=new AudioDecoder({output:play,error:()=>{gaps++;setTimeout(restartDecoder,200);}});
dec.configure({codec:'opus',sampleRate:RATE,numberOfChannels:2});
next=0;lead=LEAD;on=true;pace={};need=NEED;calm=0;shrunk=1e9;
if(!ui.mix.paused)ui.mix.pause();
draw();
}
function restartDecoder(){
if(!on)return;
try{dec.close();}catch(_){}
dec=new AudioDecoder({output:play,error:()=>{gaps++;}});
dec.configure({codec:'opus',sampleRate:RATE,numberOfChannels:2});
next=0;pace={};
}
function stop(){
on=false;
try{if(dec)dec.close();}catch(_){}
if(ctx)ctx.close();
dec=null;ctx=null;gain=null;
}
ui.go.addEventListener('click',()=>{if(on)stop();else start();draw();});
ui.vol.addEventListener('input',()=>{const v=Number(ui.vol.value);if(gain)gain.gain.value=v;ui.mix.volume=Math.min(1,v);});
ui.mix.addEventListener('play',()=>{if(on){stop();draw();}});
setInterval(draw,1000);
window.ssListen={stats:()=>({on,gaps,under,drops,lead,lastSeq,ahead:ctx?next- ctx.currentTime:0,rate:pace.rate||1,ratio:pace.r||0,state:ctx?ctx.state:'none'})};
if(!code){ended=true;ui.state.textContent='This page needs the full listening link you were sent.';ui.go.disabled=true;return;}
draw();
connect();
})();
