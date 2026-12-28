'use strict';
(()=>{
const qs=new URLSearchParams(location.search);
if(qs.get('pop')==='share'){
document.documentElement.classList.add('ss-pop-share');
const host=document.createElement('div');
host.className='pop-share';
(document.body||document.documentElement).append(host);
const call=qs.get('call')||'';
let ok=false;
try{ok=!!(window.opener&&window.opener.ssShare&&window.opener.ssShare.adopt(call,window,host));}catch(e){}
if(!ok)host.textContent='This share isn’t open any more: watch it from StudioSync’s Video section.';
return;
}
const sec=document.getElementById('call'),bar=document.getElementById('sharebar');
if(!sec||!bar)return;
const popName=qs.get('pop')||'';
const popCall=popName==='call';
if(popCall)document.documentElement.classList.add('ss-pop-call');
const make=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const button=(text,fn,cls)=>{const b=make('button',cls||'',text);b.type='button';b.addEventListener('click',fn);return b;};
const kept=(k,v)=>{try{if(v===undefined)return localStorage.getItem(k);localStorage.setItem(k,v);}catch(e){}return null;};
const docked=/^(docked|floating)$/.test(new URLSearchParams(location.search).get('host')||'');
const canPop=()=>!docked||!!(window.ssEnv&&window.ssEnv.winPop);
const can=!!(window.isSecureContext&&window.RTCPeerConnection&&navigator.mediaDevices&&navigator.mediaDevices.getUserMedia);
const canShare=can&&typeof navigator.mediaDevices.getDisplayMedia==='function';
const canMix=!!(window.AudioWorkletNode&&window.ReadableStream);
const RING_FOR=40000,CONNECT_FOR=20000,HERE_EVERY=10000,VIEW_EVERY=2000,DUCK_EVERY=10000;
const NOTES_MAX=100,NOTES_EACH=40,TEXT_MAX=200,MSG_MAX=64*1024;
const POLL_EVERY=50,MOVE_EVERY=34,CUR_IDLE=5000,ASK_EVERY=4000,WIN_ASK_FOR=60000;
const sessions=new Map();
let model=null,boot=null,last=0,cam=null,screen=null,camTile=null,screenTile=null,failedHere=false,hereTimer=null;
const h=make('h2','','Video');h.id='call-h';
const audioBox=make('input');audioBox.type='checkbox';audioBox.id='call-audio';
const audioLabel=make('label','call-opt');audioLabel.append(audioBox,' Call audio (on unless live audio runs here: it carries the music)');
let audioSet=false;
audioBox.addEventListener('change',()=>{audioSet=true;});
const SOUND={reaper:'REAPER mix',system:'System audio',none:'No sound'};
let soundMode=SOUND[kept('ss-share-sound')]?kept('ss-share-sound'):(canMix?'reaper':'none');
const soundPick=make('select');soundPick.id='call-sound';
for(const k of Object.keys(SOUND)){const o=make('option','',SOUND[k]);o.value=k;o.disabled=k==='reaper'&&!canMix;soundPick.append(o);}
soundPick.value=soundMode;
soundPick.addEventListener('change',()=>setSound(soundPick.value));
const soundMeter=make('meter','call-level');soundMeter.min=0;soundMeter.max=1;soundMeter.low=0.6;soundMeter.high=0.9;soundMeter.optimum=0.3;
soundMeter.title='What the share sends';
const soundLabel=make('label','call-opt');soundLabel.append('Share’s sound ',soundPick,' ',soundMeter);
const note=make('p','call-note dim');
const rings=make('div','call-rings'),now=make('ul','call-now'),people=make('ul','call-people');
const big=make('div','call-big'),tiles=make('div','call-tiles');
const browser=make('a','call-browser','Open StudioSync in your browser for video');
browser.href=location.origin+ '/';browser.target='_blank';browser.rel='noopener';
const callPop=make('button','call-pop','Pop out');callPop.type='button';
callPop.title='The call in a window of its own: new calls start there, and it keeps going whichever page you look at';
callPop.addEventListener('click',()=>{
(window.ssTabs?ssTabs.room():Promise.resolve(true)).then((ok)=>{
if(!ok)return;
const w=window.open(location.pathname+ '?pop=call','ss-pop-call','popup,width=760,height=640');
if(!w)say('The browser didn’t open the window (allow pop-ups for this page).');
});
});
sec.append(h,callPop,audioLabel,soundLabel,rings,now,people,note,browser,big,tiles);
const head=document.querySelector('body > header');
const top=head?make('div','sscall'):null;
if(top){
top.id='sscall';top.hidden=true;
top.setAttribute('role','group');top.setAttribute('aria-label','Call');
const pill=document.getElementById('sspill');
if(pill&&pill.parentNode===head)pill.after(top);else head.append(top);
}
const line=top&&make('div','sscalls');
if(line){line.setAttribute('role','group');line.setAttribute('aria-label','Calls');line.hidden=true;head.after(line);}
const always=!top||popCall;
let secOpen=!popName&&kept('ss-call-open')==='1';
let noteTimer=null;
function say(text){note.textContent=text||'';clearTimeout(noteTimer);if(text)noteTimer=setTimeout(()=>{note.textContent='';},12000);}
function why(e){
const n=e&&e.name;
if(n==='NotAllowedError')return'not allowed (the browser or the system said no)';
if(n==='NotFoundError')return'no camera found';
if(n==='NotReadableError')return'the camera is in use by another app';
return(e&&e.message)||String(e);
}
function rid(){const b=new Uint8Array(16);crypto.getRandomValues(b);return Array.from(b,(x)=>x.toString(16).padStart(2,'0')).join('');}
function act(base,m,keepalive){
return fetch('api/action',{method:'POST',keepalive:!!keepalive,headers:{'Content-Type':'application/json','X-StudioSync':'1'},
body:JSON.stringify(Object.assign(base,m))}).then((r)=>{if(!r.ok)throw new Error('StudioSync said '+ r.status);});
}
const post=(m,keepalive)=>act({topic:'rtc'},m,keepalive);
function gathered(pc){
return new Promise((res)=>{
if(pc.iceGatheringState==='complete')return res();
const t=setTimeout(res,3000);
pc.addEventListener('icegatheringstatechange',()=>{if(pc.iceGatheringState==='complete'){clearTimeout(t);res();}});
});
}
function musicSdp(sdp){
const m=/a=rtpmap:(\d+) opus\/48000\/2/i.exec(sdp);
if(!m)return sdp;
return sdp.replace(new RegExp('a=fmtp:'+ m[1]+ ' ([^\\r\\n]*)'),(line,p)=>
/stereo=/.test(p)?line:'a=fmtp:'+ m[1]+ ' '+ p+ ';stereo=1;sprop-stereo=1;maxaveragebitrate=256000');
}
function tile(stream,label,opts){
const f=make('figure','tile'+ (opts.big?' big':'')+ (opts.mirror?' mirror':''));
const v=make('video');v.autoplay=true;v.playsInline=true;v.muted=!!opts.muted;v.srcObject=stream;
f.video=v;
f.append(v,make('figcaption','',label));
(opts.big?big:tiles).append(f);
return f;
}
function box(v){
const vw=v.videoWidth,vh=v.videoHeight,w=v.clientWidth,hh=v.clientHeight;
if(!vw||!vh||!w||!hh)return null;
const k=Math.min(w/ vw,hh/ vh);
return{x:(w- vw*k)/ 2,y:(hh- vh*k)/ 2,w:vw*k,h:vh*k};
}
async function startCam(){
if(cam)return cam;
const got=await navigator.mediaDevices.getUserMedia({video:{width:{ideal:640},height:{ideal:360}},
audio:audioBox.checked?{echoCancellation:true,noiseSuppression:true}:false});
if(cam){got.getTracks().forEach((t)=>t.stop());return cam;}
cam=got;
camTile=tile(cam,'You',{muted:true,mirror:true});
return cam;
}
function stopCam(){if(cam)cam.getTracks().forEach((t)=>t.stop());cam=null;if(camTile)camTile.remove();camTile=null;}
async function startScreen(fx){
if(screen)return screen;
const sys=soundMode==='system';
screen=await navigator.mediaDevices.getDisplayMedia({video:fx?{frameRate:{ideal:15,max:30},displaySurface:'window'}:{frameRate:{ideal:15,max:30}},
audio:sys?{echoCancellation:false,noiseSuppression:false,autoGainControl:false,restrictOwnAudio:true}:false,
systemAudio:sys?'include':'exclude'});
screen.getVideoTracks().forEach((t)=>t.addEventListener('ended',stopSharing));
screen.fx=fx||null;
screenTile=tile(screen,fx?'Your '+ fx.fx+ ' window, as they see it':'Your screen, as they see it (their pointer and notes show here)',{muted:true,big:true});
board(screenTile,null);
screenTile.video.addEventListener('resize',shareView);
screenTile.video.addEventListener('resize',shareArea);
await setSound(soundMode);
if(!screen)return null;
viewTimer=setInterval(()=>post({t:'view'}).catch(()=>{}),VIEW_EVERY);
post({t:'view'}).catch(()=>{});
return screen;
}
function stopScreen(){
if(screen&&areaSent)input({t:'unshare'});
areaSent='';ctl={can:false,on:false,who:''};ctlBy=null;myCur=null;
if(shareSound)shareSound.stop();
shareSound=null;myView=null;sentView='';notes.clear();
clearInterval(viewTimer);viewTimer=null;
if(screen)screen.getTracks().forEach((t)=>t.stop());
screen=null;
if(screenTile){if(screenTile.bar)screenTile.bar.remove();screenTile.remove();}
screenTile=null;
}
function stopSharing(){
for(const s of[...sessions.values()])if(s.kind==='screen'&&s.role==='caller')end(s,null,true);
stopScreen();
render();
}
async function allowAddresses(){
if(cam)return;
for(const name of['microphone','camera']){
try{if((await navigator.permissions.query({name})).state==='granted')return;}catch(e){}
}
try{(await navigator.mediaDevices.getUserMedia({audio:true})).getTracks().forEach((t)=>t.stop());}
catch(e){say('The microphone wasn’t allowed, so the browser may not use the Tailscale address: on one network it still connects.');}
}
let shareSound=null,soundAsk=0;
function level(an,into){
const buf=new Float32Array(an.fftSize);
const tick=()=>{
if(!into.isConnected||an.context.state==='closed')return;
an.getFloatTimeDomainData(buf);
let pk=0;
for(const v of buf)pk=Math.max(pk,Math.abs(v));
into.value=Math.max(pk,into.value*0.85);
setTimeout(tick,60);
};
tick();
}
async function reaperMix(){
const stop=new AbortController();
const r=await fetch('api/mix',{signal:stop.signal,cache:'no-store'});
if(!r.ok||!r.body)throw new Error(r.status===503?'REAPER’s audio isn’t running':r.status===404?'this extension is older (no REAPER mix yet)':'StudioSync said '+ r.status);
const rate=+r.headers.get('X-Rate')||48000;
const ac=new AudioContext({sampleRate:rate,latencyHint:'interactive'});
const src={mode:'reaper',ac,track:null,stop(){this.gone=true;stop.abort();if(this.track)this.track.stop();ac.close().catch(()=>{});}};
try{
await ac.audioWorklet.addModule('sharemix.js');
const node=new AudioWorkletNode(ac,'ss-share-mix',{numberOfInputs:0,numberOfOutputs:1,outputChannelCount:[2]});
const dest=ac.createMediaStreamDestination();
dest.channelCount=2;
node.connect(dest);
src.an=ac.createAnalyser();
node.connect(src.an);
src.track=dest.stream.getAudioTracks()[0];
src.track.contentHint='music';
ac.resume().catch(()=>{});
(async()=>{
const rd=r.body.getReader();
let left=null;
try{
for(;;){
const{value,done}=await rd.read();
if(done)break;
let b=value;
if(left){const j=new Uint8Array(left.length+ b.length);j.set(left);j.set(b,left.length);b=j;}
const n=b.length- (b.length%4);
if(n){const pcm=new Int16Array(b.buffer.slice(b.byteOffset,b.byteOffset+ n));node.port.postMessage(pcm,[pcm.buffer]);}
left=n<b.length?b.slice(n):null;
}
}catch(e){}
if(!src.gone&&shareSound===src){
say('REAPER’s sound stopped (its audio device restarted?): trying again.');
setTimeout(()=>{if(screen&&shareSound===src&&soundMode==='reaper')setSound('reaper');},2000);
}
})();
return src;
}catch(e){src.stop();throw e;}
}
function systemSound(track,extra){
const ac=new AudioContext();
const an=ac.createAnalyser();
ac.createMediaStreamSource(new MediaStream([track])).connect(an);
return{mode:'system',track,an,stop(){ac.close().catch(()=>{});if(extra)extra.getTracks().forEach((x)=>x.stop());}};
}
async function setSound(mode){
soundMode=SOUND[mode]?mode:'none';
kept('ss-share-sound',soundMode);
soundPick.value=soundMode;
if(!screen)return render();
const ask=++soundAsk;
if(shareSound)shareSound.stop();
shareSound=null;
let src=null;
try{
if(soundMode==='reaper')src=await reaperMix();
else if(soundMode==='system'){
let t=screen.getAudioTracks()[0],extra=null;
if(!t){
say('The browser asks again for the sound: pick the same screen or tab and tick "Share audio".');
extra=await navigator.mediaDevices.getDisplayMedia({video:true,systemAudio:'include',
audio:{echoCancellation:false,noiseSuppression:false,autoGainControl:false,restrictOwnAudio:true}});
extra.getVideoTracks().forEach((v)=>v.stop());
t=extra.getAudioTracks()[0];
}
if(!t){if(extra)extra.getTracks().forEach((x)=>x.stop());throw new Error('none came (tick "Share audio" in the browser’s picker; on Windows a single window has none: pick a screen or a tab)');}
src=systemSound(t,extra);
}
}catch(e){say('The share’s sound didn’t start: '+ why(e));}
if(ask!==soundAsk||!screen){if(src)src.stop();return;}
shareSound=src;
if(src){
level(src.an,soundMeter);
if(src.mode==='system'&&model&&model.live)say('System audio carries everything this computer plays, the collaborators you hear too: they’ll hear themselves. REAPER mix leaves them out.');
}
for(const s of sessions.values())if(s.kind==='screen'&&s.role==='caller'){if(s.atx)s.atx.replaceTrack(src?src.track:null).catch(()=>{});tellSound(s);}
render();
}
function tellSound(s){send(s,{t:'sound',mode:shareSound?shareSound.mode:'none'});}
let areaSent='',ctl={can:false,on:false,who:''},ctlBy=null,myCur=null,polling=false,inBusy=false;
const inQ=[];
async function input(m){
try{
const r=await fetch('api/input',{method:'POST',keepalive:m.t==='unshare',headers:{'Content-Type':'application/json','X-StudioSync':'1'},body:JSON.stringify(m)});
return r.ok?await r.json():null;
}catch(e){return null;}
}
function areaOf(surface,fx,fxwin,w,h){
if(!(w>=16&&h>=16))return null;
if(fx){
const f=(Array.isArray(fxwin)?fxwin:[]).find((x)=>x&&x.token===fx.token);
return f?{t:'share',target:'fx',track:f.track,fxi:f.fxi,pw:w,ph:h}:null;
}
if(surface==='window')return{t:'share',target:'reaper',pw:w,ph:h};
if(surface==='monitor')return{t:'share',target:'monitor',pw:w,ph:h};
return null;
}
function shareArea(){
if(!screen||!screenTile)return;
const tr=screen.getVideoTracks()[0],st=tr&&tr.getSettings?tr.getSettings():{};
const a=areaOf(st.displaySurface,screen.fx,model&&model.fxwin,screenTile.video.videoWidth,screenTile.video.videoHeight),j=JSON.stringify(a);
if(!a||j===areaSent)return;
areaSent=j;
input(a).then(heardExt);
if(!polling)poll();
}
async function poll(){
polling=true;
while(screen&&areaSent){
heardExt(await input({t:'status'}));
await new Promise((r)=>setTimeout(r,POLL_EVERY));
}
polling=false;
}
const watchers=()=>[...sessions.values()].filter((s)=>s.kind==='screen'&&s.role==='caller');
function heardExt(st){
if(!st||typeof st!=='object'||st.bad||!screen)return;
const cur=Array.isArray(st.cur)&&st.area?{x:+st.cur[0],y:+st.cur[1]}:null;
if(JSON.stringify(cur)!==JSON.stringify(myCur)){myCur=cur;for(const s of watchers())send(s,cur?{t:'cur',x:cur.x,y:cur.y}:{t:'cur'});}
const was=ctl;
ctl={can:st.can===true,on:st.on===true,who:typeof st.who==='string'?st.who:''};
if(was.on&&!ctl.on&&ctlBy){say('Control came back to you'+ (st.why?': '+ st.why:'')+ '.');ctlBy=null;}
if(was.can!==ctl.can||was.on!==ctl.on||was.who!==ctl.who){for(const s of watchers())tellCtl(s);render();}
}
function tellCtl(s,no){send(s,{t:'ctl',can:ctl.can,on:ctl.on,by:ctl.on?ctl.who:'',you:ctl.on&&ctlBy===s,no});}
function asked(s){
if(ctl.on)return tellCtl(s,ctl.who+ ' is in control now');
if(!ctl.can)return tellCtl(s,'control works when they share REAPER’s window or a plug-in’s window, on Windows');
if(s.asking)return;
s.asking=true;
s.askId=rid();
const tell=()=>post({t:'ctlask',call:s.askId,user:s.user,on:true}).catch(()=>{});
tell();
s.askTimer=setInterval(tell,ASK_EVERY);
render();
}
function askDone(s){
if(!s.asking)return;
s.asking=false;
clearInterval(s.askTimer);
post({t:'ctlask',call:s.askId,user:s.user,on:false}).catch(()=>{});
render();
}
async function allow(s){
askDone(s);
if(sessions.get(s.id)!==s)return;
const st=await input({t:'grant',who:s.user});
if(st&&st.on){const was=ctlBy;ctlBy=s;if(was&&was!==s)tellCtl(was);}
else say('Control didn’t start: '+ ((st&&st.why)||'this StudioSync extension can’t yet')+ '.');
heardExt(st);
tellCtl(s);
}
function deny(s){askDone(s);tellCtl(s,myName()+ ' said no');}
function takeBack(){input({t:'stop'}).then(heardExt);}
function control(s,p){
if(ctlBy!==s||!ctl.on||typeof p.e!=='string')return;
const m={t:p.e,x:p.x,y:p.y};
if(p.e==='down'||p.e==='up')m.b=p.b;
else if(p.e==='wheel'){m.dx=p.dx||0;m.dy=p.dy||0;}
else if(p.e==='key'){delete m.x;delete m.y;m.code=String(p.code||'').slice(0,24);m.down=p.down===true;}
else if(p.e!=='move')return;
if(p.e==='move'&&inQ.length&&inQ[inQ.length- 1].t==='move')inQ[inQ.length- 1]=m;
else if(inQ.length<200)inQ.push(m);
if(!inBusy)drain();
}
async function drain(){inBusy=true;while(inQ.length)heardExt(await input(inQ.shift()));inBusy=false;}
function sendIn(s,m){
for(const k of['x','y'])if(k in m)m[k]=Math.round(Math.min(1,Math.max(0,m[k]))*1e5)/ 1e5;
send(s,Object.assign({t:'in'},m));
}
function moveIn(s,p){
s.mv=p;
if(s.mvTimer)return;
const go=()=>{if(!s.mv){s.mvTimer=null;return;}sendIn(s,{e:'move',x:s.mv.x,y:s.mv.y});s.mv=null;s.mvTimer=setTimeout(go,MOVE_EVERY);};
go();
}
function releaseKeys(s){for(const code of s.keys||[])sendIn(s,{e:'key',code,down:false});s.keys=new Set();}
const youCtl=(s)=>!!(s&&s.ctl&&s.ctl.you);
function ctlUi(s){
const f=s.tile,c=s.ctl||{};
if(!f||!f.ask)return;
f.ask.hidden=!!c.you;
f.ask.disabled=!c.can||c.on||!!s.ctlAsked;
f.ask.textContent=s.ctlAsked?'Asked…':'Ask for control';
f.ask.title=c.can?'Asks '+ s.user+ ' to let your mouse and keys work in the window they share (they say yes each time).'
:'Possible when they share REAPER’s window or a plug-in’s window, on Windows.';
f.giveBack.hidden=!c.you;
f.ctlNote.textContent=c.you?'You’re in control: your mouse and keys work in their window':c.on?(c.by||'someone')+ ' is in control':'';
f.classList.toggle('in-control',!!c.you);
}
let myView=null,sentView='',viewTimer=null,viewSentAt=0,viewLater=null;
function cropOf(rv,vw,vh,surface,dpr){
if(!rv||!rv.arr||!(vw>0)||!(vh>0))return null;
let base=null;
if(surface==='window'&&rv.win&&rv.win.w>0&&rv.win.h>0){
for(const k of[1,dpr||1,2]){
const side=(rv.win.w- vw/ k)/ 2,foot=rv.win.h- vh/ k;
if(side>=-1&&side<=12&&foot>=-1&&foot<=12){base={x:rv.win.x+ Math.max(0,side),y:rv.win.y,w:vw/ k,h:vh/ k};break;}
}
}else if(surface==='monitor'&&rv.mon&&rv.mon.w>0&&rv.mon.h>0&&Math.abs(rv.mon.w/ rv.mon.h- vw/ vh)<0.01)base=rv.mon;
if(!base)return null;
const c={x:(rv.arr.x- base.x)/ base.w,y:(rv.arr.y- base.y)/ base.h,w:rv.arr.w/ base.w,h:rv.arr.h/ base.h};
return c.x>=-0.01&&c.y>=-0.01&&c.w>0.05&&c.h>0.05&&c.x+ c.w<=1.01&&c.y+ c.h<=1.01?c:null;
}
function viewOf(rv){
if(!rv||!(rv.t1>rv.t0)||!rv.arr||!(rv.arr.w>0)||!(rv.arr.h>0)||!screenTile)return null;
const v=screenTile.video,tr=screen&&screen.getVideoTracks()[0],st=tr&&tr.getSettings?tr.getSettings():{};
const view={t0:rv.t0,t1:rv.t1,aw:rv.arr.w,ah:rv.arr.h,crop:cropOf(rv,v.videoWidth,v.videoHeight,st.displaySurface,window.devicePixelRatio),
tracks:Array.isArray(rv.tracks)?rv.tracks.slice(0,256):[]};
return window.ssDrawLayer&&window.ssDrawLayer.shareTag?window.ssDrawLayer.shareTag(view):view;
}
function shareView(){
if(!screen)return;
const v=viewOf(myView),j=JSON.stringify(v);
if(screenTile)screenTile.view=v;
if(j===sentView)return;
const wait=100- (Date.now()- viewSentAt);
if(wait>0){clearTimeout(viewLater);viewLater=setTimeout(shareView,wait);return;}
sentView=j;viewSentAt=Date.now();
for(const s of sessions.values())if(s.kind==='screen'&&s.role==='caller')send(s,{t:'view',v});
redrawAll();
}
const okNum=(x,lim)=>Number.isFinite(x)&&Math.abs(x)<=lim;
function viewOk(v){
if(v===null)return true;
if(!v||typeof v!=='object'||!okNum(v.t0,1e7)||!okNum(v.t1,1e7)||!(v.t1>v.t0)||!okNum(v.aw,1e5)||!okNum(v.ah,1e5)||!(v.aw>0)||!(v.ah>0))return false;
if(v.crop!==null&&!(v.crop&&['x','y','w','h'].every((k)=>okNum(v.crop[k],2))&&v.crop.w>0&&v.crop.h>0))return false;
return Array.isArray(v.tracks)&&v.tracks.length<=256&&
v.tracks.every((t)=>Array.isArray(t)&&typeof t[0]==='string'&&t[0].length<=16&&okNum(t[1],1e6)&&okNum(t[2],1e5)&&t[2]>0&&typeof t[3]==='string'&&t[3].length<=64);
}
const{anchorOk,toPic,fromPic}=window.ssAnchor;
const KINDS={arrow:true,circle:true,text:true};
function noteOk(n){
return!!n&&typeof n==='object'&&typeof n.id==='string'&&/^[\w-]{4,40}$/.test(n.id)&&KINDS[n.kind]===true&&anchorOk(n.a)&&
(n.kind==='text'?typeof n.text==='string'&&n.text.length>=1&&n.text.length<=TEXT_MAX:anchorOk(n.b));
}
function clock(t){t=Math.max(0,t);const m=Math.floor(t/ 60);return m+ ':'+ (t- m*60).toFixed(1).padStart(4,'0');}
const notes=new Map();
let notesOn=kept('ss-share-notes')!=='0',tool='point';
const hue=(name)=>{let x=0;for(const c of String(name))x=(x*31+ c.charCodeAt(0))%360;return x;};
const myName=()=>(model&&model.me&&model.me.user)||'Sharer';
function notesFor(f){return f===screenTile?[...notes.values()]:(f&&f.session&&f.session.notes)||[];}
function board(f,s){
f.session=s;
f.points=[];
const cv=make('canvas','board');
const bar2=make('div','board-bar');
const tools={};
for(const[k,label]of[['point','Point'],['arrow','Arrow'],['circle','Circle'],['text','Text']]){
tools[k]=button(label,()=>{tool=k;for(const x of Object.values(tools))x.classList.toggle('on',x===tools[k]);});
tools[k].classList.toggle('on',tool===k);
bar2.append(tools[k]);
}
const show=make('input');show.type='checkbox';show.checked=notesOn;
show.addEventListener('change',()=>{notesOn=show.checked;kept('ss-share-notes',notesOn?'1':'0');redrawAll();});
const showL=make('label','call-opt');showL.append(show,' Notes');
bar2.append(showL,button(s?'Clear mine':'Clear all',()=>clearNotes(f)));
const wipe=button('Clear kept notes',()=>{if(window.ssDrawLayer&&window.ssDrawLayer.shareClear)window.ssDrawLayer.shareClear(say);});
wipe.title='A note you draw on one of the studio’s tracks is also kept on the project’s drawings (the Project page’s Drawings), after the share ends. This takes yours away, for everyone.';
bar2.append(wipe);
if(s)bar2.append(button('Save as comments',()=>saveNotes(f)));
f.full=button('Full screen',()=>fullScreen(f));
bar2.append(f.full);
if(s){
f.popB=button('Pop out',()=>popOut(s));
f.popB.hidden=!canPop();
bar2.append(f.popB);
f.ask=button('Ask for control',()=>{s.ctlAsked=true;send(s,{t:'ctlask'});ctlUi(s);});
f.giveBack=button('Stop controlling',()=>send(s,{t:'ctlend'}),'stop');
f.ctlNote=make('span','call-opt ctl-note','');
bar2.append(f.ask,f.giveBack,f.ctlNote);
f.tabIndex=0;
const key=(down)=>(ev)=>{
if(!youCtl(s)||ev.isComposing)return;
ev.preventDefault();
ev.stopPropagation();
s.keys=s.keys||new Set();
if(down)s.keys.add(ev.code);else if(!s.keys.delete(ev.code))return;
sendIn(s,{e:'key',code:ev.code,down});
};
f.addEventListener('keydown',key(true));
f.addEventListener('keyup',key(false));
f.addEventListener('blur',()=>releaseKeys(s));
ctlUi(s);
}
if(s){
f.vol=make('input','call-vol');f.vol.type='range';f.vol.min=0;f.vol.max=1;f.vol.step=0.01;f.vol.value=kept('ss-share-volume')||'1';
f.vol.title='Its volume here';
f.vol.addEventListener('input',()=>{f.video.volume=+f.vol.value;kept('ss-share-volume',f.vol.value);});
f.meter=make('meter','call-level');f.meter.min=0;f.meter.max=1;
f.soundL=make('span','call-opt dim','');
f.soundBox=make('span','board-sound');f.soundBox.hidden=true;
f.soundBox.append(f.soundL,' ',f.vol,' ',f.meter);
bar2.append(f.soundBox);
}
f.cv=cv;
f.append(cv);
f.after(bar2);
f.bar=bar2;
let drag=null;
const pic=(ev)=>{const b=box(f.video),r=f.video.getBoundingClientRect();return b?{x:(ev.clientX- r.left- b.x)/ b.w,y:(ev.clientY- r.top- b.y)/ b.h}:null;};
cv.addEventListener('contextmenu',(ev)=>{if(youCtl(s))ev.preventDefault();});
cv.addEventListener('wheel',(ev)=>{
const p=youCtl(s)&&pic(ev);
if(!p)return;
ev.preventDefault();
const k=ev.deltaMode===1?40:ev.deltaMode===2?400:1;
sendIn(s,{e:'wheel',x:p.x,y:p.y,dx:Math.round(ev.deltaX*k),dy:Math.round(ev.deltaY*k)});
},{passive:false});
cv.addEventListener('pointerdown',(ev)=>{
const p=pic(ev);
if(!p||p.x<0||p.x>1||p.y<0||p.y>1)return;
if(youCtl(s)){
if(ev.button>2)return;
ev.preventDefault();
f.focus();
cv.setPointerCapture(ev.pointerId);
return sendIn(s,{e:'down',b:ev.button,x:p.x,y:p.y});
}
const a=fromPic(f.view,p.x,p.y);
if(tool==='point')return point(f,a);
if(tool==='text'){
ev.preventDefault();
const project=ssAsk.project(),view=f.view||null;
ssAsk.prompt('Note','',{doc:f.ownerDocument,yes:'Add the note'}).then((said)=>{
const text=(said||'').trim().slice(0,TEXT_MAX);
if(text&&f.isConnected)addNote(f,{id:rid(),kind:'text',a,text},project,view);
});
return;
}
drag={kind:tool,a,b:a};
cv.setPointerCapture(ev.pointerId);
});
cv.addEventListener('pointermove',(ev)=>{
if(youCtl(s)){const p=pic(ev);if(p&&(cv.hasPointerCapture(ev.pointerId)||(p.x>=0&&p.x<=1&&p.y>=0&&p.y<=1)))moveIn(s,p);return;}
const p=drag&&pic(ev);
if(p){drag.b=fromPic(f.view,p.x,p.y);f.drag=drag;redraw(f);}
});
cv.addEventListener('pointerup',(ev)=>{
if(youCtl(s)){const p=pic(ev);if(p&&ev.button<=2)sendIn(s,{e:'up',b:ev.button,x:p.x,y:p.y});return;}
if(!drag)return;
const d=drag;drag=null;f.drag=null;
const pa=toPic(f.view,d.a),pb=toPic(f.view,d.b);
if(pa&&pb&&Math.hypot(pa.x- pb.x,pa.y- pb.y)>0.005)addNote(f,{id:rid(),kind:d.kind,a:d.a,b:d.b});
redraw(f);
});
new ResizeObserver(()=>{layout(f);redraw(f);}).observe(f);
f.video.addEventListener('resize',()=>{layout(f);redraw(f);});
document.addEventListener('fullscreenchange',()=>{layout(f);redraw(f);});
}
function popOut(s){
const f=s.tile;
if(!f)return;
if(f.popped&&!f.popped.closed)return f.popped.focus();
(window.ssTabs?ssTabs.room():Promise.resolve(true)).then((ok)=>{
if(!ok)return;
const w=window.open(location.pathname+ '?pop=share&call='+ encodeURIComponent(s.id),'ss-share-'+ s.id,'popup,width=1000,height=660');
if(!w)say('The browser didn’t open the window (allow pop-ups for this page).');
});
}
function adopt(id,w,host){
const s=sessions.get(id),f=s&&s.tile;
if(!f||!f.bar)return false;
host.append(w.document.adoptNode(f),w.document.adoptNode(f.bar));
f.popped=w;
w.document.title=s.user+ '’s screen · StudioSync';
const re=()=>{layout(f);redraw(f);};
w.addEventListener('resize',re);
w.document.addEventListener('fullscreenchange',re);
w.addEventListener('pagehide',()=>back(f));
clearInterval(f.popTimer);
f.popTimer=setInterval(()=>{if(w.closed)back(f);},1000);
f.video.play().catch(()=>{});
setTimeout(re,50);
return true;
}
function back(f){
if(!f.popped)return;
clearInterval(f.popTimer);
f.popped=null;
if(!f.session||sessions.get(f.session.id)!==f.session)return;
big.append(document.adoptNode(f));
f.after(document.adoptNode(f.bar));
f.video.play().catch(()=>{});
layout(f);redraw(f);
}
function point(f,a){
f.points.push({a,by:'you',until:Date.now()+ 2500});
animate(f);
if(f.session)send(f.session,{t:'point',a});
else for(const s of sessions.values())if(s.kind==='screen'&&s.role==='caller')send(s,{t:'point',a,by:myName()});
}
function addNote(f,n,project,view=f.view){
if(window.ssDrawLayer&&window.ssDrawLayer.shareNote)window.ssDrawLayer.shareNote(n,view,project);
if(!f.session)return keepNote(Object.assign(n,{by:myName()}));
f.session.mine=f.session.mine||new Set();
f.session.mine.add(n.id);
send(f.session,{t:'note',n});
}
function keepNote(n){
notes.set(n.id,n);
while(notes.size>NOTES_MAX)notes.delete(notes.keys().next().value);
shareNotes();
}
function shareNotes(){
const list=[...notes.values()].map((n)=>({id:n.id,kind:n.kind,a:n.a,b:n.b,text:n.text,by:n.by}));
for(const s of sessions.values())if(s.kind==='screen'&&s.role==='caller')send(s,{t:'notes',list});
redrawAll();
}
function clearNotes(f){
if(f.session)return send(f.session,{t:'clear'});
notes.clear();
shareNotes();
}
async function saveNotes(f){
const s=f.session,v=f.view,mine=(s.notes||[]).filter((n)=>s.mine&&s.mine.has(n.id)&&!(s.saved&&s.saved.has(n.id)));
if(!mine.length)return say('No notes of yours to save yet.');
s.saved=s.saved||new Set();
const project=ssAsk.project();
let n2=0;
for(const n of mine){
const tr='t'in n.a&&v?v.tracks.find((t)=>t[0]===n.a.k):null;
const where='t'in n.a?'['+ clock(n.a.t)+ (tr?' '+ tr[3]:'')+ '] ':'';
try{await ssTabs.act('chat',{...project,text:where+ (n.kind==='text'?n.text:'('+ n.kind+ ')')+ ' (on '+ s.user+ '’s screen share)'});s.saved.add(n.id);n2++;}
catch(e){say('A note wasn’t saved: '+ why(e));break;}
}
if(n2)say(n2+ (n2===1?' note':' notes')+ ' saved to this project’s chat.');
}
function fullScreen(f){
const d=f.ownerDocument;
if(d.fullscreenElement)return d.exitFullscreen().catch(()=>{});
(f.requestFullscreen?f.requestFullscreen():Promise.reject(new Error('no full screen here'))).catch((e)=>say('Full screen didn’t start: '+ why(e)));
}
function layout(f){
const v=f.video,c=f.view&&f.view.crop,full=f.ownerDocument.fullscreenElement===f;
f.classList.toggle('cropped',!!(full&&c));
if(!(full&&c)||!v.videoWidth){v.style.cssText='';return;}
const W=f.clientWidth,H=f.clientHeight,aw=c.w*v.videoWidth,ah=c.h*v.videoHeight,k=Math.min(W/ aw,H/ ah);
v.style.cssText='position:absolute;max-height:none;object-fit:fill;width:'+ v.videoWidth*k+ 'px;height:'+ v.videoHeight*k+ 'px;left:'+
((W- aw*k)/ 2- c.x*v.videoWidth*k)+ 'px;top:'+ ((H- ah*k)/ 2- c.y*v.videoHeight*k)+ 'px;clip-path:inset('+
[c.y*v.videoHeight,(1- c.x- c.w)*v.videoWidth,(1- c.y- c.h)*v.videoHeight,c.x*v.videoWidth].map((x)=>Math.max(0,x*k)+ 'px').join(' ')+ ')';
}
function redrawAll(){for(const f of[screenTile,...[...sessions.values()].map((s)=>s.tile)])if(f&&f.cv){layout(f);redraw(f);}}
function animate(f){
const w=f.ownerDocument.defaultView||window;
if(!f.anim){f.anim=true;w.requestAnimationFrame(function go(){redraw(f);if(f.points.length&&f.isConnected)w.requestAnimationFrame(go);else f.anim=false;});}
}
function redraw(f){
const cv=f.cv,v=f.video,b=v&&box(v);
if(!cv)return;
const dpr=(f.ownerDocument.defaultView||window).devicePixelRatio||1,W=f.clientWidth,H=f.clientHeight;
if(cv.width!==Math.round(W*dpr)||cv.height!==Math.round(H*dpr)){cv.width=Math.round(W*dpr);cv.height=Math.round(H*dpr);}
const g=cv.getContext('2d');
g.setTransform(dpr,0,0,dpr,0,0);
g.clearRect(0,0,W,H);
if(!b)return;
const px=(a)=>{const p=toPic(f.view,a);return p&&{x:v.offsetLeft+ b.x+ p.x*b.w,y:v.offsetTop+ b.y+ p.y*b.h};};
g.lineWidth=3;g.font='600 13px system-ui, sans-serif';g.textBaseline='middle';
const label=(text,x,y,col)=>{
const w=g.measureText(text).width+ 10;
g.fillStyle='rgba(0,0,0,.7)';g.fillRect(x,y- 10,w,20);
g.fillStyle=col;g.fillText(text,x+ 5,y);
};
const draw=(n,ghost)=>{
const pa=px(n.a),pb=n.b&&px(n.b),col='hsl('+ hue(n.by)+ ',85%,60%)';
if(!pa)return;
g.strokeStyle=col;g.lineWidth=3;g.globalAlpha=ghost?0.6:1;
if(n.kind==='arrow'&&pb){
const ang=Math.atan2(pb.y- pa.y,pb.x- pa.x);
g.beginPath();g.moveTo(pa.x,pa.y);g.lineTo(pb.x,pb.y);
for(const s of[-1,1]){g.moveTo(pb.x,pb.y);g.lineTo(pb.x- 14*Math.cos(ang+ s*0.45),pb.y- 14*Math.sin(ang+ s*0.45));}
g.stroke();
}else if(n.kind==='circle'&&pb){
g.beginPath();g.ellipse((pa.x+ pb.x)/ 2,(pa.y+ pb.y)/ 2,Math.abs(pb.x- pa.x)/ 2+ 2,Math.abs(pb.y- pa.y)/ 2+ 2,0,0,Math.PI*2);g.stroke();
}
if(n.kind==='text')label(n.text,pa.x,pa.y,col);
else if(!ghost)label(n.by,Math.min(pa.x,pb?pb.x:pa.x)+ 4,Math.min(pa.y,pb?pb.y:pa.y)- 12,col);
g.globalAlpha=1;
};
if(notesOn)for(const n of notesFor(f))if(noteOk(n))draw(n,false);
if(f.drag)draw({kind:f.drag.kind,a:f.drag.a,b:f.drag.b,by:'you'},true);
const t=Date.now();
f.points=f.points.filter((p)=>p.until>t);
for(const p of f.points){
const q=px(p.a);
if(!q)continue;
const left=(p.until- t)/ 2500;
g.globalAlpha=Math.min(1,left*2.5);
g.fillStyle='hsl('+ hue(p.by)+ ',85%,60%)';g.strokeStyle='#fff';g.lineWidth=2;
g.beginPath();g.arc(q.x,q.y,8+ 6*left,0,Math.PI*2);g.fill();g.stroke();
label(p.by,q.x+ 14,q.y,'#fff');
g.globalAlpha=1;
}
const c=f.session&&f.session.cur,q=c&&t- c.at<CUR_IDLE&&!youCtl(f.session)&&px({fx:c.x,fy:c.y});
if(q){
g.save();
g.translate(q.x,q.y);
g.beginPath();g.moveTo(0,0);g.lineTo(0,19);g.lineTo(4.5,14.5);g.lineTo(8,22);g.lineTo(11,20.8);g.lineTo(7.6,13.5);g.lineTo(14,13.5);g.closePath();
g.fillStyle='#fff';g.strokeStyle='#000';g.lineWidth=1.5;g.fill();g.stroke();
g.restore();
label(f.session.user,q.x+ 14,q.y+ 26,'hsl('+ hue(f.session.user)+ ',85%,70%)');
}
}
function newPC(s){
const pc=new RTCPeerConnection({iceServers:model&&Array.isArray(model.ice)?model.ice:[]});
pc.ontrack=(e)=>{
const stream=e.streams[0]||new MediaStream([e.track]);
if(s.tile){if(s.tile.video.srcObject!==stream)s.tile.video.srcObject=stream;return;}
s.tile=s.kind==='screen'?tile(stream,s.user+ '’s screen (click to point)',{big:true,muted:true})
:tile(stream,s.user,{muted:!audioBox.checked});
if(s.kind==='screen'){board(s.tile,s);s.tile.view=s.view;fullLabel(s.tile);if(s.sound)heard(s,s.sound);}
};
pc.onconnectionstatechange=()=>{
if(pc.connectionState==='connected'){s.state='live';clearTimeout(s.timer);render();}
else if(pc.connectionState==='failed')end(s,'Couldn’t connect to '+ s.user+ ' over Tailscale (is Tailscale up on both, and the page allowed the microphone or camera?)',true);
};
pc.ondatachannel=(e)=>wire(s,e.channel);
return pc;
}
function send(s,m){if(s.dc&&s.dc.readyState==='open'){const j=JSON.stringify(m);if(j.length<=MSG_MAX)s.dc.send(j);}}
function wire(s,dc){
s.dc=dc;
dc.onopen=()=>{
if(s.kind==='screen'&&s.role==='caller'){tellSound(s);send(s,{t:'view',v:viewOf(myView)});shareNotes();tellCtl(s);if(myCur)send(s,{t:'cur',x:myCur.x,y:myCur.y});}
};
dc.onmessage=(e)=>{
if(typeof e.data!=='string'||e.data.length>MSG_MAX||s.kind!=='screen')return;
let p=null;
try{p=JSON.parse(e.data);}catch(err){return;}
if(!p||typeof p!=='object')return;
if(s.role==='caller'){
if(p.t==='point'){
const a=anchorOk(p.a)?p.a:{fx:p.x,fy:p.y};
if(!anchorOk(a)||!screenTile)return;
screenTile.points.push({a,by:s.user,until:Date.now()+ 2500});
animate(screenTile);
for(const o of sessions.values())if(o!==s&&o.kind==='screen'&&o.role==='caller')send(o,{t:'point',a,by:s.user});
}else if(p.t==='note'&&noteOk(p.n)&&!notes.has(p.n.id)){
if([...notes.values()].filter((n)=>n.dev===s.dev).length>=NOTES_EACH)return;
keepNote({id:p.n.id,kind:p.n.kind,a:p.n.a,b:p.n.kind==='text'?undefined:p.n.b,text:p.n.kind==='text'?p.n.text:undefined,by:s.user,dev:s.dev});
}else if(p.t==='clear'){
for(const[id,n]of notes)if(n.dev===s.dev)notes.delete(id);
shareNotes();
}else if(p.t==='ctlask')asked(s);
else if(p.t==='ctlend'){if(ctlBy===s)takeBack();askDone(s);}
else if(p.t==='in')control(s,p);
return;
}
if(p.t==='view'&&viewOk(p.v)){s.view=p.v;if(s.tile){s.tile.view=p.v;layout(s.tile);redraw(s.tile);fullLabel(s.tile);}}
else if(p.t==='notes'&&Array.isArray(p.list)&&p.list.length<=NOTES_MAX){
s.notes=p.list.filter((n)=>noteOk(n)&&typeof n.by==='string'&&n.by.length<=64).map((n)=>Object.assign({},n,{by:s.mine&&s.mine.has(n.id)?'you':n.by}));
if(s.tile)redraw(s.tile);
}else if(p.t==='point'&&anchorOk(p.a)&&typeof p.by==='string'&&p.by.length<=64&&s.tile){s.tile.points.push({a:p.a,by:p.by,until:Date.now()+ 2500});animate(s.tile);}
else if(p.t==='sound'&&SOUND[p.mode])heard(s,p.mode);
else if(p.t==='cur'){
const ok=Number.isFinite(p.x)&&Number.isFinite(p.y)&&p.x>=0&&p.x<=1&&p.y>=0&&p.y<=1;
s.cur=ok?{x:p.x,y:p.y,at:Date.now()}:null;
if(s.tile){redraw(s.tile);clearTimeout(s.curTimer);s.curTimer=setTimeout(()=>{if(s.tile)redraw(s.tile);},CUR_IDLE+ 50);}
}else if(p.t==='ctl'){
const was=youCtl(s);
s.ctl={can:p.can===true,on:p.on===true,by:typeof p.by==='string'?p.by.slice(0,64):'',you:p.you===true};
if(typeof p.no==='string'||s.ctl.on)s.ctlAsked=false;
if(typeof p.no==='string'&&p.no)say(p.no.slice(0,160)+ '.');
if(was&&!s.ctl.you){releaseKeys(s);say('Control went back to '+ s.user+ '.');}
if(!was&&s.ctl.you&&s.tile){s.tile.focus();say('You’re in control of '+ s.user+ '’s window. They take it back by moving their mouse.');}
ctlUi(s);
if(s.tile)redraw(s.tile);
}
};
}
function fullLabel(f){if(f.full)f.full.textContent=f.view&&f.view.crop?'Full screen: like your own REAPER':'Full screen';}
function heard(s,mode){
s.sound=mode;
const f=s.tile;
if(f&&f.soundBox){
f.soundBox.hidden=mode==='none';
f.soundL.textContent=SOUND[mode]+ ':';
f.video.volume=+f.vol.value;
if(mode!=='none'&&f.video.muted){f.video.muted=false;f.video.play().catch(()=>{f.video.muted=true;say('Click the picture to hear '+ s.user+ '’s share.');});}
if(!f.ac&&mode!=='none'&&f.video.srcObject&&f.video.srcObject.getAudioTracks().length){
try{
f.ac=new AudioContext();
const an=f.ac.createAnalyser();
f.ac.createMediaStreamSource(new MediaStream(f.video.srcObject.getAudioTracks())).connect(an);
level(an,f.meter);
}catch(e){}
}
}
duck(s,mode!=='none');
}
function duck(s,on){
clearInterval(s.duckTimer);s.duckTimer=null;
if(on&&!(model&&model.live))on=false;
if(on)s.duckTimer=setInterval(()=>post({t:'duck',to:s.dev,on:true}).catch(()=>{}),DUCK_EVERY);
if(on||s.ducked)post({t:'duck',to:s.dev,on}).catch(()=>{});
s.ducked=on;
}
function waitConnect(s){clearTimeout(s.timer);s.timer=setTimeout(()=>{if(s.state!=='live')end(s,'Couldn’t connect to '+ s.user+ '.',true);},CONNECT_FOR);}
async function start(o,kind,extra){
const s={id:rid(),dev:o.dev,user:o.user,kind,role:'caller',state:'starting'};
sessions.set(s.id,s);
render();
try{
const stream=kind==='call'?await startCam():await startScreen(extra&&extra.fx);
if(kind==='screen'&&stream)await allowAddresses();
if(!sessions.has(s.id))return dropIdle();
s.pc=newPC(s);
for(const t of stream.getTracks())if(kind==='call'||t.kind==='video')s.pc.addTrack(t,stream);
if(kind==='call'&&!stream.getAudioTracks().length)s.pc.addTransceiver('audio',{direction:'recvonly'});
if(kind==='screen'){
s.atx=s.pc.addTransceiver('audio',{direction:'sendonly',streams:[stream]}).sender;
if(shareSound)await s.atx.replaceTrack(shareSound.track);
}
wire(s,s.pc.createDataChannel('pointer'));
const offer=await s.pc.createOffer();
await s.pc.setLocalDescription(kind==='screen'?{type:'offer',sdp:musicSdp(offer.sdp)}:offer);
await gathered(s.pc);
if(!sessions.has(s.id))return;
const sdp=kind==='screen'?musicSdp(s.pc.localDescription.sdp):s.pc.localDescription.sdp;
await post({t:'offer',to:s.dev,call:s.id,kind,audio:kind==='call'?stream.getAudioTracks().length>0:!!shareSound,sdp,re:extra&&extra.re});
s.state='calling';
s.timer=setTimeout(()=>end(s,o.user+ ' didn’t answer.',true),RING_FOR);
}catch(e){
if(kind==='screen'&&docked)failedHere=true;
end(s,(kind==='call'?'The call didn’t start: ':'Screen share didn’t start: ')+ why(e),false);
}
render();
}
function incoming(m){
const s={id:m.call,dev:m.dev,user:m.user,kind:m.kind,role:'callee',state:'ringing',offer:m.sdp};
sessions.set(s.id,s);
s.timer=setTimeout(()=>end(s,'Missed: '+ s.user+ (s.kind==='screen'?' wanted to show you their screen.':' called.'),false),RING_FOR);
}
async function accept(s){
s.state='starting';
clearTimeout(s.timer);
render();
try{
const stream=s.kind==='call'?await startCam():null;
if(!stream)await allowAddresses();
if(!sessions.has(s.id))return dropIdle();
s.pc=newPC(s);
await s.pc.setRemoteDescription({type:'offer',sdp:s.offer});
if(stream)for(const t of stream.getTracks())s.pc.addTrack(t,stream);
const ans=await s.pc.createAnswer();
await s.pc.setLocalDescription(s.kind==='screen'?{type:'answer',sdp:musicSdp(ans.sdp)}:ans);
await gathered(s.pc);
if(!sessions.has(s.id))return;
await post({t:'answer',to:s.dev,call:s.id,sdp:s.kind==='screen'?musicSdp(s.pc.localDescription.sdp):s.pc.localDescription.sdp});
if(s.state!=='live')s.state='connecting';
waitConnect(s);
}catch(e){end(s,'Couldn’t answer: '+ why(e),true);}
render();
}
async function answered(s,m){
if(s.role!=='caller'||!s.pc||s.pc.signalingState!=='have-local-offer')return;
try{
await s.pc.setRemoteDescription({type:'answer',sdp:m.sdp});
if(s.state!=='live')s.state='connecting';
waitConnect(s);
}catch(e){end(s,'Couldn’t connect: '+ why(e),true);}
render();
}
function end(s,text,tell){
if(sessions.get(s.id)!==s)return;
sessions.delete(s.id);
clearTimeout(s.timer);
if(s.ducked||s.duckTimer)duck(s,false);
if(tell&&s.state!=='ringing')post({t:'bye',to:s.dev,call:s.id}).catch(()=>{});
if(s.pc)s.pc.close();
if(ctlBy===s){ctlBy=null;takeBack();}
askDone(s);
clearTimeout(s.mvTimer);clearTimeout(s.curTimer);
if(s.tile&&s.tile.popped){const w=s.tile.popped;clearInterval(s.tile.popTimer);s.tile.popped=null;try{w.close();}catch(e){}}
if(s.tile){
if(s.tile.ownerDocument.fullscreenElement===s.tile)s.tile.ownerDocument.exitFullscreen().catch(()=>{});
if(s.tile.ac)s.tile.ac.close().catch(()=>{});
if(s.tile.bar)s.tile.bar.remove();
s.tile.remove();
}
if(text)say(text);
if(!dropIdle()&&s.kind==='screen'&&s.role==='caller'){for(const[id,n]of notes)if(n.dev===s.dev)notes.delete(id);shareNotes();}
render();
}
function dropIdle(){
const rest=[...sessions.values()];
if(!rest.some((x)=>x.kind==='call'&&x.state!=='ringing'))stopCam();
if(rest.some((x)=>x.kind==='screen'&&x.role==='caller'))return false;
stopScreen();
return true;
}
function decline(s){post({t:'busy',to:s.dev,call:s.id}).catch(()=>{});end(s,null,false);}
const pid=rid(),born=Date.now(),PEER_FOR=5000;
const peers=new Map();
let chan=null,told='';
const camTrack=(k)=>(cam?cam.getTracks().find((t)=>t.kind===k):null);
const onOff=(t)=>(t?t.enabled:null);
const mine=()=>[...sessions.values()].filter((s)=>s.state!=='ringing').map((s)=>({id:s.id,user:s.user,dev:s.dev,kind:s.kind,role:s.role,state:s.state}));
function openChan(dev){
if(chan||typeof dev!=='string'||!dev||!window.BroadcastChannel)return;
chan=new BroadcastChannel('studiosync-call-'+ dev.slice(0,64));
chan.onmessage=(e)=>heardChan(e.data);
setInterval(()=>tellChan(true),2000);
tellChan(true);
}
function tellChan(again){
if(!chan)return;
const st={t:'state',pid,pop:popName,born,held:mine(),mic:onOff(camTrack('audio')),cam:onOff(camTrack('video'))};
const j=JSON.stringify(st);
if(j===told&&!again)return;
told=j;
chan.postMessage(st);
}
function livePeers(){const t=Date.now();for(const[k,p]of peers)if(t- p.at>PEER_FOR)peers.delete(k);return[...peers.values()];}
const str=(x,n)=>typeof x==='string'&&x.length>0&&x.length<=n;
function heardChan(m){
if(!m||typeof m!=='object'||!str(m.pid,64)||m.pid===pid)return;
if(m.t==='state'&&Array.isArray(m.held)){
const key=(p)=>(p?JSON.stringify([p.pop,p.held,p.mic,p.cam]):'');
const was=key(peers.get(m.pid));
const p={pid:m.pid,pop:typeof m.pop==='string'?m.pop:'',born:Number(m.born)||0,at:Date.now(),
mic:typeof m.mic==='boolean'?m.mic:null,cam:typeof m.cam==='boolean'?m.cam:null,
held:m.held.filter((x)=>x&&str(x.id,64)&&str(x.user,200)&&str(x.dev,200)).slice(0,8)
.map((x)=>({id:x.id,user:x.user,dev:x.dev,kind:x.kind==='screen'?'screen':'call',role:x.role==='caller'?'caller':'callee',state:String(x.state||'').slice(0,20)}))};
peers.set(m.pid,p);
if(key(p)!==was)render();
}else if(m.t==='gone'){peers.delete(m.pid);render();}
else if(m.t==='do'&&m.to===pid)doIt(m);
}
function holder(){
if(mine().length)return pid;
const list=livePeers();
const h=list.find((p)=>p.held.length);
if(h)return h.pid;
if(popCall)return pid;
const pc=list.find((p)=>p.pop==='call');
if(pc)return pc.pid;
if(!popName)return pid;
const main=list.filter((p)=>!p.pop).sort((a,z)=>a.born- z.born)[0];
return main?main.pid:pid;
}
function doIt(m){
const s=str(m.id,64)?sessions.get(m.id):null;
const tr=m.what==='mic'?camTrack('audio'):m.what==='cam'?camTrack('video'):null;
if(m.what==='call'&&m.o&&str(m.o.dev,200)&&str(m.o.user,200)&&model)start({dev:m.o.dev,user:m.o.user,host:str(m.o.host,200)?m.o.host:''},'call');
else if(m.what==='answer'&&s&&s.state==='ringing')accept(s);
else if(m.what==='end'&&s)end(s,null,true);
else if(tr){tr.enabled=!tr.enabled;render();}
}
function press(what,extra,to){
to=to||holder();
if(to===pid||!chan)return doIt(Object.assign({what},extra));
chan.postMessage(Object.assign({t:'do',pid,to,what},extra));
if(what==='call'||what==='answer')say('In the StudioSync window that holds the call'+ (livePeers().some((p)=>p.pid===to&&p.pop==='call')?' (the call’s own window).':'.'));
}
let holdT=0;
const laDo=(k,on)=>post({t:'la',k,on}).catch((e)=>say('Live audio: '+ why(e)));
function showVideo(){
secOpen=sec.hidden;
if(!popName)kept('ss-call-open',secOpen?'1':'0');
render();
if(!sec.hidden)sec.scrollIntoView({block:'nearest'});
}
const laBar=top&&(()=>{
const b={press:null};
b.main=button('',()=>b.press&&b.press(),'sscall-main');
b.more=button('',()=>{},'sscall-more');
b.more.append(ssIcon('chevron'));
b.more.setAttribute('aria-label','More for live audio');
b.box=make('div','ssmenulist');
b.theirs=make('p','sscall-theirs');
b.deaf=button('Stop hearing others',()=>{b.drop.close();laDo('deaf',true);});
b.deaf.title='Hear nobody, and send nothing, until you press Not hearing others.';
b.hold=button('Hold to talk',()=>{},'sscall-hold');
b.hold.title='Heard while you hold it (and a moment after), even when muted. A key: StudioSync - Live audio hold to talk.';
b.hold.addEventListener('pointerdown',(e)=>{
if(holdT)return;
e.preventDefault();
const send=(how)=>post({t:'la',k:'hold',kind:'talking',how}).catch(()=>{});
send(true);
holdT=setInterval(()=>send(true),200);
const up=()=>{removeEventListener('pointerup',up);removeEventListener('pointercancel',up);removeEventListener('blur',up);clearInterval(holdT);holdT=0;send('tail');};
addEventListener('pointerup',up);addEventListener('pointercancel',up);addEventListener('blur',up);
});
b.video=button('',()=>{b.drop.close();showVideo();});
b.link=make('a','btn','Open the studio’s call');
b.link.target='_blank';b.link.rel='noopener noreferrer';
b.link.addEventListener('click',()=>b.drop.close());
b.box.append(b.theirs,b.deaf,b.hold,b.video,b.link);
top.append(b.main,b.more,b.box);
b.drop=ssShell.drop(b.more,b.box);
ssShell.fold(b.main,()=>b.does||b.main.textContent);
ssShell.fold(b.more);
return b;
})();
function audioFace(la,video){
if(!la)return video&&{icon:'video',words:'Video',title:sec.hidden?'Show the video calls and screen share: who you can call, the pictures':'Hide the video section (a call keeps going)',press:showVideo,on:!sec.hidden};
if(la.left)return{icon:'mic',words:'Join live audio',cls:'go',press:()=>laDo('join',true),title:'You left live audio on this computer: join to hear and be heard again (as Mute me and Stop hearing others say).'};
if(la.deaf)return{icon:'deaf',words:'Not hearing others',cls:'off',press:()=>laDo('deaf',false),does:'Hear the others again',title:'You’re not hearing the others, and they don’t hear you. Press: hear everyone again (and be heard, unless you’d muted).'};
if(la.mute)return{icon:'micoff',words:'Muted',cls:'off',press:()=>laDo('mute',false),does:'Unmute me',title:'Muted: the others don’t hear you. Press: unmute.'};
return{icon:'mic',words:'Mic on',press:()=>laDo('mute',true),does:'Mute me',title:'Live audio: the others hear your input, and you hear them. Press: mute me.'};
}
let callLink='';
function drawTop(){
if(!top)return;
const la=(model&&model.la&&(model.live||model.la.left)&&model.la)||null,video=!always&&!!model&&(can||sessions.size>0);
const theirs=la&&window.ssEnv&&ssEnv.where==='remote';
const env=(window.ssTabs&&ssTabs.topics.env)||{},link=always?'':callLink;
const f=audioFace(la,video)||(link?{icon:'video',words:'Open the call',title:'Opens the studio’s call link in the browser: '+ link,press:()=>window.open(link,'_blank','noopener')}:null);
if(f){
const key=[f.icon,f.words,f.cls,theirs].join();
if(laBar.key!==key){
laBar.key=key;
laBar.main.replaceChildren(ssIcon(f.icon),make('span','',f.words));
laBar.main.className='sscall-main '+ (f.cls||'');
}
laBar.main.title=f.title;
if(f.on==null)laBar.main.removeAttribute('aria-expanded');else laBar.main.setAttribute('aria-expanded',String(f.on));
laBar.press=f.press;
laBar.does=f.does;
}
if(theirs){
const words=(env.computer||'The studio’s computer')+ '’s live audio: '+ (la.left?'left':la.deaf?'not hearing others':la.mute?'muted':'mic on');
if(laBar.theirs.textContent!==words){laBar.theirs.textContent=words;laBar.more.replaceChildren(ssIcon(f.icon),ssIcon('chevron'));}
laBar.theirs.title='That computer’s microphone and speakers, not this device’s: mute, stop hearing others or join on the computer itself.';
laBar.more.title=words;
}else if(laBar.theirs.textContent){laBar.theirs.textContent='';laBar.more.replaceChildren(ssIcon('chevron'));}
if(!theirs)laBar.more.title='Stop hearing others, Hold to talk, video'+ (link?', the studio’s call':'');
laBar.main.hidden=!!theirs;
laBar.theirs.hidden=!theirs;
laBar.deaf.hidden=!la||!!theirs||!!la.left||!!la.deaf;
laBar.hold.hidden=!la||!!theirs||!!la.left||!la.gate;
laBar.video.hidden=!la||!video;
laBar.video.textContent=sec.hidden?'Show video and screen share':'Hide video and screen share';
laBar.link.hidden=!link||!(la||video);
if(link&&laBar.link.getAttribute('href')!==link){laBar.link.href=link;laBar.link.title=link;}
laBar.more.hidden=[laBar.theirs,laBar.deaf,laBar.hold,laBar.video,laBar.link].every((e)=>e.hidden);
if(laBar.more.hidden&&!laBar.box.hidden)laBar.drop.close();
top.hidden=!f;
const parts=[];
for(const s of sessions.values()){
if(s.state!=='ringing')continue;
const r=make('span','sscall-ring');
r.append(make('strong','',s.user),make('span','sscall-what',s.kind==='screen'?' wants to show you their screen':' is calling'),
button(s.kind==='screen'?'Watch':'Answer',()=>press('answer',{id:s.id}),'go'),button('No thanks',()=>decline(s)));
parts.push(r);
}
const held=mine().map((x)=>({x,here:true,mic:onOff(camTrack('audio')),cam:onOff(camTrack('video'))}));
for(const p of livePeers())for(const x of p.held)held.push({x,here:false,to:p.pid,mic:p.mic,cam:p.cam});
for(const c of held.slice(0,3)){
const x=c.x,what=x.kind==='screen'?(x.role==='caller'?'Sharing with ':'Watching '):'Call: ';
const to=c.here?pid:c.to;
const r=make('span','sscall-live');
r.append(make('span','sscall-what',what+ x.user+ (x.state==='live'?'':' · '+ (STATE[x.state]||x.state))+ (c.here?'':' (another window)')));
if(x.kind==='call'&&typeof c.mic==='boolean')r.append(button(c.mic?'Mic':'Mic off',()=>press('mic',{},to),c.mic?'':'off'));
if(x.kind==='call'&&typeof c.cam==='boolean')r.append(button(c.cam?'Camera':'Camera off',()=>press('cam',{},to),c.cam?'':'off'));
r.append(button(x.kind==='screen'&&x.role==='caller'?'Stop':'Hang up',()=>press('end',{id:x.id},to),'stop'));
parts.push(r);
}
line.toggleAttribute('data-sharing',held.some(({x})=>x.kind==='screen'));
line.replaceChildren(...parts);
line.hidden=!parts.length;
}
function take(r){
model=r;
if(r.me)openChan(r.me.dev);
if(r.boot!==boot){boot=r.boot;last=0;}
for(const m of r.msgs||[]){
if(!(m.seq>last))continue;
last=m.seq;
const s=sessions.get(m.call);
if(m.out){
if(s&&s.role==='callee'&&s.state==='ringing'&&(m.t==='answer'||m.t==='busy'))end(s,m.t==='answer'?'Answered in another StudioSync window.':null,false);
if(m.t==='busy')asksIn.delete(m.call);
continue;
}
if(m.t==='ask'){if(canShare&&m.what==='window'&&!asksIn.has(m.call))asksIn.set(m.call,Object.assign({at:Date.now()},m));continue;}
if(winAsks.has(m.call)&&(m.t==='busy'||m.t==='error')){
const w=winAsks.get(m.call);
winAsks.delete(m.call);
say(m.t==='busy'?w.user+ ' said no to showing '+ w.fx+ '’s window.':'The ask didn’t reach '+ w.user+ ': '+ m.why+ '.');
continue;
}
if(m.t==='error'){if(s)end(s,'Couldn’t reach '+ s.user+ ': '+ m.why+ '.',false);continue;}
if(m.t==='offer'){
if(can&&!s){
incoming(m);
const w=m.re&&winAsks.get(m.re);
if(w&&w.dev===m.dev&&m.kind==='screen'){winAsks.delete(m.re);accept(sessions.get(m.call));}
}
continue;
}
if(!s||s.dev!==m.dev)continue;
if(m.t==='answer')answered(s,m);
else if(m.t==='bye'&&s.state==='ringing')end(s,'Missed: '+ s.user+ (s.kind==='screen'?' wanted to show you their screen.':' called.'),false);
else if(m.t==='bye')end(s,s.user+ (s.kind==='screen'?(s.role==='caller'?' stopped watching.':' stopped sharing.'):' hung up.'),false);
else if(m.t==='busy')end(s,s.user+ ' didn’t take it.',false);
}
for(const a of r.answers||[])for(const s of sessions.values())if(s.asking&&s.askId===a.call){if(a.yes===true)allow(s);else deny(s);}
if(screen&&screen.fx&&!areaSent)shareArea();
const old=Date.now()- WIN_ASK_FOR;
for(const[id,w]of winAsks)if(w.at<old)winAsks.delete(id);
for(const[id,a]of asksIn)if(a.at<old)asksIn.delete(id);
render();
}
const winAsks=new Map();
const asksIn=new Map();
function askWindow(o){
const to=((model&&model.open)||[]).filter((x)=>x.user===o.user);
if(!to.length)return say(o.user+ '’s StudioSync page isn’t open, so they can’t share the window yet: ask them to open it.');
for(const x of to){
const id=rid();
winAsks.set(id,{dev:x.dev,user:o.user,fx:o.fx,at:Date.now()});
post({t:'ask',to:x.dev,call:id,what:'window',token:o.token,fx:String(o.fx||'').slice(0,200)}).catch((e)=>say('The ask didn’t go: '+ why(e)));
}
say('Asked '+ o.user+ ' to show you '+ o.fx+ '’s window: it opens in the Video section when they say yes.');
}
function showWindow(m){
if(screen)return say('Stop your screen share first, then Show it.');
asksIn.delete(m.call);
post({t:'fxwin',token:m.token}).catch(()=>{});
say('Pick the plug-in’s window ('+ m.fx+ ') in the browser’s list.');
start({dev:m.dev,user:m.user},'screen',{re:m.call,fx:{token:m.token,fx:m.fx}});
}
function noWindow(m){asksIn.delete(m.call);post({t:'busy',to:m.dev,call:m.call}).catch(()=>{});render();}
const STATE={starting:'starting…',calling:'waiting for them to answer…',connecting:'connecting…',live:'live',ringing:'asking you'};
function render(){
sec.hidden=!model||!(always||secOpen||sessions.size>0||asksIn.size>0);
callPop.hidden=popCall||!canPop()||!can;
for(const s of sessions.values())if(s.tile&&s.tile.popB)s.tile.popB.hidden=!canPop();
drawTop();
tellChan(false);
if(!model)return;
audioBox.disabled=!!cam;
if(!audioSet&&!cam)audioBox.checked=!model.live;
soundLabel.hidden=!canShare;
soundMeter.hidden=!shareSound;
browser.hidden=!(docked&&(!can||!canShare||failedHere));
rings.replaceChildren();
now.replaceChildren();
for(const m of asksIn.values()){
const r=make('div','ring');
r.append(make('strong','',m.user),make('span','',' asks to see your '+ m.fx+ ' window (the plug-in they’re trying from you)'),
button('Show it',()=>showWindow(m),'go'),button('No thanks',()=>noWindow(m)));
rings.append(r);
}
for(const s of sessions.values())if(s.asking){
const r=make('div','ring');
r.append(make('strong','',s.user),make('span','',' asks to control '+ (screen&&screen.fx?'your '+ screen.fx.fx+ ' window':'the window you’re sharing')+
' (inside it only; you take it back by moving your mouse or Ctrl+Alt+Esc)'),button('Allow',()=>allow(s),'go'),button('Deny',()=>deny(s)));
rings.append(r);
}
for(const s of sessions.values()){
const what=s.kind==='screen'?(s.role==='caller'?'Showing your screen to ':'Watching the screen of '):'Video call with ';
if(s.state==='ringing'){
const r=make('div','ring');
r.append(make('strong','',s.user),make('span','',s.kind==='screen'?' wants to show you their screen':' is calling (video)'),
button(s.kind==='screen'?'Watch':'Answer',()=>press('answer',{id:s.id}),'go'),button('No thanks',()=>decline(s)));
rings.append(r);
continue;
}
const li=make('li');
li.append(make('span','',what),make('strong','',s.user),make('span','dim',' · '+ (STATE[s.state]||s.state)),
button(s.kind==='screen'&&s.role==='caller'?'Stop':'Hang up',()=>end(s,null,true),'stop'));
now.append(li);
}
people.replaceChildren();
if(!can){
people.append(make('li','dim',docked?'Video calls can’t start in this view.'
:'Video needs this computer’s own StudioSync page (127.0.0.1) or the docked view: a phone link isn’t a secure page, so the browser keeps the camera and screen share off.'));
}else{
for(const o of model.open||[]){
const busy=(kind,role)=>[...sessions.values()].some((s)=>s.dev===o.dev&&s.kind===kind&&(!role||s.role===role))||
livePeers().some((p)=>p.held.some((x)=>x.dev===o.dev&&x.kind===kind&&(!role||x.role===role)));
const li=make('li');
li.append(make('span','name',o.user),make('span','dim',o.host?' '+ o.host:''));
const call=button('Call',()=>press('call',{o:{dev:o.dev,user:o.user,host:o.host||''}}));call.disabled=busy('call');
const share=button('Share screen',()=>start(o,'screen'));share.disabled=!canShare||busy('screen','caller');
if(!canShare)share.title='This view can’t capture the screen: open StudioSync in your browser';
li.append(call,share);
people.append(li);
}
if(!(model.open||[]).length)people.append(make('li','dim','Nobody else has StudioSync open now. Each collaborator’s page must be open for a call.'));
}
const watching=[...sessions.values()].filter((s)=>s.kind==='screen'&&s.role==='caller').map((s)=>s.user);
bar.hidden=!screen;
if(screen){
const parts=[make('span','',(screen.fx?'You’re sharing your '+ screen.fx.fx+ ' window':'You’re sharing your screen')+ (watching.length?' with '+ watching.join(', '):'')+
(shareSound?', with '+ SOUND[shareSound.mode]:'')+ '.')];
if(ctl.on)parts.push(make('span','ctl-who',(ctl.who||'Someone')+ ' is in control (move your mouse or press Ctrl+Alt+Esc to take it back).'),button('Take back',takeBack,'stop'));
bar.replaceChildren(...parts,button('Stop',stopSharing,'stop'));
}
bar.classList.toggle('in-control',!!(screen&&ctl.on));
}
function onState(s){
const t=s.topics||{},r=s.topics&&s.topics.rtc;
if(t.rtview&&screen){myView=t.rtview.on?t.rtview:null;shareView();}
if(t.env){
const l=/^https:\/\//.test(t.env.call||'')?t.env.call:'';
if(l!==callLink){callLink=l;drawTop();}
}
if(!r)return;
take(r);
if(can&&s.engine&&!hereTimer){post({t:'here'}).catch(()=>{});hereTimer=setInterval(()=>post({t:'here'}).catch(()=>{}),HERE_EVERY);}
if(!s.engine&&hereTimer){clearInterval(hereTimer);hereTimer=null;}
}
addEventListener('ss-state',(e)=>onState(e.detail||{}));
addEventListener('ss-win',()=>{if(model)render();});
const seeded=()=>{if(window.ssTabs)onState({engine:ssTabs.engine(),topics:ssTabs.topics});};
addEventListener('ss-tabs',seeded);
seeded();
addEventListener('pagehide',()=>{
if(chan)chan.postMessage({t:'gone',pid});
if(screen&&areaSent)input({t:'unshare'});
for(const s of sessions.values()){
if(s.ducked)post({t:'duck',to:s.dev,on:false},true).catch(()=>{});
if(s.state!=='ringing')post({t:'bye',to:s.dev,call:s.id},true).catch(()=>{});
}
});
window.ssShare={canWatch:can,askWindow,adopt};
window.ssCallTest={musicSdp,cropOf,toPic,fromPic,viewOk,noteOk,anchorOk,clock,areaOf,
state:()=>({sessions,notes,screenTile,ctl,ctlBy,myCur,areaSent,asksIn,winAsks,pid,peers:livePeers(),holder:holder()})};
})();
