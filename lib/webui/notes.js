'use strict';
(()=>{
const E=window.ssEnv||{where:'local',reaper:true};
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const here=E.where!=='remote';
let N=null,engine=null;
const computer=()=>((window.ssTabs&&ssTabs.topics.env)||{}).computer||'the studio’s computer';
const act=(o,el)=>(window.ssTabs?ssTabs.act('notes',o,el):Promise.reject(new Error('no tabs'))).catch(()=>{});
const header=document.querySelector('header');
const anchor=document.getElementById('ssmenu');
const hb=(text,title,cls,icon)=>{const b=mk('button',cls||'',text);if(icon)b.append(ssIcon(icon));b.type='button';b.title=title;b.setAttribute('aria-label',title);return b;};
const undoB=hb('','Undo your last change, for everyone (asks first)','ssnico ssundo','undo');
const redoB=hb('','Redo what you undid, for everyone (asks first)','ssnico ssredo','redo');
const leaveB=hb('Sync and exit','Leaving? Saves, gets everything you’ve done out to the others, says who has it, then lets you close the project or quit REAPER.','ssleaveb');
const bell=hb('','Notifications','ssnico ssbell','bell');
bell.setAttribute('aria-haspopup','true');
bell.setAttribute('aria-expanded','false');
const badge=mk('b','ssbellcount');
badge.hidden=true;
bell.append(badge);
for(const b of[undoB,redoB,leaveB])b.hidden=true;
if(header){if(anchor)anchor.before(undoB,redoB,bell);else header.append(undoB,redoB,leaveB,bell);}
if(window.ssShell){ssShell.fold(undoB,'Undo');ssShell.fold(redoB,'Redo');ssShell.fold(leaveB,'Sync and exit');}
const at=(b)=>(b.getClientRects().length||!anchor?b:anchor);
let asked=false,saidSeen=null;
undoB.addEventListener('click',()=>{asked=true;act({kind:'undo',answer:'undo'},at(undoB));});
redoB.addEventListener('click',()=>{asked=true;act({kind:'undo',answer:'redo'},at(redoB));});
function drawSaid(){
const s=N&&N.said;
if(!s||s.id===saidSeen)return;
saidSeen=s.id;
if(asked&&window.ssTip)ssTip.say(at(s.at==='redo'?redoB:undoB),String(s.text||''),true);
}
leaveB.addEventListener('click',()=>act({kind:'leave',answer:'start'},at(leaveB)));
const strip=mk('div','ssnotes');
strip.setAttribute('role','region');
strip.setAttribute('aria-label','Notifications');
strip.setAttribute('aria-live','polite');
strip.hidden=true;
const after=document.getElementById('sharebar')||header;
if(after)after.after(strip);else document.body.prepend(strip);
const list=mk('div','ssnotelist');
list.setAttribute('role','dialog');
list.setAttribute('aria-label','Notifications');
list.hidden=true;
const toast=mk('div','sstoast');
toast.setAttribute('role','status');
toast.hidden=true;
const box=mk('div','ssleavebox');
box.setAttribute('role','dialog');
box.setAttribute('aria-modal','true');
box.setAttribute('aria-label','Sync and exit');
box.hidden=true;
document.body.append(list,toast,box);
const over=(n)=>here&&typeof n.till==='number'&&n.till<=Date.now()/ 1000;
const asks=()=>(N&&Array.isArray(N.notes)?N.notes.filter((n)=>!over(n)):[]);
const NOW=['local','claim','ctl','try','join','mix'];
const answerable=(n)=>Array.isArray(n.buttons)&&n.buttons.length>0;
const canAnswer=(n)=>answerable(n)&&(here||n.kind==='try'||n.kind==='mix'||n.kind==='mixreminder');
function left(till){
const s=typeof till==='number'?Math.round(till- Date.now()/ 1000):0;
return s>0?' ('+ s+ ' s)':'';
}
let failed=null;
const FAILED='That didn’t go through (couldn’t reach StudioSync): try again.';
const keyOf=(o)=>(o.kind==='leave'?'leave':o.kind+ '\n'+ o.id);
function answer(o){
if(failed===keyOf(o))failed=null;
if(o.kind==='mixreminder'&&o.answer==='where'){
ssTabs.go('project/mixer');
requestAnimationFrame(()=>document.querySelector('.mixer .ssmix')?.scrollIntoView({block:'nearest'}));
}
const send=()=>o.kind==='mixreminder'?ssTabs.act('session',{mix:'reminder',id:o.id,answer:o.answer}):
o.kind==='mix'?ssTabs.act('session',{mix:'invite',id:o.id,answer:o.answer}):(here?ssTabs.act('notes',o):ssTabs.act('tryfx',o.answer==='allow'?{allow:o.id}:{refuse:o.id}));
(window.ssTabs?send():Promise.reject(new Error('no tabs'))).catch(()=>{failed=keyOf(o);draw(true);});
}
function press(n,b,btn){
const o={kind:n.kind,id:n.id,answer:b.a};
if(n.kind==='local')asked=true;
const go=()=>{btn.disabled=true;setTimeout(()=>{btn.disabled=false;},3000);answer(o);if(n.kind==='plugins'&&b.a==='show')ssTabs.go('plugins/project');};
if(!(n.ask&&b.a==='mine'))return go();
Object.assign(o,ssAsk.project());
ssAsk.confirm(n.ask,{yes:b.label||'Sync this copy'}).then((yes)=>{if(yes){o.sure=true;go();}});
}
function note(n){
const li=mk('li','ssnote ssnote-'+ n.kind);
li.dataset.kind=n.kind;
if(n.id!=null)li.dataset.id=n.id;
const p=mk('span','ssnotetext',String(n.text||''));
if(n.timed){const s=mk('span','ssleft',left(tillOf(keyOf(n))));s.dataset.k=keyOf(n);p.append(s);}
li.append(p);
if(n.more)li.append(mk('span','ssnotemore dim',String(n.more)));
if(answerable(n)){
if(canAnswer(n)){
const row=mk('span','ssnotebtns');
for(const b of n.buttons){
const btn=mk('button',n.danger&&b.a==='yes'?'danger':'',String(b.label||b.a));
btn.type='button';
btn.dataset.a=b.a;
if(b.tip)btn.title=String(b.tip);
if(b.off)btn.disabled=true;
btn.addEventListener('click',(e)=>{e.stopPropagation();press(n,b,btn);});
row.append(btn);
}
li.append(row);
}else li.append(mk('span','ssnotemore dim','Answer this in StudioSync on '+ computer()+ '.'));
}
if(failed===keyOf(n)){const w=mk('span','ssnotemore sswarn',FAILED);w.setAttribute('role','alert');li.append(w);}
return li;
}
const tillOf=(k)=>(asks().find((n)=>keyOf(n)===k)||{}).till;
const rowOf=(n)=>({n:Object.assign({},n,{till:undefined,timed:typeof n.till==='number'}),failed:failed===keyOf(n),where:canAnswer(n)?'':computer()});
const listUl=mk('ul','ssnotelistul');
list.append(mk('h3','','Notifications'),listUl);
function drawList(){
const items=asks().map(rowOf);
ssTabs.rows(listUl,items.length?items:[{none:1}],(r)=>(r.n?keyOf(r.n):'none'),(r)=>(r.n?note(r.n):mk('li','dim','Nothing needs you.')));
}
const pressing=()=>asks().find((n)=>NOW.includes(n.kind)&&canAnswer(n));
const stripUl=mk('ul','ssnotestrip');
strip.append(stripUl);
function drawStrip(){
const all=asks(),first=pressing();
const shown=first?[first]:all.filter((n)=>n.kind==='removed'||n.kind==='copied'||n.kind==='mixreminder').slice(0,1);
strip.hidden=!shown.length;
document.body.classList.toggle('ssnotesup',!strip.hidden);
ssTabs.rows(stripUl,shown.map(rowOf),(r)=>keyOf(r.n),(r)=>note(r.n));
}
function drawLeave(){
const j=N&&N.leave;
box.hidden=!j;
if(!j)return;
const parts=[['h3','','Sync and exit']];
if(!j.finished){
if(j.sync_off)parts.push(['p','sswarn','Live sync isn’t running in this tab, so what you changed since it stopped hasn’t gone out.'],['p','dim','Not safe to shut down yet: Start sync sends it.']);
else parts.push(['p','',String(j.words||'')+ '…'],['p','dim',(j.secs||0)+ ' s','secs']);
if(j.late)parts.push(['p','dim',String(j.late)]);
}else{
for(const l of Array.isArray(j.lines)?j.lines:[])parts.push(['p','',String(l)]);
if(j.shut)parts.push(['p','dim',String(j.shut)]);
}
parts.push(['btns',Array.isArray(j.buttons)?j.buttons.map(String):[],failed==='leave']);
if(failed==='leave')parts.push(['p','sswarn',FAILED]);
if(!here)parts.push(['p','dim','Answer this in StudioSync on '+ computer()+ '.']);
ssTabs.rows(box,parts,(x)=>x[3]||x[0]+ x[1]+ (x[0]==='btns'?'':x[2]),(x)=>{
if(x[0]!=='btns')return mk(x[0],x[1],x[2]);
const row=mk('p','ssnotebtns');
for(const label of x[1]){
const b=mk('button','',label);
b.type='button';
b.dataset.a=label;
b.disabled=!here;
b.addEventListener('click',()=>{b.disabled=true;setTimeout(()=>{b.disabled=false;},3000);answer({kind:'leave',answer:label});});
row.append(b);
}
return row;
});
}
let toastSeen=null,toastTimer=0,away=false;
function drawToast(){
const t=N&&N.toast;
if(!t||t.id===toastSeen)return;
toastSeen=t.id;
if(away&&!t.tell)return;
toast.textContent=(away?toast.textContent+ ' · ':'')+ String(t.text||'');
toast.hidden=false;
clearTimeout(toastTimer);
away=!!t.tell&&document.hidden;
if(!away){hideLater();return;}
if('Notification'in window&&window.isSecureContext&&Notification.permission==='granted'){try{new Notification('StudioSync',{body:String(t.text||''),tag:'ss-tell-'+ t.at});}catch(e){}}
}
function hideLater(){toastTimer=setTimeout(()=>{toast.hidden=true;},6000);}
document.addEventListener('visibilitychange',()=>{if(away&&!document.hidden){away=false;hideLater();}});
function count(){return asks().filter(answerable).length;}
let drawn='';
function draw(force){
const key=JSON.stringify([asks(),N&&N.leave,engine]);
if(force||key!==drawn){
drawn=key;
drawStrip();
if(!list.hidden)drawList();
drawLeave();
}
const c=count();
badge.hidden=!c;
ssTabs.text(badge,c>99?'99+':String(c));
bell.classList.toggle('sshas',c>0);
const project=!!engine&&!!(N&&N.undo);
undoB.hidden=redoB.hidden=leaveB.hidden=!(here&&project);
leaveB.disabled=!!(N&&N.leave);
drawToast();
drawSaid();
}
function openList(){
drawList();
ssShell.under(bell,list);
bell.setAttribute('aria-expanded','true');
}
function closeList(){list.hidden=true;bell.setAttribute('aria-expanded','false');}
bell.addEventListener('click',(e)=>{e.stopPropagation();if(list.hidden)openList();else closeList();});
addEventListener('click',(e)=>{if(!list.hidden&&!list.contains(e.target))closeList();});
addEventListener('keydown',(e)=>{if(e.key==='Escape')closeList();});
function take(s){
if(!s)return;
if('engine'in s)engine=!!s.engine;
const t=s.topics||{};
if('notes'in t){
N=t.notes&&typeof t.notes==='object'?t.notes:null;
}
draw();
}
addEventListener('ss-state',(e)=>take(e.detail));
addEventListener('ss-tabs',()=>{if(window.ssTabs)take({engine:ssTabs.engine(),topics:{notes:ssTabs.topics.notes}});});
setInterval(()=>{
const s=document.querySelectorAll('.ssleft');
for(const x of s)ssTabs.text(x,left(tillOf(x.dataset.k)));
if(s.length&&N.notes.some(over)){
draw();
if(document.body.dataset.win==='slim')ssShell.drawSlim();
}
},1000);
window.ssNotes={count,waiting:()=>asks().length,open:openList,close:closeList,get:()=>N,first:()=>pressing()||null};
})();
