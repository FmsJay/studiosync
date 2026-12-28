'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const btn=(text,cls,on)=>{const b=mk('button',cls||'',text);b.type='button';b.addEventListener('click',on);return b;};
const tip=(el,does)=>{if(window.ssTip)ssTip(el,{does});return el;};
const iconBtn=(cls,icon,on)=>{const b=btn(null,cls,on);b.append(ssIcon(icon));return b;};
const act=(x,studio=seen&&seen.studio)=>ssTabs.act('home',{setlist:{...x,studio}},null,x.go?8000:0).then(()=>true,()=>{fail='Couldn’t reach StudioSync on this computer. Is REAPER open here?';busy=null;draw();return false;});
let shown=false,songs=[],seen=null,busy=null,fail='',timer=0,busyTimer=0;
const want=()=>{if(!document.hidden)ssTabs.act('home',{setlist:{want:true}}).catch(()=>{});};
const page=mk('section','sspage setlist');
page.setAttribute('aria-labelledby','setlist-h');
const h2=mk('h2','','Setlist');
h2.id='setlist-h';
const now=mk('div','slnow'),nowName=mk('div','slname'),nowSub=mk('div','slsub');
now.append(mk('div','dim','Open now'),nowName,nowSub);
const goBtn=(cls,word,on)=>{
const b=btn(null,cls,()=>{const s=b.dataset.song;if(s)(on||open)(s);});
b.append(mk('span','slword',word),mk('span','slto'),mk('span','slsub'));
return b;
};
const prevB=goBtn('slprev','Previous'),nextB=goBtn('slnext primary','Next');
const gos=mk('div','slgos');
gos.append(prevB,nextB);
for(const b of[prevB,nextB])tip(b,'Opens it here, and on the computers that follow this one');
const stageB=tip(btn(null,'slstageon',()=>stageOn()),'This song and what’s next over the whole screen, dark. Space, the arrows or a foot pedal change the song');
stageB.append(ssIcon('fullscreen'),'Stage view');
const said=mk('p','pnote psaid');
said.setAttribute('role','status');
const stateBox=mk('div','slstate');
const stateEl=(kind,text,later,label,onClick)=>{
const d=mk('div','state '+ kind);
d.setAttribute('role',kind==='loading'?'status':'alert');
d.append(mk('p','',text));
if(later)d.append(mk('p','later',later));
if(label){const b=mk('button','',label);b.type='button';b.addEventListener('click',onClick);d.append(b);}
return d;
};
const ol=mk('ol','sllist');
const addSel=mk('select');
addSel.setAttribute('aria-label','Song to add');
const addB=btn('Add','pgo',()=>{if(addSel.value){addB.setAttribute('aria-busy','true');act({add:addSel.value}).then(()=>addB.removeAttribute('aria-busy'));}});
const addRow=mk('div','prow sladd');
addRow.append(mk('span','dim','Add a song'),addSel,addB);
const left=mk('div','slleft'),right=mk('div','slright');
left.append(now,gos);
right.append(said,stateBox,ol,addRow);
const head=mk('div','slhead');
head.append(h2,stageB);
page.append(head,left,right);
const about=(e)=>[e.key,e.bpm?e.bpm+ ' BPM':''].filter(Boolean).join(' · ');
function open(song){
busy=song;fail='';
clearTimeout(busyTimer);
busyTimer=setTimeout(()=>{if(busy===song)fail=song+ ' hasn’t opened yet. Is REAPER on this computer busy, or recording?';busy=null;draw();},8000);
act({go:song,from:(seen&&seen.cur)||''});
draw();
}
function move(song,before){
const i=songs.findIndex((e)=>e.song===song);
if(i<0||before===song||before===(songs[i+ 1]?songs[i+ 1].song:null))return;
const[e]=songs.splice(i,1),j=songs.findIndex((x)=>x.song===before);
songs.splice(j<0?songs.length:j,0,e);
act(before?{move:song,before}:{move:song});
draw();
}
const rows=new Map();
const rowKey=(studio,song)=>JSON.stringify([studio,song]);
function row(studio,song){
const li=mk('li'),num=mk('span','slnum'),name=mk('span','slsong',song),bpm=mk('span','slbpm'),away=mk('span','slaway');
const grip=mk('span','slgrip');
tip(grip,'Drag to move it');
grip.setAttribute('aria-hidden','true');
const up=iconBtn('slb slup','chevron',()=>{const i=at();if(i>0)move(song,songs[i- 1].song);refocus(up,down);});
const down=iconBtn('slb','chevron',()=>{const i=at();if(i<songs.length- 1)move(song,songs[i+ 2]?songs[i+ 2].song:null);refocus(down,up);});
const del=iconBtn('slb cdel','close',()=>{del.setAttribute('aria-busy','true');act({remove:song},studio).then(()=>del.removeAttribute('aria-busy'));});
up.setAttribute('aria-label','Move '+ song+ ' up');
down.setAttribute('aria-label','Move '+ song+ ' down');
del.setAttribute('aria-label','Remove '+ song+ ' from the setlist');
tip(up,'One place up the list');
tip(down,'One place down the list');
tip(del,'Takes it off the list: the project stays, and you can add it again');
const box=(k,max,hint)=>{
const i=mk('input','sl'+ k);
i.maxLength=max;
i.placeholder=hint;
i.autocomplete='off';
i.setAttribute('aria-label',hint+ ' for '+ song);
let t=0,last=null;
const send=(v)=>{clearTimeout(t);if(v!==last){last=v;act({set:{song,[k]:v}},studio).then((ok)=>{if(!ok)last=null;});}};
const typed=()=>(i.sent=i.value.replace(/\s+/g,' ').trim());
i.addEventListener('input',()=>{const v=typed();last=null;clearTimeout(t);t=setTimeout(()=>send(v),800);});
i.addEventListener('change',()=>send(typed()));
i.addEventListener('keydown',(e)=>{if(e.key==='Enter')i.blur();});
return i;
};
const key=box('key',12,'Key'),note=box('note',120,'Note');
const at=()=>songs.findIndex((e)=>e.song===song);
const refocus=(b,other)=>(b.disabled?other:b).focus();
const top=mk('div','sltop'),sub=mk('div','slfields');
away.className='chip warn slaway';
tip(away,'It opens once the project has come to this computer');
top.append(grip,num,name,bpm,up,down,del);
sub.append(key,note,away);
li.append(top,sub);
drag(grip,li,studio,song);
const fill=(i,v)=>{
if(i.sent!=null&&i.sent!==v&&document.activeElement!==i&&i.was===v)return;
if(i.sent===v||i.was!==v)i.sent=null;
i.was=v;
if(document.activeElement!==i&&i.value!==v)i.value=v;
};
return{li,set(e,i,cur){
ssTabs.text(num,i+ 1);
ssTabs.text(bpm,e.bpm?e.bpm+ ' BPM':'');
ssTabs.text(away,e.here?'':'Not on this computer yet');
up.disabled=i===0;
down.disabled=i===songs.length- 1;
li.classList.toggle('slcur',e.song===cur);
if(e.song===cur)li.setAttribute('aria-current','true');else li.removeAttribute('aria-current');
fill(key,e.key||'');
fill(note,e.note||'');
}};
}
function drag(grip,li,studio,song){
let to;
const clear=()=>{for(const r of rows.values())r.li.classList.remove('sldrop','sldropend','sldrag');};
grip.addEventListener('pointerdown',(e)=>{if(e.button)return;e.preventDefault();grip.setPointerCapture(e.pointerId);to=song;li.classList.add('sldrag');});
grip.addEventListener('pointermove',(e)=>{
if(to===undefined||studio!==seen.studio)return;
const next=songs.find((x)=>{const r=rows.get(rowKey(studio,x.song)).li.getBoundingClientRect();return e.clientY<r.top+ r.height/ 2;});
to=next?next.song:null;
clear();
li.classList.add('sldrag');
if(next)rows.get(rowKey(studio,to)).li.classList.add('sldrop');else ol.lastElementChild.classList.add('sldropend');
});
const end=(drop)=>()=>{if(to===undefined)return;const t=to;to=undefined;clear();if(drop&&studio===seen.studio){move(song,t);}};
grip.addEventListener('pointerup',end(true));
grip.addEventListener('pointercancel',end(false));
}
const stage=mk('dialog','slstage'),sIn=mk('div','slstagein');
stage.setAttribute('aria-label','Stage view');
const sPlace=mk('span','slsplace'),sName=mk('h2','slsname'),sAbout=mk('p','slsabout'),sNote=mk('p','slsnote'),sSaid=mk('p','slssaid');
const sOff=iconBtn('slsoff','close',()=>stage.close());
sOff.setAttribute('aria-label','Leave Stage view');
sSaid.setAttribute('role','status');
let stepped=-1e9,asked=null,askTimer=0;
const step=(song)=>{
const t=performance.now(),tr=(ssTabs.topics.env||{}).transport||{};
if(busy||t- stepped<1000)return;
const again=asked&&asked.song===song;
if(tr.playing&&!tr.recording&&!(again&&t- asked.at>=300)){
if(again)return;
asked={song,at:t};
clearTimeout(askTimer);
askTimer=setTimeout(()=>{asked=null;draw();},2000);
return draw();
}
stepped=t;asked=null;
open(song);
};
const sPrev=goBtn('slsprev','Back',step),sNext=goBtn('slsnext','Next',step);
sPrev.addEventListener('mousedown',(e)=>e.preventDefault());
const sTop=mk('div','slstop'),sNow=mk('div','slsnow'),sGos=mk('div','slsgos');
sNow.setAttribute('aria-live','polite');
sTop.append(sPlace,sOff);
sNow.append(sName,sAbout,sNote);
sGos.append(sPrev,sNext);
sIn.append(sTop,sNow,sSaid,sGos);
stage.append(sIn);
document.body.append(stage);
let lock=null;
async function awake(on){
try{
if(on&&(!lock||lock.released)&&navigator.wakeLock){lock=await navigator.wakeLock.request('screen');if(!stage.open)awake(false);}
else if(!on&&lock){const l=lock;lock=null;await l.release();}
}catch(e){lock=null;}
}
function stageOn(){
stage.showModal();
sNext.focus();
draw();
awake(true);
if(sIn.requestFullscreen)sIn.requestFullscreen().catch(()=>{});
}
stage.addEventListener('close',()=>{
awake(false);
const back=()=>stageB.focus();
if(document.fullscreenElement===sIn)document.exitFullscreen().then(back,back);else back();
});
sIn.addEventListener('fullscreenchange',()=>{if(document.fullscreenElement!==sIn&&stage.open)stage.close();fit();});
const KEYS={ArrowRight:sNext,PageDown:sNext,' ':sNext,ArrowLeft:sPrev,PageUp:sPrev};
const mine=(e)=>stage.open&&(stage.contains(e.target)||e.target===document.body)&&!e.ctrlKey&&!e.altKey&&!e.metaKey&&!e.isComposing;
addEventListener('keydown',(e)=>{
if(!mine(e))return;
const b=KEYS[e.key];
if(b||e.key==='Escape'||(e.key==='Enter'&&e.repeat)){e.preventDefault();e.stopPropagation();}
if(e.repeat)return;
if(b)b.click();else if(e.key==='Escape')stage.close();
},true);
addEventListener('keyup',(e)=>{if(e.key===' '&&mine(e))e.preventDefault();},true);
let fitted=null;
function fit(){
if(!stage.open)return;
fitted=sIn.textContent;
const over=()=>sNow.scrollHeight>sNow.clientHeight+ 1||sName.scrollWidth>sName.clientWidth+ 1;
let px=Math.round(Math.min(innerHeight*0.34,innerWidth*0.2));
sName.style.overflowWrap='normal';
for(sName.style.fontSize=px+ 'px';px>32&&over();sName.style.fontSize=px+ 'px')px=Math.max(32,Math.floor(px*0.92));
sName.style.overflowWrap='';
}
addEventListener('resize',fit);
let linked=true;
addEventListener('ss-link',(e)=>{linked=e.detail;if(linked&&shown)want();draw();});
function drawStage(m,cur,i){
const e=songs[i]||{};
ssTabs.text(sPlace,i<0?(cur?'Not in the setlist':''):'Song '+ (i+ 1)+ ' of '+ songs.length);
ssTabs.text(sName,cur||'No song open');
ssTabs.text(sAbout,about(e));
ssTabs.text(sNote,e.note||'');
ssTabs.text(sSaid,busy?'':!linked||ssTabs.engine()===false?'No connection to REAPER. The list stays here.':asked?'Playing: press again for '+ asked.song:fail||(m&&m.said)||'');
if(sIn.textContent!==fitted)fit();
}
function go(b,song){
const e=songs.find((x)=>x.song===song),off=!song||!!busy;
b.dataset.song=song||'';
if(b===sPrev||b===sNext)b.setAttribute('aria-disabled',String(off));else b.disabled=off;
ssTabs.text(b.children[1],busy&&busy===song?'Opening '+ song+ '…':song||'—');
ssTabs.text(b.children[2],e?about(e):'');
}
function draw(){
if(!shown)return;
const m=ssTabs.topics.setlist;
if(m&&m!==seen){
if(seen&&m.studio!==seen.studio)busy=null;
seen=m;
songs=m.songs.slice();
if(busy&&(m.cur===busy||m.said))busy=null;
}
const cur=m&&m.cur,i=songs.findIndex((e)=>e.song===cur);
ssTabs.text(h2,'Setlist'+ (songs.length?' · '+ songs.length+ (songs.length===1?' song':' songs'):''));
now.hidden=!cur;
ssTabs.text(nowName,cur||'');
ssTabs.text(nowSub,i<0?'Not in the setlist':['Song '+ (i+ 1)+ ' of '+ songs.length,about(songs[i]),songs[i].note].filter(Boolean).join(' · '));
gos.hidden=!songs.length;
stageB.hidden=!songs.length;
for(const b of[prevB,sPrev])go(b,i>0?songs[i- 1].song:null);
for(const b of[nextB,sNext])go(b,songs[i+ 1]?songs[i+ 1].song:null);
if(stage.open)drawStage(m,cur,i);
ssTabs.text(said,fail||(m&&m.said)||'');
said.classList.toggle('bad',!!fail);
const k=!m?(ssTabs.engine()===false?'off':'wait'):songs.length?'':(m.more||[]).length?'empty':'noproj';
if(stateBox.dataset.k!==k){
stateBox.dataset.k=k;
stateBox.replaceChildren(...(!k?[]:[k==='off'?stateEl('offline','Live sync isn’t running on this computer, so there’s no setlist to show.',null,'Check Health',()=>ssTabs.go('health/checks'))
:k==='wait'?stateEl('loading','Asking StudioSync for the setlist…','Still waiting. Is REAPER open on this computer, with StudioSync running? Health shows what’s wrong.','Open Health',()=>ssTabs.go('health/checks'))
:k==='empty'?stateEl('empty','No songs yet. Everyone in the studio sees the same list: add the first one.')
:stateEl('empty','This studio has no projects yet. Share one from Home, then add it here.',null,'Go to Home',()=>ssTabs.go('studio/overview'))]));
}
addB.classList.toggle('primary',!songs.length);
const studio=m&&m.studio;
for(const[s,r]of rows)if(!songs.some((e)=>rowKey(studio,e.song)===s)){r.li.remove();rows.delete(s);}
songs.forEach((e,n)=>{
const key=rowKey(studio,e.song);
if(!rows.has(key))rows.set(key,row(studio,e.song));
const r=rows.get(key);
if(ol.children[n]!==r.li)ol.insertBefore(r.li,ol.children[n]||null);
r.set(e,n,cur);
});
const more=(m&&m.more)||[],had=addSel.value;
if(addSel.options.length!==more.length||more.some((s,n)=>addSel.options[n].value!==s)){
addSel.replaceChildren(...more.map((s)=>{const o=mk('option','',s);o.value=s;return o;}));
if(more.includes(had))addSel.value=had;
}
addRow.hidden=!more.length;
}
ssTabs.sub('studio','setlist','Setlist',page,(on)=>{
shown=on;
clearInterval(timer);
if(on){fail='';want();timer=setInterval(want,10000);draw();}else if(stage.open)stage.close();
});
let front;
addEventListener('ss-state',(e)=>{
if(!shown)return;
const p=(ssTabs.topics.presence||{}).showing;
if(p!==front){front=p;want();}
if(e.detail&&e.detail.topics&&e.detail.topics.setlist)fail='';
draw();
});
addEventListener('ss-tabs',draw);
document.addEventListener('visibilitychange',()=>{if(shown)want();if(stage.open&&!document.hidden)awake(true);});
})();
