'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const arr=(x)=>(Array.isArray(x)?x:[]);
const SEND_EVERY=60;
const HOLD_FOR=1500;
const LO=-60,HI=12;
const dbOf=(v)=>(v>0?20*Math.log10(v):-Infinity);
const posOfGain=(v)=>Math.max(0,Math.min(1,(dbOf(v)- LO)/ (HI- LO)));
const gainOfPos=(p)=>(p<=0.001?0:Math.pow(10,(LO+ p*(HI- LO))/ 20));
const dbText=(v)=>{const d=dbOf(v);return d<=LO+ 0.05?'-inf':(d>0?'+':'')+ d.toFixed(1);};
const panText=(p)=>(Math.abs(p)<0.005?'C':(p<0?'L':'R')+ Math.round(Math.abs(p)*100));
function slider(o){
const el=mk('div','mxsl'+ (o.vertical?' mxv':' mxh'));
const fill=mk('div','mxfill'),knob=mk('div','mxknob');
el.append(fill,knob);
el.tabIndex=0;
el.setAttribute('role','slider');
el.setAttribute('aria-label',o.label);
el.setAttribute('aria-orientation',o.vertical?'vertical':'horizontal');
el.setAttribute('aria-valuemin',o.min);
el.setAttribute('aria-valuemax',o.max);
const s={el,value:o.reset,held:0,dragging:false,disabled:false,sentAt:0,timer:0};
function paint(){
const p=o.pos(s.value)*100;
if(o.vertical){knob.style.bottom=p+ '%';fill.style.height=p+ '%';}else{knob.style.left=p+ '%';fill.style.width=p+ '%';}
el.setAttribute('aria-valuenow',o.now(s.value));
el.setAttribute('aria-valuetext',(o.say||o.text)(s.value));
el.title=o.label+ ': '+ o.text(s.value)+ (s.why?' ('+ s.why+ ')':'');
}
function send(done){
clearTimeout(s.timer);
const now=performance.now();
if(done||now- s.sentAt>=SEND_EVERY){s.sentAt=now;o.move(s.value,done);return;}
s.timer=setTimeout(()=>send(false),SEND_EVERY- (now- s.sentAt));
}
function set(v,done){s.value=v;s.held=performance.now()+ HOLD_FOR;paint();send(done);}
let start=null,lastTap=0;
el.addEventListener('pointerdown',(e)=>{
if(e.button>0)return;
if(s.disabled){if(s.why)said.textContent='Locked: '+ s.why+ '.';return;}
e.preventDefault();
el.focus({preventScroll:true});
const now=performance.now();
if(now- lastTap<320){lastTap=0;set(o.reset,true);return;}
lastTap=now;
const r=el.getBoundingClientRect();
start={x:e.clientX,y:e.clientY,p:o.pos(s.value),size:o.vertical?r.height:r.width,moved:false};
el.setPointerCapture(e.pointerId);
s.dragging=true;
});
el.addEventListener('pointermove',(e)=>{
if(!start)return;
const d=o.vertical?start.y- e.clientY:e.clientX- start.x;
if(!start.moved&&Math.abs(d)<3)return;
start.moved=true;
const fine=e.shiftKey?0.25:1;
set(o.val(Math.max(0,Math.min(1,start.p+ (d/ Math.max(40,start.size))*fine))),false);
});
const end=()=>{
if(!start)return;
const moved=start.moved;
start=null;
s.dragging=false;
if(moved)set(s.value,true);
};
el.addEventListener('pointerup',end);
el.addEventListener('pointercancel',end);
el.addEventListener('keydown',(e)=>{
if(s.disabled)return;
const k={ArrowUp:1,ArrowRight:1,ArrowDown:-1,ArrowLeft:-1,PageUp:5,PageDown:-5}[e.key];
if(!k)return;
e.preventDefault();
set(o.val(Math.max(0,Math.min(1,o.pos(s.value)+ k*o.step))),true);
});
s.show=(v)=>{if(s.dragging||performance.now()<s.held)return;s.value=v;paint();};
s.drop=()=>{s.held=0;};
s.enable=(on,why)=>{s.disabled=!on;s.why=on?'':why;el.classList.toggle('off',!on);el.setAttribute('aria-disabled',String(!on));paint();};
paint();
return s;
}
const dbNow=(v)=>Math.round(Math.max(LO,Math.min(HI,dbOf(v)))*10)/ 10;
const DB={now:dbNow,min:LO,max:HI,text:(v)=>dbText(v)+ ' dB'};
const panSay=(p)=>(Math.abs(p)<0.005?'centre':Math.round(Math.abs(p)*100)+ '% '+ (p<0?'left':'right'));
const fader=(label,move)=>slider({...DB,label,vertical:true,pos:posOfGain,val:gainOfPos,reset:1,step:1/ (HI- LO),move});
const hfader=(label,move)=>slider({...DB,label,pos:posOfGain,val:gainOfPos,reset:1,step:1/ (HI- LO),move});
const panner=(label,move)=>slider({label,pos:(p)=>(p+ 1)/ 2,val:(x)=>Math.round((x*2- 1)*100)/ 100,reset:0,step:0.01,text:panText,say:panSay,now:(p)=>Math.round(p*100),min:-100,max:100,move});
const page=mk('section','mixer');
page.setAttribute('aria-labelledby','mix-h');
const h=mk('h2','','Mixer');
h.id='mix-h';
const help=(hd,about,words)=>{
const b=mk('button','quiet mxq'),p=mk('p','dim mxnote',words);
b.type='button';
b.append(ssIcon('help'));
b.setAttribute('aria-label','About '+ about);
b.setAttribute('aria-expanded','false');
p.hidden=true;
b.addEventListener('click',()=>{p.hidden=!p.hidden;b.setAttribute('aria-expanded',String(!p.hidden));});
hd.append(' ',b);
return p;
};
const note=help(h,'the Mixer','Solo is live for everyone on Studio mix. The master is each person’s own listening level. Plug-in windows stay in REAPER.');
const viewL=mk('p','dim mxview');
const said=mk('p','mxsaid');
said.setAttribute('role','status');
const strips=mk('div','mxstrips');
const monH=mk('h2','','Your monitor mix');
const monNote=help(monH,'your monitor mix','How loud, and where from left to right, each collaborator’s live audio comes in, only for you: never the project’s mix, never sent.');
const mon=mk('div','mxmon');
const mixes=mk('div','mxmixes');
mixes.hidden=true;
function drawMixes(t){
mixes.hidden=!(t&&t.on);
if(mixes.hidden)return;
const s=JSON.stringify([t.mixes,t.now]);
if(s===mixes.dataset.sig)return;
mixes.dataset.sig=s;
const btn=(words,title,fn,cls)=>{const b=mk('button',cls||'mxm',words);b.type='button';b.title=title;b.addEventListener('click',fn);return b;};
const names=arr(t.mixes);
mixes.replaceChildren(mk('span','dim',names.length?'Local presets':'Keep these levels on this computer:'));
for(const n of names){
const g=mk('span','mxmix');
g.setAttribute('role','group');
g.setAttribute('aria-label','Mix '+ n);
const on=btn(n,'Hear this mix',()=>act({mixes:{recall:n}}));
on.setAttribute('aria-pressed',String(n===t.now));
const ren=btn('Rename','Rename '+ n,()=>{
const project=ssAsk.project();
ssAsk.prompt('A new name for the mix '+ n,n,{yes:'Rename'}).then((to)=>{if(to&&to.trim()&&to.trim()!==n)act({mixes:{rename:n,to:to.trim()},...project});});
});
const del=btn('','Delete '+ n,()=>{
const project=ssAsk.project();
ssAsk.confirm('Delete the mix '+ n+ '? What you hear now stays.',{yes:'Delete the mix',danger:true}).then((yes)=>{if(yes)act({mixes:{delete:n},...project});});
});
del.append(ssIcon('close'));
del.setAttribute('aria-label',del.title);
g.append(on,ren,del);
mixes.append(g);
}
mixes.append(btn('Save local preset…','Keep these levels, mutes and pans under a name, only on this computer',()=>{
const project=ssAsk.project();
ssAsk.prompt('Name this mix (a name you have already is saved over)',t.now||'',{yes:'Save the mix'}).then((said)=>{if(said&&said.trim())act({mixes:{save:said.trim()},...project});});
}));
}
const fbH=mk('h2','','Mix feedback');
const fbNote=help(fbH,'Mix feedback','Measures the mix and each shared track (your time selection, or the whole song): loudness, peaks, phase, low mids. Fixed rules, no AI, and nothing leaves the computer. REAPER renders first, so playback stops.');
const fbBtn=mk('button','mxfbgo','Automatic mix check');
fbBtn.type='button';
const fbSaid=mk('p','mxfbsaid');
fbSaid.setAttribute('role','status');
const fbList=mk('ul','mxfbnotes');
let fbWas=null;
function drawFb(){
const t=ssTabs.topics.mixfb||{};
const here=!window.ssEnv||window.ssEnv.where!=='remote';
if(fbWas!==null&&JSON.stringify(t)!==fbWas)fbWas=null;
const busy=fbWas!==null||!!t.busy;
fbBtn.hidden=!here;
fbBtn.disabled=busy;
fbSaid.textContent=fbWas!==null?'Rendering in REAPER…':t.busy?'Measuring…'
:t.why||(t.range?'Notes for '+ t.range+ ':':here?'':'Check it on the computer running StudioSync.');
fbList.replaceChildren(...(busy?[]:arr(t.notes)).map((x)=>mk('li','',x)));
}
const fbCard=mk('div','card mxcard'),monCard=mk('div','card mxcard'),low=mk('div','mxlow');
fbCard.append(fbH,fbNote,fbBtn,fbSaid,fbList);
monCard.append(monH,monNote,mixes,mon);
low.append(fbCard,monCard);
page.append(h,note,viewL,said,strips,low);
const saved=mk('details','mxsaved'),savedList=mk('div'),result=mk('span','dim');
const choice=(label,fn)=>{
const b=mk('button','btn quiet',label);
b.type='button';
b.addEventListener('click',fn);
return b;
};
const request=(op,key,name,project=ssAsk.project())=>{
ssTabs.act('session',{savedmix:{op,key,name,page:me},...project}).catch(()=>{
result.textContent='Couldn’t reach StudioSync. Open Saved mixes again.';
});
};
const nameMix=async(row)=>{
const project=ssAsk.project();
const name=await ssAsk.prompt(row?'Rename this mix':'Name this mix for everyone',row?.name||'',{yes:row?'Rename':'Save this mix'});
if(name?.trim())request(row?'rename':'save',row?.id,name.trim(),project);
};
const save=choice('Save this mix',()=>nameMix());
saved.append(mk('summary','','Saved mixes'),save,result,savedList);
let savedSig,savedSong,lastReply;
function drawSaved(opening=false){
if(!saved.open)return;
const s=ssTabs.topics.session||{},song=ssTabs.topics.mix?.song,reply=s.said;
if(opening||savedSong!==song){
savedSong=song;
lastReply=reply?.n;
result.textContent='';
}else if(reply&&reply.n!==lastReply){
lastReply=reply.n;
if(reply.savedmix)result.textContent=reply.text;
}
const sig=JSON.stringify([s.savedmixes,s.viewonly,s.hearing?.saved]);
if(sig===savedSig)return;
savedSig=sig;
savedList.replaceChildren();
if(!arr(s.savedmixes).length)savedList.append(mk('p','dim',s.savedmixes?'No mixes saved yet.':'Loading saved mixes…'));
for(const row of arr(s.savedmixes)){
const line=mk('div','mxsavedrow'),about=mk('div'),more=mk('div','mxsavedactions');
const when=new Date(row.at*1000).toLocaleString(undefined,{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'});
about.append(mk('b','',row.name),mk('div','dim',row.who+ ' · '+ when));
more.hidden=true;
const menu=choice('More',()=>{more.hidden=!more.hidden;menu.setAttribute('aria-expanded',String(!more.hidden));});
menu.setAttribute('aria-expanded','false');
menu.setAttribute('aria-label','More for '+ row.name);
const on=row.id===s.hearing?.saved;
const hear=choice(on?'Go back':'Listen',()=>{
if(on)ssTabs.act('session',{mix:'back'}).catch(()=>{});
else request('listen',row.id);
});
more.append(choice('Use as My mix',()=>request('mine',row.id)));
if(!s.viewonly)more.append(choice('Make it the studio mix',async()=>{
const project=ssAsk.project();
if(await ssAsk.confirm('Everyone on Studio mix will hear “'+ row.name+ '” on tracks you can change. We’ll keep the current studio mix.',{yes:'Make it the studio mix'}))request('studio',row.id,undefined,project);
}));
if(row.edit)more.append(choice('Rename',()=>nameMix(row)),choice('Delete',async()=>{
const project=ssAsk.project();
if(await ssAsk.confirm('Delete “'+ row.name+ '” for everyone?',{yes:'Delete',danger:true}))request('delete',row.id,undefined,project);
}));
line.append(about,hear,menu,more);
savedList.append(line);
}
}
let listed=false;
const refresh=()=>{
const visible=shown&&saved.open&&!document.hidden;
if(visible)request('list');
else if(listed)request('close');
listed=visible;
};
saved.addEventListener('toggle',()=>{if(saved.open)drawSaved(true);refresh();});
addEventListener('ss-saved-mixes',()=>{saved.open=true;saved.scrollIntoView({block:'nearest'});});
if(window.ssMixSwitch)note.after(ssMixSwitch('On My mix, faders, mute and solo still work in View. They only change your mix. '),saved);
const VIEW='View: switch to Edit, top left, to change it';
const editing=()=>!window.ssDaw||ssDaw.editing();
if(window.ssDaw){note.after(ssDaw.modeSwitch(page));ssDaw.onEdit(()=>{last.mix=null;draw();});}
function paintView(){
const v=!editing();
viewL.hidden=!v;
const own=ssTabs.ownMix();
const t=(own?'Your monitor mix still works.':'Solo and your monitor mix still work.')
+ (window.ssDaw&&ssDaw.head&&ssDaw.head.ro?'':own?' Press Edit to change shared controls.':' Press Edit to change the mix for everyone.');
if(v&&viewL.textContent!==t)viewL.textContent=t;
}
let shown=false,n=0;
const want=(on)=>{if(on!==false&&!(shown&&!document.hidden))return;refresh();ssTabs.act('mixer',{want:on!==false}).catch(()=>{});};
setInterval(want,10000);
document.addEventListener('visibilitychange',()=>{if(shown)want(!document.hidden);});
ssTabs.add('mixer','Mixer',page,(on)=>{shown=on;want(on);if(on){last={};fbWas=null;draw();}});
const pending={};
const me='mx'+ Math.random().toString(36).slice(2,10)+ '-';
function act(o,from){
const k=o.fx?'fx':o.send?'send':o.set&&(o.set.k==='p'||o.set.k!=='s'&&!ssTabs.ownMix())?'set':null;
if(k){
if(!editing()){said.textContent=VIEW+ '.';if(from&&from.drop)from.drop();last.mix=null;draw();return;}
o=Object.assign({},o,{[k]:Object.assign({},o[k],{edit:true})});
if(window.ssDaw)ssDaw.edited();
}
if(drawn&&(o.set||o.fx||o.send))o=Object.assign({showing:drawn},o);
const id=me+ (++n);
if(from)pending[n]=from;
ssTabs.act('mixer',Object.assign({id},o)).catch(()=>{said.textContent='Couldn’t reach Live sync.';if(from&&from.drop)from.drop();});
}
fbBtn.addEventListener('click',()=>{
fbWas=JSON.stringify(ssTabs.topics.mixfb||{});
drawFb();
ssTabs.act('mixer',{id:me+ 'fb'+ (++n),feedback:true}).catch(()=>{fbWas=null;drawFb();fbSaid.textContent='Couldn’t reach Live sync.';});
});
let rows={},sig='',masterF=null,masterM=null,drawn;
function meter(){const m=mk('div','mxmeter');m.append(mk('div','mxpeak'));m.setAttribute('aria-hidden','true');return m;}
function setMeter(m,db){
if(!m)return;
const p=Math.max(0,Math.min(1,(db- LO)/ (HI- LO)));
m.firstChild.style.height=(p*100)+ '%';
m.classList.toggle('hot',db>=0);
}
function build(m){
drawn=m.showing;
strips.replaceChildren();
rows={};
for(const s of arr(m.strips)){
const r={o:s.o};
const el=mk('div','mxstrip');
if(s.o)el.dataset.o=s.o;
if(s.rgb)el.style.setProperty('--mxc',s.rgb);
const name=mk('div','mxname',s.name||'(no name)');
name.title=s.name||'';
const fx=mk('ul','mxfx');
r.fx=arr(s.fx).map((f)=>{
const li=mk('li'),b=mk('button','mxfxb',f.n||'plug-in');
b.type='button';
b.disabled=!!f.x;
b.title=f.x?'This computer’s own, or running on a collaborator’s: change it in REAPER.':'On or bypassed, for everyone (the normal sync). Its window stays in REAPER.';
b.addEventListener('click',()=>{const on=b.getAttribute('aria-pressed')!=='true';b.setAttribute('aria-pressed',String(on));act({fx:{o:s.o,i:f.i,g:f.g,name:f.n,on}},{drop(){last.mix=null;draw();}});});
li.append(b);
fx.append(li);
return{b,f};
});
if(!r.fx.length)fx.append(mk('li','dim mxnone','no plug-ins'));
const sends=mk('div','mxsends');
r.sends=arr(s.sends).map((x)=>{
const row=mk('div','mxsend');
const sl=hfader('Send to '+ x.name,(v,done)=>act({send:{o:s.o,i:x.i,to:x.to,c:x.c,v,done}},sl));
row.append(mk('span','mxsendn'+ (x.m?' muted':''),'to '+ x.name),sl.el);
sends.append(row);
return{sl,x};
});
r.pan=panner(s.name+ ' pan',(v,done)=>act({set:{o:s.o,k:'p',v,done}},r.pan));
r.vol=fader(s.name+ ' volume',(v,done)=>act({set:{o:s.o,k:'v',v,done}},r.vol));
r.meter=meter();
r.db=mk('div','mxdb');
const fz=mk('div','mxfz');
fz.append(r.meter,r.vol.el);
r.by=mk('div','mxby');
r.why=mk('div','mxwhy');
r.mute=mk('button','mxm','M');
r.solo=mk('button','mxs','S');
r.mute.type=r.solo.type='button';
r.mute.setAttribute('aria-label',s.name+ ' mute');
r.solo.setAttribute('aria-label',s.name+ ' solo');
r.solo.title='Solo';
r.mute.addEventListener('click',()=>{const on=r.mute.getAttribute('aria-pressed')!=='true';r.mute.setAttribute('aria-pressed',String(on));act({set:{o:s.o,k:'m',v:on?1:0,done:true}},{drop(){last.mix=null;draw();}});});
r.solo.addEventListener('click',()=>{const on=r.solo.getAttribute('aria-pressed')!=='true';r.solo.setAttribute('aria-pressed',String(on));act({set:{o:s.o,k:'s',v:on?1:0,done:true}});});
const btns=mk('div','mxbtns');
btns.append(r.mute,r.solo);
r.pant=mk('div','mxpant');
el.append(name,r.why,fx,sends,r.pan.el,r.pant,r.by,btns,r.db,fz);
strips.append(el);
rows[s.o]=r;
}
const el=mk('div','mxstrip mxmaster');
masterF=fader('Master volume (yours only)',()=>{});
masterF.enable(false,'your own listening level, set in REAPER');
masterM=meter();
const fz=mk('div','mxfz');
fz.append(masterM,masterF.el);
masterF.db=mk('div','mxdb');
const room=mk('div','mxbtns');
room.append(mk('button','','M'),mk('button','','S'));
el.append(mk('div','mxname','Master'),mk('p','dim mxmnote','Your own level, not shared'),room,masterF.db,fz);
strips.append(el);
if(!arr(m.strips).length)strips.prepend(state('','No tracks yet: a new track shows here once Live sync has looked at it.','','Ask again',()=>want(true)));
}
function values(m){
for(const s of arr(m.strips)){
const r=rows[s.o];
if(!r)continue;
const ed=editing(),may=!s.why&&ed,faders=may||ssTabs.ownMix()===true;
r.vol.enable(faders,s.why||VIEW);r.pan.enable(may,s.why||VIEW);
r.vol.show(s.v);r.pan.show(s.p);
ssTabs.text(r.db,dbText(r.vol.value)+ ' dB');
ssTabs.text(r.pant,'Pan '+ panText(r.pan.value));
r.solo.title=ssTabs.ownMix()||ssTabs.topics.session?.viewonly?'Solo here':'Solo for everyone on Studio mix';
r.mute.disabled=!faders;
r.mute.title=ssTabs.ownMix()?'Mute here':may?'Mute, for everyone':s.why||VIEW;
r.mute.setAttribute('aria-pressed',String(!!s.m));
r.solo.setAttribute('aria-pressed',String(!!s.s));
arr(s.fx).forEach((f,k)=>{const x=r.fx[k];if(x){x.b.setAttribute('aria-pressed',String(!!f.on));if(!f.x)x.b.disabled=!may;}});
arr(s.sends).forEach((x,k)=>{const y=r.sends[k];if(y){y.sl.enable(ed,VIEW);y.sl.show(x.v);}});
const by=s.by?[...new Set(Object.values(s.by))]:[];
r.by.textContent=by.length?by.join(', ')+ ' moving':'';
r.why.textContent=s.why||'';
r.why.title=s.why||'';
}
if(masterF&&m.master){masterF.show(m.master.v);ssTabs.text(masterF.db,dbText(m.master.v)+ ' dB');}
}
let monRows={},monSig='';
function drawMon(t){
if(!t||!t.on){
monSig='';
mon.replaceChildren(mk('p','dim',t&&t.error?'Couldn’t read live audio: '+ t.error:'Live audio is off for this studio (Settings > Studio).'));
return;
}
const s=JSON.stringify([!!t.play,!!t.pan,arr(t.peers).map((p)=>[p.peer,p.name])]);
if(s!==monSig){
monSig=s;
mon.replaceChildren();
monRows={};
const all=mk('div','mxmrow');
const allS=hfader('Everyone',(v,done)=>act({all:Math.min(4,v)},done?allS:null));
all.append(mk('span','mxmname','Everyone'),allS.el);
mon.append(all);
monRows['']={talk:allS};
for(const p of arr(t.peers)){
const row=mk('div','mxmrow');
const r={lv:meter()};
r.lv.classList.add('mxmlv');
r.talk=hfader(p.name+ ' Talk',(v)=>act({mon:{peer:p.peer,talk:Math.min(4,v)}},r.talk));
r.mute=mk('button','mxm','Mute');
r.mute.type='button';
r.mute.addEventListener('click',()=>{const on=r.mute.getAttribute('aria-pressed')!=='true';r.mute.setAttribute('aria-pressed',String(on));act({mon:{peer:p.peer,mute:on}});});
r.name=mk('span','mxmname',p.name);
const talk=mk('label','mxml');
talk.append(mk('span','dim',t.play?'Talk':'Volume'),r.talk.el);
row.append(r.name,r.lv,talk);
if(t.play){
r.play=hfader(p.name+ ' Play',(v)=>act({mon:{peer:p.peer,play:Math.min(4,v)}},r.play));
const play=mk('label','mxml');
play.append(mk('span','dim','Play'),r.play.el);
play.title='Their armed tracks, as they monitor them.';
row.append(play);
}
if(t.pan){
r.pan=panner(p.name+ ' pan',(v)=>act({mon:{peer:p.peer,pan:v}},r.pan));
const pan=mk('label','mxml mxmpan');
pan.append(mk('span','dim','Pan'),r.pan.el);
pan.title='Where you hear them, left to right. Double-tap: the middle.';
row.append(pan);
}
row.append(r.mute);
mon.append(row);
monRows[p.peer]=r;
}
if(!arr(t.peers).length)mon.append(mk('p','dim',t.running?'Nobody else is heard here yet.':'Starts while Live sync runs with a studio project in front.'));
}
monRows[''].talk.show(t.all);
for(const p of arr(t.peers)){
const r=monRows[p.peer];
if(!r)continue;
r.talk.show(p.talk);
if(r.play)r.play.show(p.play);
if(r.pan)r.pan.show(p.pan||0);
r.mute.setAttribute('aria-pressed',String(!!p.mute));
r.name.classList.toggle('dim',!p.live);
r.name.title=p.live?'':'Not heard yet';
setMeter(r.lv,Math.max(p.lt,p.lp));
}
}
function state(kind,words,later,label,fn){
const d=mk('div','state'+ (kind?' '+ kind:'')),b=mk('button','',label);
d.setAttribute('role','status');
b.type='button';
b.addEventListener('click',fn);
d.append(mk('p','',words));
if(later)d.append(mk('span','later',later));
d.append(b);
return d;
}
let last={};
function draw(){
if(!shown)return;
paintView();
drawSaved();
const T=ssTabs.topics;
const m=T.mix;
if(m!==last.mix||ssTabs.ownMix()!==last.own){
last.own=ssTabs.ownMix();
last.mix=m;
if(!m){
strips.replaceChildren(!ssTabs.engine()?state('offline','Live sync isn’t running on this computer, so there’s no mix to show.','','Open Health',()=>ssTabs.go('health'))
:state('loading','Asking Live sync for the mix…','Still nothing? Check that the project is open in REAPER and Live sync is on.','Ask again',()=>want(true)));
sig='';
}
else{
const s=JSON.stringify([m.showing,arr(m.strips).map((x)=>[x.o,x.name,x.rgb,arr(x.fx).map((f)=>[f.g,f.n,f.x]),arr(x.sends).map((y)=>[y.i,y.to,y.c,y.name,y.m])])]);
if(s!==sig){sig=s;build(m);}
values(m);
}
}
const mm=T.mixm;
if(mm&&mm!==last.mixm){
last.mixm=mm;
for(const o in rows)setMeter(rows[o].meter,(mm.p||{})[o]??LO);
setMeter(masterM,mm.master??LO);
}
if(!last.fb||T.mixfb!==last.mixfb){last.fb=true;last.mixfb=T.mixfb;drawFb();}
if(T.mixmon!==last.mixmon){last.mixmon=T.mixmon;drawMixes(T.mixmon);drawMon(T.mixmon);}
const r=T.mixr;
if(r&&r!==last.mixr&&typeof r.id==='string'&&r.id.startsWith(me)){
last.mixr=r;
const k=Number(r.id.slice(me.length)),from=pending[k];
for(const p in pending)if(Number(p)<=k)delete pending[p];
if(r.why){said.textContent='Not made: '+ r.why+ '.';if(from&&from.drop)from.drop();last.mix=null;draw();}
else said.textContent='';
}
}
addEventListener('ss-state',draw);
addEventListener('ss-tabs',draw);
})();
