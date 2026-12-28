'use strict';
const $=(id)=>document.getElementById(id);
const root=document.documentElement;
try{const t=localStorage.getItem('ss-theme');if(t)root.dataset.theme=t;}catch(e){}
const keep=(k,v)=>{try{if(v===undefined)return localStorage.getItem(k)||'';localStorage.setItem(k,v);}catch(e){}return'';};
const MAX_BYTES=160*1024*1024- 4096;
const DONE_WAIT=30000;
let topic=null,engine=false,sse=false,clock=null,rec=null,saidAt=null,stopTimer=null;
const secure=window.isSecureContext&&!!(navigator.mediaDevices&&navigator.mediaDevices.getUserMedia);
const local=/^(127\.0\.0\.1|localhost)$/.test(location.hostname);
const ios=/iP(hone|ad|od)/.test(navigator.userAgent)||(navigator.platform==='MacIntel'&&navigator.maxTouchPoints>1);
const standalone=matchMedia('(display-mode: standalone)').matches||navigator.standalone===true;
const placeOf=(studio,song,room)=>[studio,song,room||'main'].join('/');
const mixKey=(x)=>x.studio+ '/'+ x.song;
let songs={};
try{songs=JSON.parse(keep('ss-phone-places')||'{}')||{};}catch(e){}
let takes=[],haveMix={},mixBuf=null;
const held=new Set();
let starting=false;
const online=()=>engine&&sse&&!!topic;
const ssKeysBus=new EventTarget();
function msg(t){$('msg').textContent=t||'';}
function conn(text,cls){const c=$('conn');c.textContent=text;c.className='conn '+ (cls||'');}
function post(a){
return fetch('api/action',{method:'POST',headers:{'Content-Type':'application/json','X-StudioSync':'1'},body:JSON.stringify(Object.assign({topic:'phonerec'},(a.start||a.nudge)&&topic?{showing:topic.showing}:{},a))})
.then((r)=>{if(!r.ok)throw new Error('the computer said '+ r.status);});
}
function clockText(s){const neg=s<0;s=Math.abs(s);const m=Math.floor(s/ 60);return(neg?'-':'')+ m+ ':'+ (s%60).toFixed(1).padStart(4,'0');}
async function syncClock(n){
let best=null;
for(let i=0;i<(n||8);i++){
const t0=performance.now();
const r=await fetch('api/time',{cache:'no-store'});
if(!r.ok)throw new Error(r.status===404?'the computer’s StudioSync extension is older':'no clock from the computer ('+ r.status+ ')');
const j=await r.json();
const t1=performance.now();
if(!best||t1- t0<best.rtt)best={rtt:t1- t0,off:j.now*1000- (t0+ t1)/ 2};
}
return best;
}
const linkNow=()=>(clock?(performance.now()+ clock.off)/ 1000:null);
const openedAt=Date.now();
setTimeout(()=>render(),5000);
function render(){
const p=topic;
$('older').hidden=!!p||!engine||Date.now()- openedAt<4500;
if(p)remember(p);
practiceList();
songList();
trackList();
modeUi();
mixUi();
$('where').textContent=online()?spot(p):'on this phone';
if(!p)return;
if(p.secure&&p.secure!==secureOf){secureOf=p.secure;secureLink();}
$('securelink').hidden=!p.secure;
if(p.said&&p.said_at!==saidAt){saidAt=p.said_at;if(!rec)msg(p.said);}
$('nudge').hidden=!p.last||!!rec;
heard(p);
if(listed!==(online()&&p.place))takeList();
if(rec&&rec.mode==='computer'&&p.playing)rec.sawPlaying=true;
if(rec&&rec.sawPlaying&&!p.playing&&!stopTimer)stopTimer=setTimeout(stop,1500);
}
let secureOf='';
async function secureLink(){
const url=await phonelink.link(secureOf);
$('securea').href=$('phonea').href=url;
const u=new URL(url);
if(ios&&!standalone&&!location.search&&u.origin===location.origin)history.replaceState(null,'',location.pathname+ u.search);
return url;
}
for(const id of['securea','phonea'])document.getElementById(id).addEventListener('click',(e)=>{e.preventDefault();secureLink().then((u)=>{location.href=u;});});
function remember(p){
const was=JSON.stringify(songs);
const at=(song,room,x)=>{const k=placeOf(p.studio,song,room);songs[k]=Object.assign(songs[k]||{},{studio:p.studio,studioName:p.studio_name,song,room},x);};
if(p.song){at(p.song,p.room,{tracks:p.tracks||[]});if(keep('ss-phone-front')!==p.place)keep('ss-phone-front',p.place);}
for(const m of p.mixes||[]){
at(m.song,'main',{});
for(const k in songs)if(mixKey(songs[k])===p.studio+ '/'+ m.song)songs[k].mix=m;
}
const now=JSON.stringify(songs);
if(now!==was)keep('ss-phone-places',now);
for(const t of takes)if(!t.place&&t.song===p.song&&p.room==='main'){Object.assign(t,{studio:p.studio,studioName:p.studio_name,room:p.room,place:p.place});save(t);}
}
function fill(sel,items,want){
const sig=JSON.stringify(items);
if(sel.dataset.sig===sig)return;
sel.dataset.sig=sig;
sel.replaceChildren(...items.map((i)=>{const o=document.createElement('option');o.value=i.value;o.textContent=i.text;o.disabled=!!i.disabled;return o;}));
const ok=items.find((i)=>i.value===want&&!i.disabled)||items.find((i)=>!i.disabled);
if(ok)sel.value=ok.value;
}
function spot(x){
const p=topic&&topic.place!==placeOf(x.studio,x.song,x.room)?topic:null;
return(x.song||'')+ (x.room!=='main'||(p&&p.studio===x.studio&&p.song===x.song)?' / '+ (x.room||'main'):'')+ (p&&p.studio!==x.studio&&x.studioName?' in '+ x.studioName:'');
}
function songList(){
const places=Object.keys(songs).sort((a,z)=>a.localeCompare(z));
fill($('song'),places.map((k)=>({value:k,text:spot(songs[k])+ (online()&&k===topic.place?' (open on the computer)':'')})),$('song').value||keep('ss-rec-song')||keep('ss-phone-front'));
}
const curSong=()=>$('song').value;
const songName=(place)=>(songs[place]?spot(songs[place]):'');
const tracksFor=(place)=>(topic&&place===topic.place?topic.tracks:songs[place]&&songs[place].tracks)||[];
function trackList(){
const list=tracksFor(curSong());
fill($('track'),list.map((t)=>({value:t.guid,text:t.name+ (t.may?'':' ('+ (t.why||'not yours')+ ')'),disabled:!t.may})),$('track').value||keep('ss-rec-track'));
$('trackwhy').textContent=!list.length?'No tracks known for this project yet: open the page once while the computer has it open.'
:list.some((t)=>t.may)?'':'No track here is yours to record on in this room (claims, or the room’s rules).';
}
function modeUi(){
const can=online()&&curSong()===topic.place,along=$('along');
along.options[0].disabled=!can;
if(!can&&along.value==='computer')along.value='phone';
if(can&&!along.dataset.picked&&!rec)along.value=keep('ss-rec-along')||'computer';
const phone=along.value==='phone',midi=$('what').value==='midi';
for(const e of document.querySelectorAll('.phoneonly'))e.hidden=!phone;
for(const e of document.querySelectorAll('.componly'))e.hidden=phone;
for(const e of document.querySelectorAll('.audioonly'))e.hidden=midi;
for(const e of document.querySelectorAll('.midionly'))e.hidden=!midi;
if(topic&&curSong()===topic.place&&online())$('from').placeholder=clockText(topic.pos||0)+ ' (the computer’s cursor)';
else $('from').placeholder='0:00.0';
}
function mixUi(){
const song=curSong(),have=songs[song]&&haveMix[mixKey(songs[song])],there=songs[song]&&songs[song].mix;
const mb=(n)=>(n/ 1048576).toFixed(n<10485760?1:0)+ ' MB';
let text,get=false;
if(have&&(!there||have.id===there.id))text='The mix on this phone: '+ have.file;
else if(have){text='On this phone: '+ have.file+ '. A newer mix is on the computer: '+ there.file+ ' ('+ mb(there.bytes)+ ').';get=true;}
else if(there){text='Not on this phone yet: '+ there.file+ ' ('+ mb(there.bytes)+ ').';get=true;}
else text=online()?'No mix of this project yet: render one on the computer (History > Mixes).':'No mix of this project on this phone.';
$('mixinfo').textContent=text;
$('getmix').hidden=!get||!online()||!!fetching;
$('getmix').textContent=have?'Get the newer mix':'Keep it on this phone';
if(get&&online()&&song===topic.place&&$('along').value==='phone'&&!fetching&&!tried[there.id]){tried[there.id]=true;getMix(song);}
}
let pracSig='';
function practiceList(){
const list=online()&&Array.isArray(topic.practice)?topic.practice:[],sig=JSON.stringify(list);
if(sig===pracSig)return;
pracSig=sig;
$('practice').hidden=!list.length;
$('pracs').replaceChildren(...list.map((m)=>{
const li=document.createElement('li'),name=document.createElement('div'),a=document.createElement('audio');
name.textContent=m.file.replace(/\.wav$/i,'');
a.controls=true;a.preload='none';a.src='api/file?id='+ encodeURIComponent(m.id);
li.append(name,a);
return li;
}));
}
const tried={};
let fetching=null;
function getMix(song){
const m=songs[song]&&songs[song].mix;
if(!m||fetching)return;
const place=mixKey(songs[song]);
fetching=song;
mixUi();
const x=new XMLHttpRequest();
x.open('GET','api/file?id='+ encodeURIComponent(m.id));
x.responseType='blob';
x.onprogress=(e)=>{if(e.lengthComputable)msg('Getting the mix… '+ Math.round(e.loaded*100/ e.total)+ '%');};
const done=(text)=>{fetching=null;msg(text);mixUi();};
x.onload=()=>{
if(x.status!==200)return done('The mix didn’t come ('+ x.status+ '): the computer may have a newer one by now.');
phonefile.put('mixes',{place,id:m.id,file:m.file,blob:x.response})
.then(()=>{haveMix[place]={id:m.id,file:m.file};persist();done('The mix is on this phone: '+ m.file);})
.catch((e)=>done('Couldn’t keep the mix on this phone: '+ e.message));
};
x.onerror=()=>done('The mix didn’t come: the connection dropped.');
x.send();
}
const persist=()=>{try{if(navigator.storage&&navigator.storage.persist)navigator.storage.persist();}catch(e){}};
const parseClock=(s)=>{const m=/^\s*(?:(\d+):)?(\d+(?:\.\d*)?)\s*$/.exec(s||'');return m?(+(m[1]||0))*60+ +m[2]:null;};
function tick(){
const p=topic,now=linkNow();
let pos=parseClock($('from').value)||0,state=online()?'':'no studio computer: takes stay on this phone',cls='';
if(rec&&rec.mode==='phone'&&rec.startAt!=null){
pos=rec.from+ (rec.ctx.currentTime- rec.startAt);
state=pos<rec.from?'starting':rec.src?'the mix, on this phone':'on this phone, no mix';
}else if(p&&online()&&(rec?rec.mode==='computer':$('along').value==='computer')){
pos=p.playing&&now?p.pos+ (now- p.at):p.pos;
state=p.playing?'playing, bar '+ p.bar:'stopped, bar '+ p.bar;
if(p.due&&now&&now<p.due){state='starts in '+ (p.due- now).toFixed(1)+ ' s';cls='count';}
else if(p.playing&&p.cue!=null&&pos<p.cue){state='count-in: '+ (p.cue- pos).toFixed(1)+ ' s';cls='count';}
}
if(rec){state=(state?state+ ' · ':'')+ 'recording here '+ clockText((performance.now()- rec.startedAt)/ 1000);cls=cls||'live';}
$('pos').textContent=clockText(pos);
$('state').textContent=state||'stopped';
$('big').className='big '+ cls;
if(rec&&rec.kind==='wav'&&rec.frames*4*rec.channels>MAX_BYTES)stop();
requestAnimationFrame(tick);
}
function show(s){
if(!s)return;
const back=!online();
sse=true;
engine=!!s.engine;
conn(s.engine?'live':'Live sync isn’t running',s.engine?'ok':'bad');
const t=s.topics||{};
if(t.phonerec){topic=t.phonerec;topic.place=placeOf(topic.studio,topic.song,topic.room);}
render();
if(back)sendNow();else pump();
dispatchEvent(new CustomEvent('ss-state',{detail:s}));
}
const away=(out)=>{sse=false;conn(out===true?'not signed in: takes stay on this phone':'offline: takes stay on this phone','bad');if(out===true&&!rec)msg(phonelink.OUT);render();};
if(window.EventSource){
phonelink.events('api/events',(e)=>{try{show(JSON.parse(e.data));}catch(err){}},away);
}else{
const poll=()=>fetch('api/state').then((r)=>r.json()).then(show).catch(away).finally(()=>setTimeout(poll,2000));
poll();
}
const unsent=()=>takes.filter((t)=>t.state!=='in'&&t.blob).slice(0,20).map((t)=>({cid:t.cid,who:t.who||undefined,title:t.title||undefined,tname:t.tname||undefined,
len:t.len,song:t.song,room:t.room,sending:t===sending||undefined,said:t.state==='refused'?String(t.said||'?').slice(0,400):undefined}));
let sending=null;
const want=()=>post({want:true,held:unsent()}).catch(()=>{});
want();
setInterval(want,10000);
setInterval(()=>{if(rec&&rec.mode==='computer')post({alive:true}).catch(()=>{});},2000);
setInterval(()=>{if(!rec&&document.visibilityState==='visible')syncClock(4).then((c)=>{clock=c;}).catch(()=>{});},15000);
syncClock().then((c)=>{clock=c;}).catch(()=>{});
requestAnimationFrame(tick);
function firstHeard(ctx,ctxTime,inLat){
const ts=ctx.getOutputTimestamp?ctx.getOutputTimestamp():null;
let perf=performance.now()- (ctx.currentTime- ctxTime)*1000;
const byTs=ts&&ts.performanceTime>0?ts.performanceTime+ (ctxTime- ts.contextTime)*1000- (ctx.outputLatency||ctx.baseLatency||0)*1000:null;
if(byTs!=null&&Math.abs(byTs- perf)<200)perf=byTs;
return(perf- (inLat||0)*1000+ clock.off)/ 1000;
}
async function openInput(){
let pick=$('chans').value;
const dev=$('input').value;
const audio={channelCount:{ideal:2},echoCancellation:false,noiseSuppression:false,autoGainControl:false};
if(dev)audio.deviceId={exact:dev};
const stream=await navigator.mediaDevices.getUserMedia({audio});
const s=stream.getAudioTracks()[0].getSettings?stream.getAudioTracks()[0].getSettings():{};
$('inputwhy').textContent='';
if(pick!=='0'&&s.channelCount===1){$('inputwhy').textContent='This input gives the page one channel: recording it as input 1.';pick='0';}
devices();
return{stream,pick:pick==='0'?0:pick==='1'?1:pick,channels:pick==='stereo'?2:1};
}
async function startCapture(ctx,input){
const stream=input.stream;
const settings=stream.getAudioTracks()[0].getSettings?stream.getAudioTracks()[0].getSettings():{};
const inLat=typeof settings.latency==='number'?settings.latency:null;
const r={stream,inLat,startedAt:performance.now(),t0:null,first:null,frames:0,chunks:[],channels:input.channels};
if(window.AudioWorkletNode&&ctx){
await ctx.audioWorklet.addModule('recworklet.js');
const src=ctx.createMediaStreamSource(stream);
const node=new AudioWorkletNode(ctx,'ss-rec',{numberOfInputs:1,numberOfOutputs:1,channelCount:2,channelCountMode:'max',
channelInterpretation:'discrete',processorOptions:{pick:input.pick}});
const mute=ctx.createGain();
mute.gain.value=0;
src.connect(node);node.connect(mute);mute.connect(ctx.destination);
Object.assign(r,{kind:'wav',ctx,node,rate:ctx.sampleRate});
r.done=new Promise((res)=>{
node.port.onmessage=(e)=>{
const d=e.data;
if(d.first!==undefined){r.first=d.first;if(clock)r.t0=firstHeard(ctx,d.first,inLat);}
if(d.samples&&d.samples.length){r.chunks.push(d.samples);r.frames+=d.samples.length/ r.channels;}
if(d.done)res();
};
});
if(ctx.state==='suspended')await ctx.resume();
return r;
}
if(ctx&&ctx.state==='suspended')await ctx.resume();
const mr=new MediaRecorder(stream);
const type=mr.mimeType||'';
Object.assign(r,{kind:/webm/.test(type)?'webm':/ogg/.test(type)?'ogg':'mp4',mr,type,channels:1});
mr.ondataavailable=(e)=>{if(e.data.size)r.chunks.push(e.data);};
r.done=new Promise((res)=>{mr.onstop=res;});
const began=()=>{if(clock)r.t0=linkNow()- (inLat||0);if(ctx)r.first=ctx.currentTime;};
mr.onstart=began;
mr.start(1000);
began();
return r;
}
async function startMidi(){
const want=$('midiin').value;
let ins=[];
if(navigator.requestMIDIAccess){
try{ins=[...(await navigator.requestMIDIAccess()).inputs.values()].filter((i)=>!want||i.id===want);}catch(e){ins=[];}
}
const r={kind:'mid',events:[],startedAt:performance.now(),channels:1};
const on=(e)=>{const st=e.data[0];if(st>=0x80&&st<0xf0)r.events.push({p:e.timeStamp,data:Array.from(e.data)});};
const screen=(e)=>{const d=e.detail;if(d&&d.data[0]>=0x80&&d.data[0]<0xf0)r.events.push({p:d.p,data:d.data.slice(0,3)});};
for(const i of ins)i.addEventListener('midimessage',on);
ssKeysBus.addEventListener('midi',screen);
r.off=()=>{for(const i of ins)i.removeEventListener('midimessage',on);ssKeysBus.removeEventListener('midi',screen);};
return r;
}
function mixAt(r,P){
const ts=r.ctx.getOutputTimestamp?r.ctx.getOutputTimestamp():null;
const c=ts&&ts.performanceTime>0?ts.contextTime+ (P- ts.performanceTime)/ 1000
:r.ctx.currentTime- (r.ctx.outputLatency||r.ctx.baseLatency||0)- (performance.now()- P)/ 1000;
return r.from+ (c- r.startAt);
}
async function mixBuffer(ctx,place){
const key=songs[place]&&mixKey(songs[place]);
const m=key&&await phonefile.get('mixes',key);
if(!m)throw new Error('there’s no mix of this project on this phone'+ (online()?': press Keep it on this phone first':''));
if(mixBuf&&mixBuf.key===key&&mixBuf.id===m.id)return mixBuf.buffer;
const buffer=await ctx.decodeAudioData(await m.blob.arrayBuffer());
mixBuf={key,id:m.id,buffer};
return buffer;
}
function startMix(ctx,buffer,r){
const want=parseClock($('from').value);
const from=want!=null?want:topic&&r.place===topic.place&&online()?topic.pos||0:0;
r.from=Math.max(0,buffer?Math.min(from,buffer.duration- 0.5):from);
r.startAt=ctx.currentTime+ 0.3;
if(!buffer)return;
const src=ctx.createBufferSource();
src.buffer=buffer;
src.connect(window.ssPhoneOut?ssPhoneOut(ctx,r):ctx.destination);
r.src=src;
src.onended=()=>{if(rec===r)stop();};
src.start(r.startAt,r.from);
}
function upload(blob,progress){
return new Promise((res,rej)=>{
const x=new XMLHttpRequest();
x.open('POST','api/upload');
x.setRequestHeader('X-StudioSync','1');
x.setRequestHeader('Content-Type','application/octet-stream');
x.upload.onprogress=(e)=>{if(e.lengthComputable)progress(Math.round(e.loaded*100/ e.total));};
x.onload=()=>{try{const j=JSON.parse(x.responseText);if(x.status===200&&j.ok)return res(j.id);}catch(e){}rej(new Error(x.status===413?'the take is too long for one upload':x.status===503?'the computer is busy with other uploads':'the computer said '+ x.status));};
x.onerror=()=>rej(new Error('the connection dropped'));
x.send(blob);
});
}
let lock=null;
async function go(again){
if(rec||starting)return;
const track=$('track').value,place=curSong(),mode=$('along').value,midi=$('what').value==='midi';
if(!track)return msg('Pick a track you may record on.');
keep('ss-rec-track',track);keep('ss-rec-song',place);keep('ss-rec-name',$('singer').value.trim());
const ctx=(!midi||mode==='phone')&&window.AudioContext?new AudioContext({latencyHint:'interactive'}):null;
$('go').disabled=true;
starting=true;
if(again)held.add(again.cid);
let r=null;
try{
let buffer=null;
if(mode==='phone'){msg('Getting the mix ready…');buffer=midi?await mixBuffer(ctx,place).catch(()=>null):await mixBuffer(ctx,place);}
if(mode==='computer')clock=await syncClock();
if(!midi)msg('Getting the input ready…');
r=midi?await startMidi():await startCapture(ctx,await openInput());
const t=tracksFor(place).find((x)=>x.guid===track),{studio,studioName,song,room}=songs[place];
Object.assign(r,{track,place,studio,studioName,song,room,mode,ctx,again,tname:t?t.name:''});
if(ctx&&ctx.state==='suspended')await ctx.resume();
if(mode==='phone')startMix(ctx,buffer,r);
else{r.perf0=performance.now();await post({start:{track,bars:+$('bars').value},alive:true});}
rec=r;
stopTimer=null;
try{lock=navigator.wakeLock?await navigator.wakeLock.request('screen'):null;}catch(e){lock=null;}
$('go').hidden=true;$('stop').hidden=false;$('nudge').hidden=true;
msg(midi?'Recording MIDI: a keyboard plugged in, or the Play view’s keys and pads. Press Stop when you’re done.':r.kind==='wav'?'Recording (lossless). Press Stop when you’re done.'
:'Recording, compressed: this browser can’t record lossless.');
}catch(e){
msg('Couldn’t start: '+ (e.name==='NotAllowedError'?(midi?'MIDI':'the microphone')+ ' was refused (the browser’s site settings)':e.message));
if(r){if(r.stream)r.stream.getTracks().forEach((x)=>x.stop());if(r.off)r.off();}
if(ctx)ctx.close();
rec=null;
if(again)held.delete(again.cid);
}finally{starting=false;$('go').disabled=false;}
}
async function stop(){
if(!rec)return;
const r=rec,P=performance.now();
rec=null;
clearTimeout(stopTimer);stopTimer=null;
$('stop').hidden=true;
if(r.mode==='computer')post({stop:true}).catch(()=>{});
let take=null;
if(r.kind==='mid'){r.off();take=midiTake(r,P);}
else{
if(r.node)r.node.port.postMessage('stop');else if(r.mr.state!=='inactive')r.mr.stop();
await Promise.race([r.done,new Promise((res)=>setTimeout(res,1500))]);
r.stream.getTracks().forEach((t)=>t.stop());
take=audioTake(r);
}
if(r.src)try{r.src.onended=null;r.src.stop();}catch(e){}
if(r.ctx)r.ctx.close();
if(lock){lock.release().catch(()=>{});lock=null;}
$('go').hidden=false;
const old=r.again;
if(!take){if(old)held.delete(old.cid);return msg('Nothing was recorded.'+ (old?' The take before is still here.':''));}
takes.unshift(take);
takeList();
want();
let kept=true;
try{await phonefile.put('takes',take);persist();}catch(e){kept=false;msg('Couldn’t keep the take on this phone ('+ e.message+ '): it goes only while this page stays open.');}
if(old){
if(kept&&(old.state==='pending'||old.state==='refused'))forget(old);
held.delete(old.cid);
}
if(kept)msg(online()&&take.place===topic.place?'Sending the take…':'Kept on this phone: it goes in when the computer answers with '+ spot(take)+ ' open in front.');
sendNow();
}
const extraMs=()=>{const v=parseFloat($('extra').value);return isFinite(v)?v:0;};
function base(r,x){
return Object.assign({cid:phonefile.id(),place:r.place,studio:r.studio,studioName:r.studioName,song:r.song,room:r.room,track:r.track,tname:r.tname,who:keep('ss-rec-name'),title:'',when:new Date().toISOString(),
created:Date.now(),state:'pending',nudge:0},x);
}
function audioTake(r){
const len=r.kind==='wav'?r.frames/ r.rate:(performance.now()- r.startedAt)/ 1000;
if(len<0.2)return null;
let pos=null,err;
if(r.mode==='phone'){
const out=r.ctx.outputLatency||r.ctx.baseLatency||0;
pos=r.from+ (r.first- r.startAt)- (r.inLat||0)- out- extraMs()/ 1000;
err=Math.round(5+ (r.inLat==null?40:15)+ (r.ctx.outputLatency?5:25)+ (r.kind==='wav'?0:40));
}else err=Math.round(clock.rtt/ 2+ 5+ (r.inLat==null?30:10)+ (r.kind==='wav'?0:40));
const blob=r.kind==='wav'?phonefile.wav(r.chunks,r.frames,r.rate,r.channels,pos,'StudioSync take: '+ r.song+ ' / '+ r.tname,keep('ss-rec-name'))
:new Blob(r.chunks,{type:r.type});
return base(r,{kind:r.kind,blob,pos,t0:r.mode==='phone'?null:r.t0,len,err});
}
function midiTake(r,P){
if(!r.events.length)return null;
let evs,len,t0=null,pos=null;
if(r.mode==='phone'){
pos=r.from;
evs=r.events.map((e)=>({t:mixAt(r,e.p)- r.from,data:e.data})).filter((e)=>e.t>=0);
len=mixAt(r,P)- r.from;
}else{
t0=(r.perf0+ clock.off)/ 1000;
evs=r.events.map((e)=>({t:(e.p- r.perf0)/ 1000,data:e.data})).filter((e)=>e.t>=0);
len=(P- r.perf0)/ 1000;
}
if(!evs.length||len<0.2)return null;
return base(r,{kind:'mid',blob:phonefile.smf(evs,len),pos,t0,len,err:r.mode==='phone'?10:Math.round(clock.rtt/ 2+ 10)});
}
const label=(t)=>(t.title||t.tname||'take')+ (t.kind==='mid'?' (MIDI)':'');
const save=(t)=>phonefile.put('takes',t).catch((e)=>msg('Couldn’t keep the change on this phone: '+ e.message));
const saving=(t)=>{const d=topic&&topic.done&&topic.done[t.cid];return!!(d&&d.saving&&d.id===t.up);};
let pumping=false,upRest=null,upWait=0;
function sendNow(){clearTimeout(upRest);upRest=null;pump();}
async function pump(){
if(pumping||upRest||!online()||rec)return;
pumping=true;
try{
for(const t of takes.slice().reverse()){
if(!online())break;
if(t.state==='sent'&&!saving(t)&&Date.now()- t.sentAt>DONE_WAIT)t.state='pending';
if(t.state!=='pending'||t.place!==topic.place||!t.blob||held.has(t.cid))continue;
if(t.blob.size>MAX_BYTES){Object.assign(t,{state:'refused',said:'too long for one upload'});save(t);continue;}
sending=t;want();
const id=await upload(t.blob,(pct)=>msg('Sending '+ label(t)+ '… '+ pct+ '%'));
sending=null;
await post({take:{id,cid:t.cid,track:t.track,tname:t.tname||undefined,studio:t.studio,song:t.song,room:t.room,kind:t.kind,len:t.len,err:t.err,
name:t.who||undefined,title:t.title||undefined,when:t.when,
pos:t.pos!=null?t.pos+ (t.nudge||0)/ 1000:undefined,t0:t.pos==null?t.t0:undefined}});
Object.assign(t,{state:'sent',sentAt:Date.now(),up:id});
upWait=0;
await save(t);
msg('Sent '+ label(t)+ ': it goes in on the computer in a moment.');
takeList();
}
}catch(e){
upWait=Math.min(upWait*2||5000,300000);
upRest=setTimeout(sendNow,upWait);
msg('A take didn’t get there ('+ e.message+ '). It’s kept on this phone and goes again in '+ (upWait<60000?upWait/ 1000+ ' s':Math.round(upWait/ 60000)+ ' min')+ ', or press Send again.');
takeList();
}finally{sending=null;pumping=false;}
}
function heard(p){
let changed=false;
for(const t of takes){
const d=p.done&&p.done[t.cid];
if(!d||t.state==='in'||!(d.ok||(t.state==='sent'&&d.id===t.up)))continue;
if(d.saving){changed=true;continue;}
Object.assign(t,d.ok?{state:'in',said:d.said,blob:null}:{state:d.wait?'pending':'refused',said:d.said});
save(t);
changed=true;
}
if(changed)takeList();
}
const forget=(t)=>{takes=takes.filter((x)=>x!==t);phonefile.del('takes',t.cid).catch(()=>{});takeList();};
function saveFile(t){
const a=document.createElement('a'),u=URL.createObjectURL(t.blob);
a.href=u;a.download='StudioSync take '+ t.when.slice(0,19).replace(/[:T]/g,'-')+ '.'+ (t.kind==='mp4'?'m4a':t.kind);
a.click();
setTimeout(()=>URL.revokeObjectURL(u),60000);
}
let listed=null;
function takeList(){
const ul=$('takes'),song=curSong(),mine=takes.filter((t)=>t.place===song),away={};
listed=online()&&topic.place;
$('notakes').hidden=mine.length>0;
for(const t of takes)if(t.place!==song&&t.blob){const s=spot(t);away[s]=(away[s]||0)+ 1;}
$('waiting').textContent=Object.keys(away).map((s)=>away[s]+ (away[s]>1?' takes wait':' take waits')+ ' for '+ s+ ' to be open on the computer.').join(' ');
const btn=(text,fn)=>{const b=document.createElement('button');b.type='button';b.textContent=text;b.addEventListener('click',fn);return b;};
ul.replaceChildren(...mine.map((t)=>{
const li=document.createElement('li');
li.className=t.state;
const open=t.state==='pending'||t.state==='refused';
const name=document.createElement('input');
name.value=t.title||'';name.placeholder=(t.who?t.who+ ', ':'')+ (t.tname||'a track')+ (t.kind==='mid'?', MIDI':'');
name.maxLength=32;name.disabled=!open;name.setAttribute('aria-label','The take’s name');
name.addEventListener('change',()=>{t.title=name.value.trim();save(t);});
const meta=document.createElement('div');
meta.className='dim small';
const where=t.pos!=null?'at '+ clockText(t.pos+ (t.nudge||0)/ 1000)+ (t.nudge?' (nudged '+ (t.nudge>0?'+':'')+ t.nudge+ ' ms)':''):'placed by the computer';
const state={pending:online()&&t.place===topic.place?'going to the computer':'waiting for the computer, with '+ spot(t)+ ' open in front',
sent:saving(t)?'being saved on the computer…':'sent, going in…',in:'in the project'+ (t.said?': '+ t.said:''),refused:'not put in: '+ (t.said||'?')}[t.state];
meta.textContent=(t.tname||'')+ ' · '+ where+ ' · '+ clockText(t.len)+ ' long · '+ state;
const row=document.createElement('div');
row.className='row';
if(open&&t.pos!=null)for(const ms of[-20,-5,5,20])row.append(btn((ms>0?'+':'')+ ms,()=>{t.nudge=(t.nudge||0)+ ms;save(t);takeList();}));
if(t.blob&&(t.state==='refused'||(upRest&&t.state==='pending'&&t.place===topic.place)))row.append(btn('Send again',()=>{t.state='pending';save(t);sendNow();takeList();}));
if(open&&t.blob)row.append(btn('Save a copy',()=>saveFile(t)));
row.append(btn('Retake',()=>retake(t)));
row.append(btn('Delete',async()=>{
if(open&&t.blob&&!(await ssAsk.confirm('Delete this take? It isn’t in the project yet.',{yes:'Delete the take',danger:true})))return;
forget(t);
}));
li.append(name,meta,row);
return li;
}));
}
function retake(t){
if(rec||starting)return;
$('song').value=t.place;songList();trackList();takeList();
$('track').value=t.track;
if(t.pos!=null)$('from').value=clockText(Math.max(0,t.pos+ (t.nudge||0)/ 1000));
go(t);
}
async function devices(){
if(!navigator.mediaDevices||!navigator.mediaDevices.enumerateDevices)return;
const list=(await navigator.mediaDevices.enumerateDevices()).filter((d)=>d.kind==='audioinput'&&d.deviceId&&d.deviceId!=='default');
fill($('input'),[{value:'',text:'the phone’s own choice'},...list.map((d,i)=>({value:d.deviceId,text:d.label||'input '+ (i+ 1)}))],$('input').value||keep('ss-rec-input'));
}
async function midiInputs(){
if(!navigator.requestMIDIAccess)return;
try{
const access=await navigator.requestMIDIAccess();
const list=[...access.inputs.values()];
fill($('midiin'),[{value:'',text:'every MIDI keyboard plugged in'},...list.map((i)=>({value:i.id,text:i.name||i.id}))],$('midiin').value);
access.onstatechange=()=>midiInputs();
}catch(e){msg('MIDI wasn’t allowed: '+ e.message);}
}
$('singer').value=keep('ss-rec-name');
$('insecure').hidden=secure;
$('phone').hidden=secure&&!local;
$('go').disabled=!secure;
$('go').addEventListener('click',()=>go());
$('stop').addEventListener('click',stop);
$('song').addEventListener('change',()=>{keep('ss-rec-song',curSong());render();takeList();});
$('along').addEventListener('change',()=>{$('along').dataset.picked='1';keep('ss-rec-along',$('along').value);render();});
$('what').addEventListener('change',()=>{render();if($('what').value==='midi')midiInputs();});
$('input').addEventListener('change',()=>keep('ss-rec-input',$('input').value));
$('chans').addEventListener('change',()=>keep('ss-rec-chans',$('chans').value));
$('extra').addEventListener('change',()=>keep('ss-rec-extra',String(extraMs())));
$('getmix').addEventListener('click',()=>getMix(curSong()));
$('chans').value=keep('ss-rec-chans')||'0';
$('extra').value=keep('ss-rec-extra')||'0';
$('whatrow').hidden=false;
if(navigator.mediaDevices&&navigator.mediaDevices.addEventListener)navigator.mediaDevices.addEventListener('devicechange',devices);
devices().catch(()=>{});
if('serviceWorker'in navigator&&window.isSecureContext)navigator.serviceWorker.register('phone-sw.js').catch(()=>{});
if(ios){const m=document.querySelector('link[rel="manifest"]');if(m)m.remove();}
let installEv=null;
$('installrow').hidden=standalone||!secure||local||!ios;
$('ioshint').hidden=!ios;
addEventListener('beforeinstallprompt',(e)=>{e.preventDefault();installEv=e;$('installrow').hidden=standalone;$('install').hidden=false;});
$('install').addEventListener('click',()=>{if(installEv)installEv.prompt();installEv=null;$('install').hidden=true;});
Promise.all([phonefile.all('takes'),phonefile.all('mixes')]).then(([t,m])=>{
takes=t.sort((a,z)=>z.created- a.created);
for(const x of m)haveMix[x.place]={id:x.id,file:x.file};
render();takeList();pump();
}).catch((e)=>msg('This phone’s storage isn’t available ('+ e.message+ '): takes go only while the page is open.'));
render();
$('setup').addEventListener('click',()=>post({setup:true}).then(()=>msg('Asked the computer to set it up…')).catch((e)=>msg(e.message)));
$('copy').addEventListener('click',async()=>{
const u=secureOf?await secureLink():'';
if(!topic||!topic.secure)return msg('The computer has no Tailscale name for this yet (MagicDNS on?).');
(navigator.clipboard?navigator.clipboard.writeText(u):Promise.reject(new Error())).then(()=>msg('Copied: send it to the phone.')).catch(()=>msg('Copy it from the link above.'));
});
for(const b of document.querySelectorAll('#nudge button'))b.addEventListener('click',()=>post({nudge:+b.dataset.ms}).catch((e)=>msg(e.message)));
addEventListener('beforeunload',(e)=>{if(rec){e.preventDefault();e.returnValue='';}});
