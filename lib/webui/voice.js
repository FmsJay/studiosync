'use strict';
window.ssVoice=(()=>{
const MAX=120,SHORT_MS=400,SLIDE=24,AGAIN_MS=30000,RETRY_MS=5000,ASK_MS=8000;
const HOW='Hold the button while you talk, then let go to send it.';
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const clock=(s)=>{s=Math.max(0,Math.round(s));return Math.floor(s/ 60)+ ':'+ String(s%60).padStart(2,'0');};
let O=null,b=null,label=null,rect=null,upAt=-1e9,down=false,tipSig='';
let R=null;
let clips=[],busy=false;
const say=(t,fine)=>ssTip.say(b,t,fine);
const free=(r)=>{if(r.stream)for(const t of r.stream.getTracks())t.stop();};
function micWords(e){
if(e.name==='NotAllowedError'||e.name==='SecurityError')return'The microphone isn’t allowed here: allow it for this page in the browser, then hold the button again.';
if(e.name==='NotFoundError')return'There’s no microphone here.';
return'The microphone didn’t start ('+ (e.message||e.name)+ ').';
}
async function start(how){
if(R||O.off())return;
stopPlay();
const r=R={how,place:O.place(),at:performance.now(),chunks:[]};
paint();
try{
r.stream=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:true,noiseSuppression:true,autoGainControl:true}});
if(R!==r)return free(r);
const type=['audio/webm;codecs=opus','audio/ogg;codecs=opus','audio/mp4'].find((t)=>MediaRecorder.isTypeSupported(t));
const mr=r.mr=new MediaRecorder(r.stream,Object.assign({audioBitsPerSecond:32000},type?{mimeType:type}:null));
mr.ondataavailable=(e)=>{if(e.data.size)r.chunks.push(e.data);};
mr.onstart=()=>{r.t0=performance.now();if(R===r){paint();if(how==='press')say('Recording. Press again to send, Esc to cancel.',true);}};
mr.onstop=()=>{if(R===r)finish(true);free(r);if(r.keep)made(r);};
mr.start(1000);
}catch(e){
free(r);
if(R===r){R=null;paint();say(micWords(e));}
}
}
function finish(keep){
const r=R;
R=null;
r.len=r.t0?(performance.now()- r.t0)/ 1000:0;
r.keep=keep&&r.len>0.3;
if(r.mr&&r.mr.state!=='inactive')r.mr.stop();
paint();
return r.keep;
}
const cancel=()=>{finish(false);say('Cancelled: nothing was sent.',true);};
function made(r){
const type=r.mr.mimeType,blob=new Blob(r.chunks,{type});
if(!blob.size)return say('No sound came from the microphone.');
const c=Object.assign({},r.place,{to:O.to,cid:phonefile.id(),kind:/webm/.test(type)?'webm':/ogg/.test(type)?'ogg':'mp4',len:Math.min(r.len,MAX),blob,at:Date.now()});
clips.push(c);
phonefile.put('voices',c).catch(()=>say('The voice note can’t be kept in this browser: leave this page open until it’s sent.'));
if(!O.ready(c)&&!r.said)say('Kept on this device. It’s sent when '+ O.where(c)+ ' is open on the computer and nothing records.',true);
pump();
}
async function upload(blob){
const r=await fetch('api/upload',{method:'POST',headers:{'Content-Type':'application/octet-stream','X-StudioSync':'1'},body:blob});
const j=await r.json().catch(()=>({}));
if(!r.ok||!j.ok)throw new Error('the computer said '+ r.status);
return{id:j.id,size:blob.size};
}
async function pump(){
for(const c of clips.slice()){
const a=O.answer(c.cid);
if(a&&a.ok){clips.splice(clips.indexOf(c),1);phonefile.del('voices',c.cid).catch(()=>{});}
else if(!a||!c.up||(a.id&&a.id!==c.up))continue;
else if(a.wait)c.next=Math.min(c.next,Date.now()+ RETRY_MS);
else if(c.said!==(a.said||'?')){
c.said=a.said||'?';
say('The voice note wasn’t made: '+ c.said+ '. It’s kept on this device and tried again.');
}
}
const c=!busy&&!R&&clips.find((x)=>Date.now()>=(x.next||0)&&O.ready(x));
if(!c)return;
busy=true;
try{
const file=await upload(c.blob);
c.up=file.id;
c.next=Date.now()+ AGAIN_MS;
await O.send(c,file);
}catch(e){c.next=Date.now()+ RETRY_MS;}finally{busy=false;}
}
function paint(){
const why=O.off(),n=clips.filter((c)=>Date.now()- c.at>3000),more=n.length?n.length+ (n.length>1?' voice notes wait':' voice note waits')+ ' here for '+ O.where(n[0]):'';
b.disabled=!R&&!!why;
b.classList.toggle('on',!!R);
b.setAttribute('aria-pressed',String(!!R));
b.setAttribute('aria-label','Voice note'+ (more?', '+ more:''));
const t=!R?(n.length?String(n.length):''):R.t0?clock((performance.now()- R.t0)/ 1000):'…';
if(label.textContent!==t)label.textContent=t;
if(tipSig!==why+ more){tipSig=why+ more;ssTip(b,{name:'Voice note',does:'Hold it and talk, let go to send. '+ (more?more+ '.':'Esc or sliding off cancels'),why});}
}
function tick(){
if(R&&O.taking()){const r=R;r.said=true;say(finish(true)?'REAPER records now, so the voice note ended here. It’s kept, and sent afterwards.':'REAPER records now: no voice note was made.',true);}
if(R&&R.t0&&performance.now()- R.t0>=MAX*1000){finish(true);say('A voice note is 2 minutes at most: this one was sent.',true);}
if(P&&O.taking())stopPlay();
paint();
pump();
playTick();
}
function button(el,o){
O=o;b=el;
label=mk('span','vlabel');
b.classList.add('vtalk');
b.replaceChildren(ssIcon('mic'),mk('span','vdot'),label);
const virtual=(e)=>(!e.width&&!e.height)||(e.width===1&&e.height===1&&!e.pressure&&e.pointerType==='mouse');
b.addEventListener('pointerdown',(e)=>{
if(e.button)return;
down=!virtual(e);
upAt=down?Infinity:-1e9;
if(!down)return;
if(R){finish(true);return;}
rect=b.getBoundingClientRect();
b.style.minWidth=rect.width+ 'px';
try{b.setPointerCapture(e.pointerId);}catch(err){}
start('hold');
});
b.addEventListener('pointermove',(e)=>{
if(R&&R.how==='hold'&&(e.clientX<rect.left- SLIDE||e.clientX>rect.right+ SLIDE||e.clientY<rect.top- SLIDE||e.clientY>rect.bottom+ SLIDE))cancel();
});
const end=()=>{
if(!R||R.how!=='hold')return;
const short=performance.now()- R.at<SHORT_MS;
if(short){finish(false);say(HOW,true);}else if(!finish(true))say('The microphone had only just come on. '+ HOW,true);
};
const up=()=>{if(!down)return;down=false;upAt=performance.now();end();};
b.addEventListener('pointerup',up);
b.addEventListener('pointercancel',up);
b.addEventListener('lostpointercapture',end);
addEventListener('blur',end);
b.addEventListener('click',()=>{
if(!down&&performance.now()- upAt<500)return;
down=false;
if(!R)start('press');else if(!finish(true))say('Nothing was recorded yet.',true);
});
b.addEventListener('keydown',(e)=>{if(!R)upAt=-1e9;if(e.repeat&&(e.key==='Enter'||e.key===' '))e.preventDefault();});
b.addEventListener('contextmenu',(e)=>e.preventDefault());
addEventListener('keydown',(e)=>{if(R&&e.key==='Escape'){e.preventDefault();e.stopPropagation();cancel();}},true);
document.addEventListener('visibilitychange',()=>{if(R&&document.hidden)finish(true);});
phonefile.all('voices').then((l)=>{clips=l.filter((c)=>c.to===O.to&&!clips.some((x)=>x.cid===c.cid)).concat(clips).sort((p,q)=>p.at- q.at);}).catch(()=>{});
setInterval(tick,250);
paint();
}
let P=null;
const playB=(id,el)=>document.querySelector('.vrow[data-vid="'+ id+ '"] .vplay')||el;
function stopPlay(){if(!P)return;const p=P;P=null;p.ctx.close().catch(()=>{});rows();}
function failed(e){
const el=playB(P.id,P.el);
stopPlay();
if(e.name==='NotAllowedError'){el.focus();ssTip.say(el,'Press Play: the browser plays nothing by itself.',true);}else ssTip.say(el,'This browser can’t play the sound.');
}
function play(id,el){
const same=P&&P.id===id,n=O.note(id);
stopPlay();
if(same||!n)return;
if(O.taking())return ssTip.say(el,'REAPER is recording: play it afterwards.',true);
P={id,el,at:performance.now(),ctx:new AudioContext()};
if(n.dl)begin(n);else O.ask(id);
rows();
}
async function begin(n){
const p=P,c=p.ctx;
p.on=true;
const step=()=>{if(P===p){rows(p.id);requestAnimationFrame(step);}};
step();
try{
const s=c.createBufferSource();
s.buffer=await c.decodeAudioData(await bytes('api/file?id='+ encodeURIComponent(n.dl)));
await Promise.race([c.resume(),new Promise((r)=>setTimeout(r,500))]);
if(P!==p)return;
if(c.state!=='running')throw new DOMException('','NotAllowedError');
s.connect(c.destination);
s.onended=()=>{if(P===p)stopPlay();};
p.t0=c.currentTime;
s.start();
}catch(e){if(P===p)failed(e);}
}
function playTick(){
if(!P||P.on)return;
const n=O.note(P.id);
if(n&&n.dl)return begin(n);
if(n&&performance.now()- P.at<ASK_MS)return;
const el=playB(P.id,P.el);
stopPlay();
ssTip.say(el,n&&n.state==='bad'?'The sound can’t be read on this computer.':'The sound didn’t come: try again.');
}
function rows(id){for(const r of document.querySelectorAll('.vrow'+ (id?'[data-vid="'+ id+ '"]':'')))paintRow(r);}
function paintRow(r){
const n=O.note(r.dataset.vid),on=!!P&&P.id===r.dataset.vid,p=r.firstChild;
if(!n)return;
const here=n.state==='ready'||n.state==='bad',at=on&&P.t0!=null?Math.min(P.ctx.currentTime- P.t0,n.len):0;
const text=here?(on?clock(at)+ ' / ':'')+ clock(Math.max(1,n.len)):n.state==='coming'?'On its way'+ (n.size?' '+ Math.floor(100*(n.bytes||0)/ n.size)+ '%':''):'Not here yet';
r.children[1].firstChild.style.transform='scaleX('+ (n.len?at/ n.len:0)+ ')';
if(r.lastChild.textContent!==text)r.lastChild.textContent=text;
const sig=on+ '|'+ here;
if(r.dataset.sig===sig)return;
r.dataset.sig=sig;
p.disabled=!here;
p.textContent=on?'Stop':'Play';
p.setAttribute('aria-label',(on?'Stop ':'Play ')+ n.u+ '’s voice note, '+ clock(Math.max(1,n.len)));
ssTip(p,{name:on?'Stop':'Play',does:'Only you hear it',why:'The sound is still on its way from '+ n.u+ '’s computer'});
}
function row(id){
const r=mk('div','vrow'),p=mk('button','vplay'),bar=mk('span','vbar');
p.type='button';
p.addEventListener('click',(e)=>{e.stopPropagation();play(id,p);});
bar.append(mk('i'));
r.dataset.vid=id;
r.append(p,bar,mk('span','vtime'));
paintRow(r);
return r;
}
async function bytes(url){
const got=await fetch(url);
if(!got.ok)throw new Error('the computer said '+ got.status);
return got.arrayBuffer();
}
async function wav16(sound){
const a=await new OfflineAudioContext(1,1,16000).decodeAudioData(sound);
const n=Math.min(a.length,(MAX+ 5)*16000),v=new DataView(new ArrayBuffer(44+ n*2)),ch=Array.from({length:a.numberOfChannels},(_,i)=>a.getChannelData(i));
const tag=(o,s)=>{for(let i=0;i<4;i++)v.setUint8(o+ i,s.charCodeAt(i));};
tag(0,'RIFF');v.setUint32(4,36+ n*2,true);tag(8,'WAVE');tag(12,'fmt ');v.setUint32(16,16,true);v.setUint16(20,1,true);v.setUint16(22,1,true);
v.setUint32(24,16000,true);v.setUint32(28,32000,true);v.setUint16(32,2,true);v.setUint16(34,16,true);tag(36,'data');v.setUint32(40,n*2,true);
for(let i=0;i<n;i++){let s=0;for(const c of ch)s+=c[i];v.setInt16(44+ i*2,Math.max(-1,Math.min(1,s/ ch.length))*32767,true);}
return new Blob([v.buffer],{type:'audio/wav'});
}
return{button,row,rows,play,upload,bytes,wav16,tick};
})();
