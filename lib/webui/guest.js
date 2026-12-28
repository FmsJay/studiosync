'use strict';
const $=(id)=>document.getElementById(id);
const keep=(k,v)=>{try{if(v===undefined)return localStorage.getItem(k);localStorage.setItem(k,v);}catch(e){}return null;};
const S={topic:null,ctx:null,node:null,stream:null,ws:null,map:[],rec:null,rate:0,rt:null,test:null,muted:false,joined:false,ended:false,takes:[]};
const MAX_TAKE_BYTES=150*1024*1024;
const KEEP_BYTES=1024*1024*1024;
function say(t){$('msg').textContent=t||'';}
function conn(text,cls){const c=$('conn');c.textContent=text;c.className='conn '+ (cls||'');}
function post(a){
return fetch('api/guest/action',{method:'POST',headers:{'Content-Type':'application/json','X-StudioSync':'1'},body:JSON.stringify(a)})
.then((r)=>{if(!r.ok)throw new Error(r.status===503?'busy: try again':'the computer said '+ r.status);});
}
function clock(s){const m=Math.floor(s/ 60);return m+ ':'+ (s%60).toFixed(1).padStart(4,'0');}
function findLatency(clicks,got,rate){
const lates=[];
for(let i=0;i<clicks.length;i++){
const from=clicks[i],to=from+ Math.round(rate*0.45);
let peak=0,floor=0;
for(let f=from- Math.round(rate*0.04);f<from;f++){const v=got(f);if(v!==undefined)floor=Math.max(floor,Math.abs(v));}
for(let f=from;f<to;f++){const v=got(f);if(v!==undefined)peak=Math.max(peak,Math.abs(v));}
if(peak<0.02||peak<floor*3)continue;
for(let f=from;f<to;f++){
const v=got(f);
if(v!==undefined&&Math.abs(v)>=floor+ (peak- floor)*0.5){if(f- from>=rate*0.001)lates.push(f- from);break;}
}
}
if(lates.length<3)return null;
lates.sort((a,z)=>a- z);
return lates[(lates.length- 1)>>1];
}
const SLIP=0.005,SHORT=0.02,FADE=0.003,FAR=10;
function follow(map,f,frames,rate){
const cues=[];
let g=null;
for(const[at,t,first]of map){
if(!g||first||at- g.f>=rate)cues.push(g={f:at,offs:[]});
g.offs.push(t*rate- at);
}
if(!cues.length)return null;
for(const c of cues)c.off=c.offs.sort((a,z)=>a- z)[c.offs.length>>1];
let k=0,out=0,lost=false;
while(k+ 1<cues.length&&cues[k+ 1].f<=f)k++;
let base=cues[k].off,moved=0,parts=[{from:0,at:0}];
for(const c of cues.slice(k+ 1)){
const i=c.f- f,d=Math.round(c.off- base)- moved;
if(i>=frames)break;
if(Math.abs(d)<=SLIP*rate)continue;
if(Math.abs(d)>FAR*rate){lost=true;continue;}
const at=i+ moved+ d,again=d>0&&d<SHORT*rate?d:0;
let p=parts[parts.length- 1];
p.n=Math.min(i- p.from,at- p.at);
while(p&&p.n<SHORT*rate){parts.pop();p=parts[parts.length- 1];}
moved+=d;
if(!p){base=c.off;moved=0;out=0;parts=[{from:0,at:0}];continue;}
out+=Math.max(0,-d);
parts.push({from:i- again,at:at- again});
}
const p=parts[parts.length- 1];
p.n=frames- p.from;
return{t:(f+ base)/ rate,parts,frames:p.at+ p.n,out,lost};
}
function laid(chunks,channels,parts,rate){
const res=[],X=Math.round(FADE*rate),v=(i,c)=>chunks[i>>9][(i&511)*channels+ c];
parts.forEach((p,j)=>{
const q=parts[j+ 1],end=p.from+ p.n- (q?X:0);
for(let i=p.from;i<end;){const to=Math.min(end,(i|511)+ 1);res.push(chunks[i>>9].subarray((i&511)*channels,(to- 1&511)*channels+ channels));i=to;}
if(!q)return;
const n=q.at- p.at- p.n+ X,join=new Float32Array(n*channels);
for(let i=0;i<n;i++)for(let c=0;c<channels;c++){
join[i*channels+ c]=(i<X?v(end+ i,c)*(1- i/ X):0)+ (i>=n- X?v(q.from- n+ i,c)*(i- n+ X)/ X:0);
}
res.push(join);
});
return res;
}
function roundTrip(){
const m=Number(keep(rtKey()));
if(m>0)return{frames:Math.round(m*S.rate),measured:true};
const st=S.stream&&S.stream.getAudioTracks()[0].getSettings?S.stream.getAudioTracks()[0].getSettings():{};
const est=(S.ctx.outputLatency||S.ctx.baseLatency||0.01)+ (typeof st.latency==='number'?st.latency:0.01);
return{frames:Math.round(est*S.rate),measured:false};
}
const rtKey=()=>'ss-guest-rt '+ ($('input').value||'default')+ ' '+ ($('output').value||'default');
async function devices(){
if(!navigator.mediaDevices||!navigator.mediaDevices.enumerateDevices)return;
const list=await navigator.mediaDevices.enumerateDevices();
for(const[id,kind,none]of[['input','audioinput','Default input'],['output','audiooutput','Default output']]){
const sel=$(id),was=sel.value||keep('ss-guest-'+ id)||'';
sel.replaceChildren(new Option(none,''));
for(const d of list)if(d.kind===kind&&d.deviceId&&d.deviceId!=='default')sel.append(new Option(d.label||kind+ ' '+ (sel.length),d.deviceId));
sel.value=[...sel.options].some((o)=>o.value===was)?was:'';
}
$('outrow').hidden=!(window.AudioContext&&AudioContext.prototype.setSinkId);
}
async function openInput(){
const audio={channelCount:{ideal:2},echoCancellation:false,noiseSuppression:false,autoGainControl:false,latency:{ideal:0}};
if($('input').value)audio.deviceId={exact:$('input').value};
const stream=await navigator.mediaDevices.getUserMedia({audio});
const st=stream.getAudioTracks()[0].getSettings?stream.getAudioTracks()[0].getSettings():{};
$('inputwhy').textContent=st.channelCount===1&&$('chans').value!=='0'?'This input gives the browser one channel: input 1 is used.':
st.echoCancellation?'The browser kept echo cancellation on for this input: use headphones and another browser if it sounds processed.':'';
return stream;
}
const pickOf=()=>{const v=$('chans').value;return v==='1'?1:v==='stereo'||v==='sum'?v:0;};
const setPick=()=>{if(S.node&&!S.rec)S.node.port.postMessage({pick:pickOf()});};
async function join(){
if(!(window.isSecureContext&&navigator.mediaDevices&&navigator.mediaDevices.getUserMedia))return say('This page needs its https:// address (the link the host sent) for the microphone.');
if(!window.AudioWorkletNode)return say('This browser can’t do live audio here (no AudioWorklet): try a current Chrome, Edge, Firefox or Safari.');
if(S.code){
$('join').disabled=true;
try{await redeem();}catch(e){$('join').disabled=false;return say('Couldn’t join: '+ e.message+ '.');}
}
const t=S.topic||{};
$('join').disabled=true;
try{
S.rate=t.srate>0?t.srate:48000;
S.ctx=new AudioContext({sampleRate:S.rate,latencyHint:'interactive'});
if($('output').value&&S.ctx.setSinkId)await S.ctx.setSinkId($('output').value).catch(()=>{});
await S.ctx.audioWorklet.addModule('guestworklet.js');
S.opus=!!t.pub&&await canOpus(S.rate);
S.stream=await openInput();
await devices();
const src=S.ctx.createMediaStreamSource(S.stream);
S.node=new AudioWorkletNode(S.ctx,'ss-guest',{numberOfInputs:1,numberOfOutputs:1,outputChannelCount:[2],channelCount:2,
channelCountMode:'max',channelInterpretation:'discrete',processorOptions:{pick:pickOf()}});
S.node.port.onmessage=fromWorklet;
if(S.ended)throw new Error('the session has ended');
S.node.port.postMessage({gain:Number($('vol').value)});
src.connect(S.node);
S.node.connect(S.ctx.destination);
if(S.ctx.state==='suspended')await S.ctx.resume();
S.joined=true;
live();
show();
say('Joined. Put headphones on: the session plays here, and what your interface hears goes to the session.');
}catch(e){
closeAudio();
if(S.ended)return;
$('join').disabled=false;
show();
say('Couldn’t start: '+ (e&&e.name==='NotAllowedError'?'the browser wasn’t allowed the microphone':(e&&e.message)||e));
}
}
async function closeAudio(){
const{ws,node,stream,ctx}=S;
S.joined=false;
S.ws=S.node=S.stream=S.ctx=S.test=null;
S.map=[];
if(ws)ws.close();
if(node){node.port.onmessage=null;node.disconnect();}
if(stream)stream.getTracks().forEach((t)=>t.stop());
if(ctx)await ctx.close().catch(()=>{});
}
function over(text){
if(S.ended)return;
stopTake();
S.ended=true;
closeAudio();
conn('ended','bad');
show();
say(text+ (S.takes.some((r)=>r.state!=='in')?' A take that isn’t in the project is below: save it.':''));
}
const ENDED='Your session has ended (the host ended it, or turned public links off).';
const busy=(r)=>r.state==='sending'||r.state==='sent';
async function leave(){
if(!confirm('Leave the session? The link won’t work again.'))return;
stopTake();
if(!S.leaving&&S.takes.some(busy)){
S.leaving=true;
say('Sending your take, then leaving…');
while(S.takes.some(busy)&&!S.ended)await new Promise((res)=>setTimeout(res,200));
}
if(S.ended)return;
post({leave:true}).catch(()=>{});
over('You left the session.');
}
const OPUS_DOWN={codec:'opus',sampleRate:48000,numberOfChannels:2};
const opusUp=(rate)=>({codec:'opus',sampleRate:48000,numberOfChannels:1,bitrate:96000,
opus:{application:'lowdelay',signal:'music',frameDuration:5000*(rate>=144000?4:rate>=72000?2:1)}});
async function canOpus(rate){
try{
const want=opusUp(rate),[d,e]=await Promise.all([AudioDecoder.isConfigSupported(OPUS_DOWN),AudioEncoder.isConfigSupported(want)]);
return d.supported&&e.supported&&e.config.opus.frameDuration===want.opus.frameDuration;
}catch(e){return false;}
}
function opusFor(ws,rate,error){
const times=[];
let sent=0;
const dec=new AudioDecoder({error,output:(a)=>{
const n=a.numberOfFrames,x=new Float32Array(n),mix=new Int16Array(2*n),t=times.shift();
for(let ch=0;ch<2;ch++){
a.copyTo(x,{planeIndex:ch,format:'f32-planar'});
for(let i=0;i<n;i++)mix[2*i+ ch]=Math.max(-32768,Math.min(32767,Math.round(x[i]*32768)));
}
a.close();
if(S.ws===ws)S.node.port.postMessage({mix,t},[mix.buffer]);
}});
const enc=new AudioEncoder({error,output:(c)=>{
const b=new ArrayBuffer(c.byteLength);
c.copyTo(b);
if(ws.readyState===1)ws.send(b);
}});
dec.configure(OPUS_DOWN);
enc.configure(opusUp(rate));
return{
down(packet,t){
if(dec.state!=='configured'||dec.decodeQueueSize>=200)return;
dec.decode(new EncodedAudioChunk({type:'key',timestamp:0,data:packet}));
times.push(t);
},
up(data){
if(enc.state!=='configured'||enc.encodeQueueSize>=rate/ 512)return;
const a=new AudioData({format:'s16',sampleRate:48000,numberOfChannels:1,numberOfFrames:data.length,timestamp:Math.round(sent/ 0.048),data});
sent+=data.length;
enc.encode(a);
a.close();
},
close(){for(const c of[dec,enc])if(c.state!=='closed')c.close();},
};
}
function live(){
if(S.ws)return;
const ws=new WebSocket((location.protocol==='https:'?'wss://':'ws://')+ location.host+ '/api/guest/live'+ (S.opus?'?opus=1':''));
let codec=null,plain=!S.opus;
const broke=()=>{S.opus=false;ws.close();};
ws.up=(data)=>{
if(ws.bufferedAmount>(codec?16000:2*S.rate))return;
if(codec)try{codec.up(data);}catch(e){broke();}else if(plain)ws.send(data.buffer);
};
ws.binaryType='arraybuffer';
S.ws=ws;
ws.onopen=()=>conn('live','ok');
ws.onmessage=(e)=>{
const d=e.data;
if(S.ws!==ws||!(d instanceof ArrayBuffer)||d.byteLength<=16)return;
const v=new DataView(d);
const kind=v.getUint32(0,true);
if(kind!==0x00314753&&kind!==0x00314f53)return;
const rate=v.getUint32(4,true),t=v.getFloat64(8,true);
if(rate!==S.rate)return restart(rate);
if(kind===0x00314f53){
try{codec=codec||opusFor(ws,rate,broke);codec.down(new Uint8Array(d,16),t);}catch(e){broke();}
return;
}
plain=true;
const pcm=new Int16Array(d,16,(d.byteLength- 16)>>1);
S.node.port.postMessage({mix:pcm,t},[d]);
};
ws.onclose=(e)=>{
if(codec)codec.close();
if(S.ws!==ws)return;
S.ws=null;
if(e.code===1008)return over(ENDED);
conn('reconnecting','bad');
setTimeout(()=>{if(S.joined)live();},2000);
};
}
async function restart(rate){
stopTake();
await closeAudio();
if(S.ended)return;
say('The session’s sample rate changed: starting the audio again.');
S.topic=Object.assign({},S.topic,{srate:rate});
$('join').disabled=false;
join();
}
function fromWorklet(e){
const d=e.data;
if(d.map){S.map.push(d.map);if(S.map.length>4000&&!S.rec)S.map.splice(0,2000);}
if(d.clickAt!=null&&S.test)S.test.clicks.push(d.clickAt);
if(!d.live)return;
let pk=0;
for(let i=0;i<d.take.length;i++)pk=Math.max(pk,Math.abs(d.take[i]));
S.peak=Math.max(S.peak||0,pk);
if(S.test){S.test.blocks.push([d.f,d.take,d.take.length/ 512]);}
if(S.rec&&d.take.length===512*S.rec.channels){
if(S.rec.f0==null)S.rec.f0=d.f;
S.rec.chunks.push(d.take);
S.rec.frames+=512;
if(S.rec.frames*4*S.rec.channels>MAX_TAKE_BYTES)stopTake('the take reached the longest the computer takes in one go');
}
if(S.ws&&S.ws.readyState===1&&!S.muted)S.ws.up(d.live);
}
function loopTest(){
if(!S.node)return say('Join first.');
if(S.rec)return say('Stop the take first: the test plays clicks instead of the session.');
if(S.test)return;
S.test={clicks:[],blocks:[]};
say('Measuring: the clicks play on your output; a cable to an input (or headphones held to the mic) brings them back…');
S.node.port.postMessage({click:8});
setTimeout(()=>{
const t=S.test;
if(!t)return;
S.test=null;
const got=(f)=>{
for(const[f0,take,ch]of t.blocks)if(f>=f0&&f<f0+ 512)return take[(f- f0)*ch];
return undefined;
};
const lat=findLatency(t.clicks,got,S.rate);
if(lat==null)return say('No clicks came back: connect an output to an input with a cable (or hold the headphones to the mic) and turn it up.');
keep(rtKey(),String(lat/ S.rate));
say('Round trip: '+ (lat/ S.rate*1000).toFixed(1)+ ' ms (kept for this input and output). Takes are placed by it.');
show();
},4800);
}
function room(){
let n=S.takes.reduce((a,r)=>a+ r.blob.size,0);
for(let i=S.takes.length- 1;i>=0&&n>KEEP_BYTES;i--){
const r=S.takes[i];
if(r.state!=='in')continue;
n-=r.blob.size;
URL.revokeObjectURL(r.url);
S.takes.splice(i,1);
}
return n<=KEEP_BYTES;
}
function startTake(){
if(!S.joined)return say('Join first.');
if(S.rec)return;
if(!room())return say('This page can’t hold more takes. Send the ones below again, or save them and reload the page.');
S.rec={chunks:[],frames:0,f0:null,channels:pickOf()==='stereo'?2:1,rate:S.rate,map:S.map,cid:phonefile.id(),played:false};
say('Recording: it goes in where the host’s REAPER plays. Stop when you’re done (it stops by itself when the host stops).');
show();
}
function stopTake(why){
const r=S.rec;
if(!r)return;
S.rec=null;
setPick();
if(!r.frames){show();return say('Nothing was recorded.');}
r.rt=roundTrip();
const l=r.at=follow(r.map,r.f0- r.rt.frames,r.frames,r.rate);
if(l&&l.parts.length>1){r.chunks=laid(r.chunks,r.channels,l.parts,r.rate);r.frames=l.frames;}
r.len=r.frames/ r.rate;
r.blob=phonefile.wav(r.chunks,r.frames,r.rate,r.channels,null,'StudioSync guest take: '+ ((S.topic&&S.topic.song)||''),(S.topic&&S.topic.name)||'guest');
r.chunks=null;
r.n=S.takes.length?S.takes[0].n+ 1:1;
r.file='StudioSync guest take '+ new Date().toISOString().slice(0,19).replace(/[:T]/g,'-')+ '.wav';
r.url=URL.createObjectURL(r.blob);
S.takes.unshift(r);
show();
say((why?'The take stopped: '+ why+ '. ':'')+ (l&&l.out>SHORT*r.rate?'The session’s sound stopped for a moment during the take, so '+ (l.out/ r.rate).toFixed(1)+ ' s you played meanwhile was left out: the rest is in time.':''));
send(r);
}
function place(r){
const l=r.take?null:r.at||follow(r.map,r.f0- r.rt.frames,r.frames,r.rate);
if(l)r.take={t0:l.t+ ((S.topic&&S.topic.outlat)||0),len:r.len,err:l.lost?9999:r.rt.measured?8:30,cid:r.cid};
return!!r.take;
}
function upload(blob){
return new Promise((res,rej)=>{
const x=new XMLHttpRequest();
x.open('POST','api/guest/upload');
x.setRequestHeader('X-StudioSync','1');
x.setRequestHeader('Content-Type','application/octet-stream');
x.upload.onprogress=(e)=>{if(e.lengthComputable)$('up').value=e.loaded/ e.total;};
x.onload=()=>{try{const j=JSON.parse(x.responseText);if(x.status===200&&j.ok)return res(j.id);}catch(e){}rej(new Error(x.status===413?'the take is too long for one upload':x.status===503?'the computer is busy with other uploads':'the computer said '+ x.status));};
x.onerror=()=>rej(new Error('the connection dropped'));
x.send(blob);
});
}
function set(r,state,said){r.state=state;r.said=said||'';takeList();}
async function send(r){
if(!place(r))return set(r,'no','the session’s sound hasn’t reached this page, so its place in the project isn’t known');
r.saving=false;
set(r,'sending');
try{
const id=await upload(r.blob);
await post({take:Object.assign({id},r.take)});
r.up=id;
set(r,'sent');
answers();
setTimeout(()=>{if(r.state==='sent'&&r.up===id&&!r.saving)set(r,'no','no answer from the computer');},15000);
}catch(e){set(r,'no','it wasn’t sent, '+ e.message);}
}
function answers(){
const all=(S.topic&&S.topic.takes)||{};
for(const r of S.takes){
const d=all[r.cid];
if(d&&d.saving&&d.id===r.up){if(!r.saving){r.saving=true;takeList();}continue;}
if(d&&r.state!=='in'&&(d.ok||(r.state==='sent'&&d.id===r.up)))set(r,d.ok?'in':'no',d.said);
}
}
function takeList(){
$('takes').replaceChildren(...S.takes.map((r)=>{
const li=document.createElement('li'),a=document.createElement('a');
li.append('Take '+ r.n+ ', '+ clock(r.len)+ ' long: '+ ({sending:'sending…',sent:r.saving?'being saved on the computer…':'sent, going in…',in:'in the project: '+ r.said}[r.state]||'not in the project: '+ r.said+ '.')+ ' ');
if(r.state==='no'&&!S.ended){
const b=document.createElement('button');
b.type='button';b.textContent='Send again';
b.addEventListener('click',()=>send(r));
li.append(b,' ');
}
a.href=r.url;a.download=r.file;a.textContent='Save to this computer';
a.addEventListener('click',()=>{r.saved=true;});
li.append(a);
return li;
}));
}
let saidAt=0,wasPlaying=false;
function fromTopic(t){
if(!t)return;
S.topic=t;
$('who').textContent=(t.name||'Guest')+ (t.host?' (invited by '+ t.host+ ')':'');
$('where').textContent=(t.song||'')+ (t.room&&t.room!=='main'?' / '+ t.room:'');
$('pos').textContent=!t.here?'The host has another project in front right now.':t.playing?(t.rec?'Recording at ':'Playing at ')+ (t.bar||clock(t.pos||0)):'Stopped at '+ (t.bar||clock(t.pos||0));
if(t.said&&t.said_at!==saidAt){saidAt=t.said_at;$('said').textContent=t.said;}
answers();
const r=S.rec;
if(r){
if(t.playing)r.played=true;
else if(wasPlaying&&r.played)setTimeout(()=>{if(S.rec===r)stopTake('the host stopped');},600);
}
wasPlaying=!!t.playing;
if(t.ends)$('ends').textContent='Your session ends at '+ new Date(t.ends*1000).toLocaleTimeString([],{hour:'2-digit',minute:'2-digit'})+ '.';
}
function show(){
$('g-h').textContent=S.ended?'Session ended':S.joined?'Guest session':'Join as a guest';
$('join').hidden=S.joined||S.ended;
$('controls').hidden=!S.joined;
$('rec').textContent=S.rec?'Stop the take':'Record a take';
$('rec').classList.toggle('on',!!S.rec);
$('chans').disabled=!!S.rec;
takeList();
$('mute').textContent=S.muted?'Unmute':'Mute me';
if(S.ctx){const rt=roundTrip();$('rt').textContent=(rt.frames/ S.rate*1000).toFixed(1)+ ' ms '+ (rt.measured?'(measured)':'(estimated: run the test)');}
}
function meter(){
$('level').value=Math.min(1,S.peak||0);
S.peak=(S.peak||0)*0.85;
requestAnimationFrame(meter);
}
if(typeof document!=='undefined'&&$('join')){
const g=new URLSearchParams(location.search).get('g');
if(g&&/^[0-9a-f]{24,64}$/.test(g))invite(g);
S.code=(document.cookie.match(/(?:^|; )ss_ginvite=([0-9a-f]{24,64})(?:;|$)/)||[])[1]||(g&&/^[0-9a-f]{24,64}$/.test(g)?g:null);
history.replaceState(null,'',location.pathname);
$('join').addEventListener('click',join);
$('rec').addEventListener('click',()=>(S.rec?stopTake():startTake()));
$('mute').addEventListener('click',()=>{S.muted=!S.muted;show();});
$('test').addEventListener('click',loopTest);
$('leave').addEventListener('click',leave);
$('vol').addEventListener('input',()=>{keep('ss-guest-vol',$('vol').value);if(S.node)S.node.port.postMessage({gain:Number($('vol').value)});});
$('chans').addEventListener('change',()=>{keep('ss-guest-chans',$('chans').value);setPick();});
for(const id of['input','output'])$(id).addEventListener('change',()=>{keep('ss-guest-'+ id,$(id).value);if(S.joined)say('Leave and open the page again to use the new '+ id+ '.');show();});
$('vol').value=keep('ss-guest-vol')||'1';
$('chans').value=keep('ss-guest-chans')||'0';
devices();
requestAnimationFrame(meter);
if(S.code)conn('press Join to start','ok');else stream();
addEventListener('beforeunload',(e)=>{if(S.rec||S.takes.some((r)=>r.state!=='in'&&!r.saved)){e.preventDefault();e.returnValue='';}});
window.ssGuest={S,findLatency,follow,stopTake,startTake};
}
function topics(s){
for(const k in s.topics||{})if(k.startsWith('guest-'))fromTopic(s.topics[k]);
if(!S.joined)conn(s.engine?'ready':'the host’s Live sync isn’t running',s.engine?'ok':'bad');
}
function invite(code){
document.cookie='ss_ginvite='+ code+ '; path='+ location.pathname+ '; samesite=lax; max-age='+ (code?1800:0)+ (location.protocol==='https:'?'; secure':'');
}
function stream(){
const es=new EventSource('api/guest/events');
es.onmessage=(e)=>{try{topics(JSON.parse(e.data));}catch(err){}};
es.onerror=async()=>{
if(S.ended)return es.close();
if(!S.joined)conn('reconnecting','bad');
if(es.readyState!==2)return;
const r=await fetch('guest.html',{cache:'no-store'}).catch(()=>null);
if(r&&r.status===403)over(ENDED);else setTimeout(stream,3000);
};
}
async function redeem(){
const r=await fetch('api/guest/redeem?g='+ S.code,{method:'POST',headers:{'X-StudioSync':'1'}});
if(r.ok||r.status===403)invite('');
if(!r.ok)throw new Error(r.status===403?'this guest link was used already, has run out, or was ended: ask for a new one':r.status===429?'the computer is busy: try again in a minute':'the computer said '+ r.status);
S.code=null;
topics(await r.json());
stream();
}
if(typeof module!=='undefined')module.exports={findLatency,follow,laid};
