'use strict';
(()=>{
const S=window.ssDaw,E=window.ssEnv||{where:'local',pop:null};
if(!S)return;
const HERE=E.where!=='remote';
const WHY='Another device only looks: do it on the computer itself';
const DRAG=4,HOLD_MS=3000,ASK_FOR=20,TAB_H=20,TEXT_MAX=600;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const button=(cls,text,tip)=>{const b=mk('button',cls,text);b.type='button';ssTip(b,tip);return b;};
const send=(o,el)=>ssTabs.act('stickies',o,el).catch(()=>{});
const layer=mk('div','snotes'),els=new Map();
S.wrap.append(layer);
const noteB=button('dnote','Add note',{name:'Add note',does:'Pin a note at the cursor, on the selected item’s track',why:HERE?'Notes come with a shared project that has Live sync on':WHY});
const modeL=mk('label','dnotes','Notes '),modeS=mk('select');
for(const m of['open','collapsed','hidden'])modeS.append(new Option(m,m));
modeL.append(modeS);
ssTip(modeL,{name:'Show notes',does:'Every note open, collapsed or not at all. Only you see the change'});
const talkB=button('dtalk','',{name:'Voice note'}),addB=mk('span','dadd');
addB.append(noteB,talkB);
S.page.querySelector('.dhistb').after(addB,modeL);
let D=null,front=null,drag=null,last='';
const held=new Map();
const place1=(n)=>n.pos+ '|'+ (n.oid||'');
const inTopic=(what,n)=>(what==='mode'?D.mode:!n?null:what==='open'?!!n.open:what==='at'?place1(n):false);
const find=(id)=>(D?D.list:[]).find((n)=>n.id===id);
function hold(what,id,v){
held.set(what+ id,{what,id,v,was:inTopic(what,find(id)),until:HERE?performance.now()+ HOLD_MS:Infinity});
draw();
if(HERE)setTimeout(draw,HOLD_MS+ 50);
}
const get=(what,id)=>{const h=held.get(what+ id);return h&&performance.now()<h.until?h:null;};
const tracks=()=>{const d=ssTabs.topics.draw;return D&&d&&d.key===D.key&&Array.isArray(d.tracks)?d.tracks:[];};
const ours=()=>!!(D&&S.head&&S.head.key===D.key);
const mode=()=>{const h=get('mode','');return h?h.v:D?D.mode:'open';};
function list(){
if(!ours()||mode()==='hidden')return[];
const all=HERE&&get('mode','');
return D.list.filter((n)=>!get('done',n.id)).map((n)=>{
const o=get('open',n.id),at=drag&&drag.at&&drag.id===n.id?drag.at:(get('at',n.id)||{}).v;
return Object.assign({},n,{open:o?o.v:all?all.v==='open':!!n.open},at?{pos:at.pos,oid:at.oid}:null);
});
}
S.X.noted=(id)=>list().some((n)=>n.id===id);
function ago(t){
const s=Math.max(0,Date.now()/ 1000- t);
if(s<60)return'now';
if(s<3600)return Math.floor(s/ 60)+ ' min ago';
if(s<86400)return Math.floor(s/ 3600)+ ' h ago';
return s<172800?'yesterday':Math.floor(s/ 86400)+ ' days ago';
}
const first=(x)=>{const[a,b]=x.split(/\s+/);return b&&a.length+ b.length<=14?a+ ' '+ b:a;};
const WORDLESS='Voice note';
const long=(x)=>new TextEncoder().encode(x).length>TEXT_MAX- 4;
function element(n,count){
const own=JSON.stringify([n.open,n.x,n.u,n.c,!!n.voice]),sig=own+ (count||'');
let r=els.get(n.id);
if(r&&(count===undefined?r.own===own:r.sig===sig))return r;
const el=r?r.el:mk('div');
if(!r){el.dataset.id=n.id;grab(el);layer.append(el);els.set(n.id,r={el});}
el.className='snote'+ (n.open?' open':'');
el.style.setProperty('--who',n.c||'#808080');
const top=button('sfold','',{name:n.open?'Collapse':n.u+ ': '+ n.x.slice(0,60),does:(n.open?'Click to make it a tab':'Click to open it')+ (HERE?'. Drag to move it':'')});
top.setAttribute('aria-expanded',String(n.open));
if(n.open){
const head=mk('span','shead');
head.append(mk('span','swho',n.u),mk('span','swhen',ago(n.t)));
top.append(head,mk('span','stext',n.x+ (long(n.x)?'… the rest is in Chat':'')));
const foot=mk('div','sfoot'),done=button('sdone','Done',{name:'Done',does:'Tick it off for everyone. It stays in Chat, where it can be opened again',why:WHY});
done.disabled=!HERE;
if(count)foot.append(button('snext',count,{name:'Next note',does:'Show the next note in this place'}));
if(n.voice){
const w=button('swords',n.x===WORDLESS?'Add words':'Fix words',{name:n.x===WORDLESS?'Add words':'Fix words',does:'Write what’s said in it, for everyone. The computer never changes your words',why:WHY});
w.disabled=!HERE;
foot.append(w);
}
foot.append(done);
el.replaceChildren(top,...(n.voice?[ssVoice.row(n.id)]:[]),foot);
}else{
if(n.voice)top.append(ssIcon('play'));
top.append(mk('span','stext',first(n.x)));
if(count)top.append(mk('span','scount',count));
el.replaceChildren(top);
}
if(r.own!==own){r.w=el.offsetWidth;r.h=el.offsetHeight;}
r.own=own;r.sig=sig;
return r;
}
const over=(m,all)=>all.find((o)=>m.x<o.x+ o.w&&o.x<m.x+ m.w&&m.y<o.y+ o.h&&o.y<m.y+ m.h);
function place(){
if(!layer.offsetParent){last='';return;}
const V=S.view(),tr=tracks(),lanes=tr.map((t,i)=>[S.laneY(i),S.laneH(i)]);
const sig=JSON.stringify([V,lanes,front,drag&&drag.at,Math.floor(Date.now()/ 60000)]);
if(sig===last)return;
last=sig;
const at=document.activeElement,on=layer.contains(at)&&{id:at.closest('.snote').dataset.id,cls:at.classList[0]};
const lane=new Map(tr.map((t,i)=>[String(t[0]),i])),all=[];
layer.style.left=V.HEAD+ 'px';layer.style.top=V.TOP+ 'px';
const W=V.W- V.HEAD,H=V.H- V.TOP;
for(const n of list()){
const x=Math.round((n.pos- V.x0)*V.pps),i=n.oid?lane.get(n.oid):undefined;
let y=0;
if(i!==undefined&&i<S.head.tracks.length){
const ly=lanes[i][0]- V.TOP,bot=ly+ lanes[i][1];
if(bot<=0||ly>=H)continue;
y=Math.max(ly,Math.min(bot- TAB_H- 4,0));
}
if(x>-240&&x<W)all.push({n,x,y:y+ 2,ord:n.t});
}
const shown=[],moving=all.find((e)=>drag&&drag.at&&e.n.id===drag.id),rest=all.filter((e)=>e!==moving);
const box=(e)=>{const r=element(e.n);e.w=r.w;e.h=r.h;return e;};
const up=(e)=>{if(e.y<H)e.y=Math.max(2,Math.min(e.y,H- e.h- 2));return e;};
for(const e of rest.filter((q)=>q.n.open).sort((p,q)=>(q.n.id===front)- (p.n.id===front)||q.ord- p.ord)){
up(box(e));
if(!over(e,shown)){e.all=[e];shown.push(e);}
}
for(const e of rest.filter((q)=>!q.all).sort((p,q)=>p.n.pos- q.n.pos||p.ord- q.ord)){
const c=e.n.open?{n:Object.assign({},e.n,{open:false}),x:e.x,y:e.y}:e;
const o=over(e.n.open?Object.assign(c,{w:60,h:TAB_H}):box(c),shown);
if(o)o.all.push(e);else{if(e.n.open)box(c);c.all=[e];shown.push(c);}
}
if(moving){up(box(moving));moving.all=[moving];shown.push(moving);}
const keep=new Set();
for(const m of shown){
const ids=m.all.sort((p,q)=>p.n.pos- q.n.pos||p.ord- q.ord).map((e)=>e.n.id),k=ids.length;
const r=element(m.n,k<2?null:m.n.open?ids.indexOf(m.n.id)+ 1+ ' of '+ k:'+'+ (k- 1));
r.ids=ids;r.open=m.n.open;
const when=r.el.querySelector('.swhen'),t=ago(m.n.t);
if(when&&when.textContent!==t)when.textContent=t;
r.el.classList.toggle('moving',m===moving);
r.el.style.transform='translate('+ m.x+ 'px,'+ m.y+ 'px)';
keep.add(m.n.id);
}
for(const[id,r]of els)if(!keep.has(id)){r.el.remove();els.delete(id);}
const r=on&&!layer.contains(document.activeElement)&&els.get(on.id);
if(r)(r.el.querySelector('.'+ on.cls)||r.el.querySelector('.sfold')).focus({preventScroll:true});
}
function draw(){
last='';
noteB.disabled=!HERE||!ours();
modeS.value=mode();
place();
}
const was=S.X.over;
S.X.over=()=>{if(was)was();place();};
function clicked(id,e){
const r=els.get(id);
if(!r)return;
if(e.target.closest('.sdone')){
send({done:id,on:true});
hold('done',id,true);
}else if(e.target.closest('.swords')){
fixWords(find(id));
}else if(e.target.closest('.vrow')){
}else if(e.target.closest('.snext')){
front=r.ids[(r.ids.indexOf(id)+ 1)%r.ids.length];
draw();
}else{
const ids=r.ids,open=!r.open;
front=id;
if(HERE)send({fold:ids,open});
for(const i of ids)hold('open',i,open);
}
}
function grab(el){
const id=el.dataset.id;
let dragged=false;
el.addEventListener('click',(e)=>{if(dragged)dragged=false;else clicked(id,e);});
el.addEventListener('wheel',(e)=>{e.preventDefault();S.wrap.querySelector('.dcv').dispatchEvent(new WheelEvent('wheel',e));},{passive:false});
el.addEventListener('contextmenu',(e)=>e.preventDefault());
el.addEventListener('pointerdown',(e)=>{
dragged=false;
if(e.button||!HERE||drag||e.target.closest('.sfoot, .vrow'))return;
const n=list().find((m)=>m.id===id),r=S.wrap.getBoundingClientRect(),dx=e.clientX- r.left- S.xOf(n.pos),project=ssAsk.project();
drag={id,at:null};
const move=(ev)=>{
if(ev.pointerId!==e.pointerId||(!drag.at&&Math.hypot(ev.clientX- e.clientX,ev.clientY- e.clientY)<DRAG))return;
const tr=tracks(),i=S.trackAt(ev.clientY- r.top);
drag.at={pos:Math.max(0,S.snapT(S.timeAt(ev.clientX- r.left- dx))),oid:tr[i]?String(tr[i][0]):undefined};
dragged=true;
place();
};
const end=(at)=>{
removeEventListener('pointermove',move);removeEventListener('pointerup',done);removeEventListener('pointercancel',stop);removeEventListener('keydown',key,true);
drag=null;
if(at&&place1(at)!==place1(n)){front=id;hold('at',id,at);send(Object.assign({},project,{move:{id,pos:at.pos,oid:at.oid}}));}else draw();
};
const done=(ev)=>{if(ev.pointerId===e.pointerId)end(drag.at);};
const stop=()=>end(null);
const key=(ev)=>{if(ev.key==='Escape'){ev.stopPropagation();dragged=true;end(null);}};
addEventListener('pointermove',move);addEventListener('pointerup',done);addEventListener('pointercancel',stop);addEventListener('keydown',key,true);
});
}
const clock=(t)=>Math.floor(t/ 60)+ ':'+ (t%60<10?'0':'')+ Math.floor(t%60);
function ask(pos,oid,track){
const project=ssAsk.project();
ssAsk.prompt((track?'On '+ track+ ', at ':'At ')+ clock(pos)+ '. Everyone here sees it.','',{title:'Add a note',yes:'Add'}).then((text)=>{
text=(text||'').trim();
if(text)send(Object.assign({},project,{add:{pos,oid:oid||undefined,text}}),noteB);
});
}
const askOn=(pos,i)=>{const t=tracks()[i];ask(pos,t&&String(t[0]),t&&String(t[2]||''));};
function fixWords(n){
if(!n||!n.voice)return;
const project=ssAsk.project(),was=n.voice.full||(n.x===WORDLESS?'':n.x);
ssAsk.prompt('What '+ n.u+ ' says in it, for everyone.',was,{title:'Words of a voice note',yes:'Save'}).then((text)=>{
text=(text||'').trim();
if(text&&text!==was)send(Object.assign({},project,{words:{id:n.id,text}}));
});
}
const taking=()=>!!((ssTabs.topics.env||{}).transport||{}).take;
const nameOf=(key)=>{const[song,room]=String(key).split('/');return room==='main'?song:song+ ' ('+ room+ ')';};
ssVoice.button(talkB,{
to:'stickies',taking,where:(c)=>nameOf(c.key),
off:()=>(!HERE?WHY:!ours()?'Notes come with a shared project that has Live sync on':taking()?'REAPER is recording: a voice note waits until it’s done'
:!(navigator.mediaDevices&&window.MediaRecorder)?'This browser can’t use a microphone here':''),
place:()=>{const t=tracks()[S.lane()];return{key:D.key,pos:Math.max(0,S.cursorNow()),oid:t?String(t[0]):undefined};},
ready:(c)=>HERE&&ours()&&c.key===D.key&&!taking(),
answer:(cid)=>D&&D.got&&D.got[cid],
send:(c,file)=>ssTabs.act('stickies',{voice:{cid:c.cid,id:file.id,size:file.size,kind:c.kind,len:c.len,pos:c.pos,oid:c.oid,key:c.key}}),
note:(id)=>{const n=find(id);return n&&n.voice&&Object.assign({u:n.u},n.voice);},
ask:(id)=>send({play:id}),
});
const me=[...crypto.getRandomValues(new Uint8Array(8))].map((x)=>x.toString(16).padStart(2,'0')).join('');
let heard=null;
async function hear(){
const h=D&&D.hear;
if(!h){heard=null;return;}
if(!HERE||E.pop||h.by!==me||heard===h.dl+ h.n||taking())return;
heard=h.dl+ h.n;
const answer={id:h.id};
try{
const got=await ssVoice.bytes('api/file?id='+ encodeURIComponent(h.dl)),wav=await ssVoice.wav16(got).catch(()=>null);
if(taking())return;
if(wav)answer.file=await ssVoice.upload(wav);
}catch(e){answer.again=true;}
send({heard:answer});
}
const can=()=>ssTabs.act('stickies',{want:true,page:me,docked:E.where==='reaper'||undefined}).catch(()=>{});
if(HERE&&!E.pop){can();setInterval(can,10000);}
noteB.addEventListener('click',()=>askOn(Math.max(0,S.cursorNow()),S.lane()));
S.X.noteMenu=(x,y,add)=>{const pos=S.snapT(S.timeAt(x)),i=S.trackAt(y);if(HERE&&ours())add('Note here',()=>askOn(pos,i));};
modeS.addEventListener('change',()=>{
for(const[k,h]of held)if(h.what==='open')held.delete(k);
hold('mode','',modeS.value);
if(!HERE&&mode()!=='hidden')for(const n of D?D.list:[])hold('open',n.id,mode()==='open');
if(HERE)send({mode:modeS.value},modeS);
});
let asked=null,shown=null;
function reaperAsks(){
const a=D&&D.ask;
if(!a||a.id===asked||a.key!==D.key||document.visibilityState!=='visible'||!(E.where==='reaper'?!E.pop:E.where==='local'&&a.web))return;
const late=Date.now()/ 1000- a.at>ASK_FOR;
if(a.play&&!late){
if(shown!==a.id){shown=a.id;ssTabs.go('project/arrange');}
if(!ours()||!find(a.play))return;
}
asked=a.id;
if(late)return;
send({asked:a.id});
if(a.play)playAsked(a);else ask(a.pos,a.oid,a.track);
}
function playAsked(a){
if(mode()==='hidden'){send({mode:'collapsed'});hold('mode','','collapsed');}
front=a.play;
if(!(list().find((n)=>n.id===a.play)||{}).open){send({fold:[a.play],open:true});hold('open',a.play,true);}
S.look(a.pos,tracks().findIndex((t)=>String(t[0])===a.oid));
draw();
const p=layer.querySelector('[data-id="'+ a.play+ '"] .vplay');
if(p)ssVoice.play(a.play,p);
}
document.addEventListener('visibilitychange',reaperAsks);
let raw=null;
function take(s){
const t=(s&&s.topics)||{};
if(t.stickies&&t.stickies!==raw){
const before=D&&D.mode;
raw=t.stickies;
D=Object.assign({},raw,{list:Array.isArray(raw.list)?raw.list:[]});
for(const[k,h]of held)if(inTopic(h.what,find(h.id))!==h.was||(!HERE&&D.mode!==before))held.delete(k);
ssVoice.rows();
ssVoice.tick();
}
if(t.stickies||t.daw)reaperAsks();
hear();
if(t.stickies||t.draw||t.daw)draw();
}
addEventListener('ss-state',(e)=>take(e.detail));
addEventListener('ss-tabs',()=>take({topics:ssTabs.topics}));
take({topics:ssTabs.topics});
})();
