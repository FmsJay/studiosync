'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const button=(text,cls)=>{const b=mk('button',cls,text);b.type='button';return b;};
const nameOf=(u)=>(window.ssProfiles?ssProfiles.name(u):u);
const ONPC=!window.ssEnv||window.ssEnv.where!=='remote';
const say=(t,bad)=>{said.textContent=t;said.classList.toggle('bad',!!bad);};
const act=(o,el)=>ssTabs.act('session',{rooms:o},el).catch(()=>{if(!el)say('Couldn’t reach Live sync.',true);});
const page=mk('section','sspage play prooms');
page.setAttribute('aria-label','Rooms');
const inv=mk('ul','pwho pinvites'),top=mk('div','prow'),form=mk('form'),list=mk('ul','pwho'),arch=mk('details'),side=mk('div'),ask=mk('div','pask'),said=mk('p','pnote psaid');
said.setAttribute('role','status');
const newB=button('New room'),seeB=button('Ask everyone here');
newB.title='A copy of the room you’re in, to try things in. You’re in control of it.';
seeB.title='Asks everyone with this project open to come and see the room you’re in.';
top.append(newB,seeB);
const nameIn=mk('input'),makeB=button('Create'),cancelB=button('Cancel');
nameIn.maxLength=30;
nameIn.placeholder='a name (e.g. chorus ideas)';
nameIn.setAttribute('aria-label','Room name');
makeB.type='submit';
form.append(nameIn,makeB,cancelB);
form.hidden=true;
ask.hidden=true;
arch.append(mk('summary','','Archived rooms'));
arch.hidden=true;
const how=ssCardHead(mk('h2','','Rooms'),['A room is a copy of the project to try things in, in its own tab in REAPER. The recordings are shared, not copied.',
'When something works, send it to the room it came from: the items you select, or everything that changed. History there can undo it.']);
page.append(inv,how.head,how.what,ask,list,arch,top,form,side,said);
newB.addEventListener('click',()=>{form.hidden=false;nameIn.value='';nameIn.focus();});
cancelB.addEventListener('click',()=>{form.hidden=true;});
form.addEventListener('submit',(e)=>{
e.preventDefault();
const n=nameIn.value.trim();
if(!n)return;
form.hidden=true;
act({create:n});
});
seeB.addEventListener('click',()=>act({comesee:true},seeB));
let asking=null;
const nChanges=(n)=>n+ (n===1?' change':' changes');
function confirmIt(q,yes,o,of,again){
asking=of?{of,was:of(last),again,n:last&&last.said?last.said.n:0}:null;
ask.replaceChildren(mk('span','',q));
const bad=o.adopt||o.archive;
const y=button(yes,bad?'danger':'pgo'),n=button('Cancel');
y.addEventListener('click',()=>{ask.hidden=true;act(o);});
n.addEventListener('click',()=>{ask.hidden=true;asking=null;});
ask.append(n,y);
ask.hidden=false;
if(!/^(INPUT|SELECT|TEXTAREA)$/.test(document.activeElement.tagName))n.focus();
}
const gone=new Set();
const here=document.getElementById('here'),hereInv=mk('ul','pwho pinvites');
if(here)here.querySelector('h2').after(hereInv);
function invites(r){
const rows=((r&&r.invites)||[]).filter((v)=>!gone.has(v.from+ '|'+ v.time));
for(const ul of[inv,hereInv]){
ul.replaceChildren(...rows.map((v)=>{
const li=mk('li','pinvite',nameOf(v.from)+ ' asks you to come and see ‘'+ v.room+ '’ ');
const go=button('Open','pgo'),no=button('Not now');
go.addEventListener('click',()=>{gone.add(v.from+ '|'+ v.time);act({go:v.room});draw(true);});
no.addEventListener('click',()=>{gone.add(v.from+ '|'+ v.time);draw(true);});
const pair=mk('span','btnpair');
pair.append(go,no);
li.append(pair);
return li;
}));
}
}
let last=null;
function askSend(r){
if(!r.sel){say('Select the items to send first (they go to ‘'+ r.parent+ '’ as they are here).',true);return;}
confirmIt('Send the '+ (r.sel===1?'selected item':r.sel+ ' selected items')+ ' to ‘'+ r.parent+ '’, as '+ (r.sel===1?'it is':'they are')+ ' here? (Any of their tracks ‘'+ r.parent+ '’ doesn’t have yet go too.)','Send',{send:r.sel_id},
(x)=>x.sel_id,askSend);
}
function askBring(r){
const m=r.merge,changes=ONPC&&m?m.changes||[]:[];
if(!m||!m.bring||!r.may_bring)return;
const picked=changes.filter((c)=>!untick.has(c.id)).map((c)=>c.id);
if(changes.length&&!picked.length){say('Tick what to send first.',true);return;}
const all=picked.length===changes.length;
confirmIt('Send '+ nChanges(all?m.bring:picked.length)+ ' to ‘'+ r.parent+ '’?','Send',Object.assign({bring:true,plan:m.id},all?{}:{pick:picked}),
(x)=>x.merge&&x.merge.id,askBring);
}
function waiting(r){
const down=ssTabs.engine()===false,li=mk('li','state '+ (down?'offline':r&&r.error?'error':'loading'));
li.append(mk('p','',down?'Live sync isn’t running for this project, so there are no rooms to show. Health says why.'
:r&&r.error?'Couldn’t read the rooms: '+ r.error:'Asking Live sync for this project’s rooms…'));
if(!down&&!(r&&r.error))li.append(mk('p','later','Still nothing after 10 s? Live sync may not be running for this project.'));
const b=button(r&&r.error&&!down?'Try again':'Open Health');
b.addEventListener('click',()=>(b.textContent==='Try again'?act({want:true},b):ssTabs.go('health/checks')));
li.append(b);
return li;
}
const untick=new Set();
function draw(force){
const r=ssTabs.topics.rooms;
if(r===last&&!force)return;
last=r;
invites(r);
if(!r||!r.rooms){list.replaceChildren(waiting(r));return;}
list.replaceChildren(...r.rooms.map((x)=>{
const li=mk('li',x.here?'me':'');
li.append(mk('span','name',x.name),mk('span','dim',' '+ [x.here&&'you’re here',x.came].filter(Boolean).join(' · ')));
const ppl=mk('div','armed',x.people.length?x.people.map((p)=>nameOf(p.user)+ (p.me?' (you)':'')+ (p.here?'':' (has it open)')).join(', '):'nobody');
li.append(ppl);
if(!x.here){
const go=button('Open','pgo');
go.title='Opens ‘'+ x.name+ '’ in its own tab in REAPER.';
go.addEventListener('click',()=>act({go:x.name},go));
li.append(go);
}
if(!x.main&&!x.here){
const ab=button('Archive');
ab.disabled=x.people.length>0;
ab.title=x.people.length?'Someone has it open: it can be archived once they close it.':'Takes this room off the list for everyone. Nothing is deleted.';
ab.addEventListener('click',()=>confirmIt('Take ‘'+ x.name+ '’ off the list for everyone? Nothing is deleted: it can be brought back here.','Archive for everyone',{archive:x.name}));
li.append(' ',ab);
}
return li;
}));
arch.hidden=!(r.archived||[]).length;
arch.querySelector('summary').textContent='Archived rooms ('+ (r.archived||[]).length+ ')';
const al=mk('ul','pwho');
for(const a of r.archived||[]){
const li=mk('li','',a.name+ ' ');
li.append(mk('span','dim','(archived by '+ nameOf(a.by)+ ') '));
const bb=button('Bring back');
bb.addEventListener('click',()=>confirmIt('Bring room ‘'+ a.name+ '’ back for everyone?','Bring back',{unarchive:a.name}));
li.append(bb);
al.append(li);
}
const old=arch.querySelector('ul');
if(old)old.replaceWith(al);else arch.append(al);
side.replaceChildren();
if(r.parent){
const p=r.parent;
side.append(mk('h2','','Send to '+ p));
const row=mk('div','prow');
const n=typeof r.sel==='number'?r.sel:null;
const send=button('Send selected'+ (n!=null?' ('+ n+ ')':'')+ ' to '+ p),look=button('Compare with '+ p);
send.title='The items selected in REAPER go to ‘'+ p+ '’ as they are here. History there can undo it.';
look.title='Lists what changed here since this room was made. What ‘'+ p+ '’ changed too stays as it is there.';
send.addEventListener('click',()=>askSend(r));
look.addEventListener('click',()=>{untick.clear();act({look:true},look);});
row.append(send,look);
if(r.fork){
const ad=button('Replace '+ p+ ' with this…');
ad.title='Makes ‘'+ p+ '’ exactly like this room. ‘'+ p+ '’ as it is now is kept first, in a room of its own. Needs ‘'+ p+ '’ open here, and you in control of it.';
ad.addEventListener('click',()=>confirmIt('Make ‘'+ p+ '’ exactly like this room, for everyone? ‘'+ p+ '’ as it is now is kept first, in a room of its own.','Replace '+ p+ ' for everyone',{adopt:true}));
row.append(ad);
}
side.append(row);
const m=r.merge;
if(m){
const ul=mk('ul','pwho');
for(const t of m.tracks||[])ul.append(mk('li','',t.name+ ': '+ t.fork+ ' changed here, '+ t.theirs+ ' in ‘'+ p+ '’ since, '+ t.both+ ' in both'));
side.append(mk('p','pnote',nChanges(m.bring)+ ' to send to ‘'+ p+ '’'+ (ONPC&&(m.changes||[]).length?' (untick what stays here)':'')+ (m.clash?'; '+ m.clash+ ' also changed there since (it keeps its own)':'')+ '.'),ul);
const ticks=mk('ul','pwho pticks');
const changes=ONPC?(m.changes||[]):[];
for(const c of changes){
const li=mk('li'),l=mk('label'),box=mk('input');
box.type='checkbox';box.checked=!untick.has(c.id);box.value=c.id;
box.addEventListener('change',()=>{if(box.checked)untick.delete(c.id);else untick.add(c.id);});
l.append(box,document.createTextNode(' '+ c.words));
li.append(l);
ticks.append(li);
}
if(changes.length)side.append(ticks);
if(changes.length&&m.bring>changes.length)side.append(mk('p','dim pnote','Only the first '+ changes.length+ ' are listed: untick one and the rest stay here too.'));
const bring=button((changes.length?'Send the ticked changes to ':'Send the changes to ')+ p,'pgo');
bring.disabled=!r.may_bring||!m.bring;
bring.title=r.may_bring?'Everyone there gets them. History there can undo it.':nameOf(r.parent_driver||'?')+ ' is in control of ‘'+ p+ '’: they send it, or you take control there.';
bring.addEventListener('click',()=>askBring(r));
side.append(bring);
if(!r.may_bring)side.append(mk('span','dim',' '+ nameOf(r.parent_driver||'?')+ ' is in control of ‘'+ p+ '’: they send it, or you take control there.'));
}
}
say(r.said?r.said.text:'',r.said&&r.said.bad);
if(asking&&asking.of(r)!==asking.was){
const a=asking,open=!ask.hidden;
ask.hidden=true;asking=null;
if(open||(r.said&&r.said.stale&&r.said.n!==a.n))a.again(r);
}
}
let shown=false;
const want=()=>{if(shown&&!document.hidden)act({want:true});};
setInterval(want,10000);
document.addEventListener('visibilitychange',want);
ssTabs.sub('session','rooms',null,page,(on)=>{shown=on;if(on){want();draw(true);}});
addEventListener('ss-state',()=>draw());
addEventListener('ss-tabs',()=>draw(true));
draw(true);
})();
