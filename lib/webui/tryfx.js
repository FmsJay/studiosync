'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const btn=(text,fn,cls)=>{const b=mk('button',cls||'',text);b.type='button';b.addEventListener('click',()=>fn(b));return b;};
const act=(o,el)=>ssTabs.act('tryfx',o,el).catch(()=>{});
const nameOf=(u)=>(window.ssProfiles?ssProfiles.name(u):u),namesOf=(us)=>[...new Set(us.map(nameOf))];
const page=mk('section','tryfx');
page.setAttribute('aria-labelledby','tryfx-h');
const ownH=mk('h2','','Your plug-ins'),own=mk('ul','tflist');
const triesH=mk('h2','','On your tracks'),tries=mk('div','tftries'),ended=mk('ul','tflist dim');
const h=mk('h2','','Try a collaborator’s plug-in');
h.id='tryfx-h';
const intro=mk('p','dim tfnote','Plug-ins collaborators here have and you don’t. Pick one and it runs on their computer, live on your selected track, once they say yes; Add to track puts it in the project for real. Only audio, MIDI and its settings travel.');
const search=mk('input','tfsearch');
search.type='search';search.placeholder='Part of its name';search.setAttribute('aria-label','Search collaborators’ plug-ins');search.maxLength=80;
const selnote=mk('p','dim tfnote'),found=mk('ul','tflist');
tries.setAttribute('aria-live','polite');own.setAttribute('aria-live','polite');
page.append(ownH,own,triesH,tries,ended,h,intro,ssGetTs('Trying a collaborator’s plug-in needs'),search,selnote,found);
const remote=(window.ssEnv||{}).where==='remote';
const awayNote=mk('p','dim tfnote tfaway');
if(remote){h.hidden=intro.hidden=search.hidden=selnote.hidden=found.hidden=true;page.append(awayNote);}
const yesNo=(...b)=>{const s=mk('span','btnpair');s.append(...b);return s;};
const toast=mk('div','tftoast');
toast.setAttribute('role','status');toast.setAttribute('aria-live','polite');toast.hidden=true;
document.body.append(toast);
const answered={},woke={};
let toastWas;
function drawToast(){
const asks=((ssTabs.topics.tryask||{}).asks||[]).filter((a)=>!answered[a.token]);
const k=JSON.stringify(asks);
if(k===toastWas)return;
toastWas=k;
toast.hidden=!asks.length;
const E=window.ssEnv||{};
if(asks.some((a)=>!woke[a.token])&&E.where==='reaper'&&document.body.dataset.win&&window.ssShell&&E.send){ssShell.setWin('');E.send('win:full');}
for(const a of asks)woke[a.token]=true;
toast.replaceChildren(...asks.map((a)=>{
const row=mk('div','tfask');
const say=(o)=>{
answered[a.token]=true;
ssTabs.act('tryfx',o).catch(()=>{delete answered[a.token];toastWas='';drawToast();});
drawToast();
};
row.append(mk('span','',nameOf(a.user)+ ' asks to try your '+ a.key+ ' on this computer (your licence; only audio, MIDI and its settings travel)'),
yesNo(btn('Allow',()=>say({allow:a.token}),'tfyes'),btn('Deny',()=>say({refuse:a.token}))));
return row;
}));
}
let shown=false,qt=0;
const want=()=>{if(shown&&!document.hidden)act({want:true});};
setInterval(want,10000);
document.addEventListener('visibilitychange',want);
search.addEventListener('input',()=>{clearTimeout(qt);qt=setTimeout(()=>act({q:search.value},search),300);});
ssTabs.add('tryfx','Try',page,(on)=>{shown=on;if(on){act({want:true,q:search.value});tryWas=[];draw();}});
const pend={};
function send(id,p,v){
const k=id+ ':'+ p;
const o=pend[k]||(pend[k]={t:0});
o.v=v;
if(o.t)return;
act({set:{id,p,v}});
o.t=setTimeout(()=>{o.t=0;if(o.v!==v)act({set:{id,p,v:o.v}});},80);
}
const knobs={};
function drawKnobs(t,box){
let k=knobs[t.id];
if(!k||!box.contains(k.el)){
k=knobs[t.id]={el:mk('div','tfknobs'),rows:{},filter:mk('input','tffilter'),nav:mk('div','tfnav'),qt:0};
k.filter.type='search';k.filter.placeholder='Filter its knobs';k.filter.setAttribute('aria-label','Filter knobs');
k.filter.addEventListener('input',()=>{
for(const r of Object.values(k.rows))r.row.hidden=!r.name.toLowerCase().includes(k.filter.value.toLowerCase());
clearTimeout(k.qt);k.qt=setTimeout(()=>act({knobs:{id:t.id,q:k.filter.value}},k.filter),300);
});
k.prev=btn('Earlier knobs',(b)=>act({knobs:{id:t.id,page:(k.page||0)- 1}},b));
k.next=btn('Later knobs',(b)=>act({knobs:{id:t.id,page:(k.page||0)+ 1}},b));
k.where=mk('span','dim');
k.where.setAttribute('aria-live','polite');
k.nav.append(k.prev,k.where,k.next);
box.append(k.filter,k.nav,k.el);
}
const pages=t.pages||1,page=t.page||0,shown=(t.params||[]).length;
k.page=page;
k.nav.hidden=pages<2&&!t.kq;
k.prev.hidden=k.next.hidden=!!t.kq;
k.prev.disabled=page<1;k.next.disabled=page>=pages- 1;
k.where.textContent=t.kq?(t.matched||0)+ ' match'+ (t.matched===1?'':'es')+ (t.matched>shown?', the first '+ shown+ ' shown':'')
:' Knobs '+ (shown?page*256+ 1:0)+ '–'+ (page*256+ shown)+ ' of '+ (t.total||shown)+ ' ';
const seen={};
let added=false;
for(const prm of t.params||[]){
seen[prm.i]=true;
let r=k.rows[prm.i];
if(!r){
added=true;
const row=mk('label','tfknob'),name=mk('span','tfkname',prm.n||('#'+ prm.i)),range=mk('input'),text=mk('span','tfkval');
range.type='range';range.min='0';range.max='1';range.step='0.001';
range.addEventListener('input',()=>send(t.id,prm.i,Number(range.value)));
row.append(name,range,text);
k.el.append(row);
r=k.rows[prm.i]={row,range,text,name:prm.n||''};
r.row.hidden=!r.name.toLowerCase().includes(k.filter.value.toLowerCase());
}
if(document.activeElement!==r.range)r.range.value=String(prm.v);
r.text.textContent=prm.s;
}
for(const i of Object.keys(k.rows))if(!seen[i]&&document.activeElement!==k.rows[i].range){k.rows[i].row.remove();delete k.rows[i];}
if(added)for(const prm of t.params||[])k.el.append(k.rows[prm.i].row);
}
const boxes={};
let tryWas=[];
function draw(){
const m=ssTabs.topics.tryfx;
if(!shown)return;
if(m&&m===tryWas[0]&&ssTabs.topics.env===tryWas[1])return;
tryWas=[m,ssTabs.topics.env];
awayNote.textContent='Trying a plug-in, Add to track, Print and Stop are done in REAPER on '+ ((ssTabs.topics.env&&ssTabs.topics.env.computer)||'the computer serving this page')+
'. Its knobs work from here.';
if(!m){ssTabs.asking(found,'your collaborators’ plug-ins');return;}
if(m.error){found.replaceChildren(mk('li','dim','Couldn’t read the plug-ins here: '+ m.error));return;}
if(!m.live){found.replaceChildren(mk('li','dim','This needs StudioSync’s extension with live hops (Extensions > ReaPack > Synchronize packages).'));return;}
selnote.textContent=m.sel?'It goes at the end of the selected track: '+ m.sel+ '.':'Select a track in REAPER first (an instrument’s MIDI, or the audio to put through it).';
found.replaceChildren();
if(!(m.people||[]).length)found.append(mk('li','dim','No collaborator is on the link now (Live sync on their computer too?).'));
else if(!m.q)found.append(mk('li','dim','Type part of a name: '+ namesOf(m.people).join(', ')+ (namesOf(m.people).length===1?' is':' are')+ ' here.'));
else if(!(m.matches||[]).length)found.append(mk('li','dim','Nothing matches that you don’t have already.'));
for(const f of m.matches||[]){
const li=mk('li','tfitem');
const b=btn('Try',(b)=>act({try:{user:f.user,key:f.key}},b));
b.disabled=!m.sel;
li.append(mk('span','tfname',f.key),mk('span','dim',' on '+ nameOf(f.user)+ '’s computer'),b);
found.append(li);
}
if((m.matched||0)>(m.matches||[]).length)found.append(mk('li','dim',(m.matched- m.matches.length)+ ' more: type more of the name.'));
const seen={};
for(const t of m.tries||[]){
seen[t.id]=true;
let bx=boxes[t.id];
if(!bx){
bx=boxes[t.id]={el:mk('div','tftry'),head:mk('div','tfhead'),state:mk('p','tfstate'),knobBox:mk('div')};
bx.el.append(bx.head,bx.state,bx.knobBox);
}
if(!tries.contains(bx.el))tries.append(bx.el);
const where=(t.borrowed?' · in the project, played live from ':' · trying it on ')+ nameOf(t.user)+ '’s computer · '+ (t.track||'')+ (t.instrument?' · instrument (the track’s MIDI plays it)':'');
const keep=btn(t.keeping?'Adding…':'Add to track',(b)=>act({keep:t.id},b),'tfyes');
keep.disabled=!!t.keeping||!t.params;
keep.title='Puts it in the track’s chain for real: in the project for everyone. It runs on '+ nameOf(t.user)+ '’s computer while you play; elsewhere the studio’s print of the track plays.';
const print=btn(t.printing?'Printing…':'Print',(b)=>act({print:t.id},b));
print.disabled=!!t.printing;
print.title='Records what it plays over the time selection onto a new track.';
const win=btn('Show its window',()=>window.ssShare.askWindow({user:t.user,token:t.token,fx:t.fx}));
win.title='Asks '+ nameOf(t.user)+ ' to share the plug-in’s own window with you (they say yes each time); then you can ask for control of it.';
bx.head.replaceChildren(mk('strong','tfname',t.fx),mk('span','dim',where),...(remote?[]:[...(t.borrowed?[]:[keep,print]),
...(window.ssShare&&window.ssShare.canWatch&&t.token?[win]:[]),btn(t.borrowed?'Stop the hop':'Stop',(b)=>act({stop:t.id},b))]));
if(t.coming||(t.borrowed&&t.keeping))bx.head.append(mk('span','dim',t.coming||'saving its settings into the track…'));
bx.state.textContent=t.text||'';
bx.state.className='tfstate '+ (t.ok?'ok':'warn');
if(t.params)drawKnobs(t,bx.knobBox);
else bx.knobBox.replaceChildren(mk('p','dim','Its knobs show here once it’s running there.'));
if(t.params&&(t.total||0)>(t.pages||1)*256){
if(!bx.more){bx.more=mk('p','dim');bx.el.append(bx.more);}
bx.more.textContent='The first '+ (t.pages||1)*256+ ' of its '+ t.total+ ' knobs come here; the rest only in its own window there.';
}
}
for(const id of Object.keys(boxes))if(!seen[id]){boxes[id].el.remove();delete boxes[id];delete knobs[id];}
triesH.hidden=tries.hidden=!(m.tries||[]).length;
ended.replaceChildren(...(m.ended||[]).map((x)=>mk('li','',x)));
own.replaceChildren();
for(const a of m.asks||[]){
const li=mk('li','tfitem ask');
li.append(mk('span','',nameOf(a.user)+ ' asks to try your '+ a.key+ ' (your computer, your licence; a yes lasts until Live sync stops)'),
yesNo(btn('Allow',(b)=>act({allow:a.token},b),'tfyes'),btn('Deny',(b)=>act({refuse:a.token},b))));
own.append(li);
}
for(const u of m.uses||[]){
const li=mk('li','tfitem');
li.append(mk('span','',nameOf(u.user)+ ' is trying your '+ u.key),btn('Stop',(b)=>act({end_use:u.token},b)));
own.append(li);
}
ownH.hidden=own.hidden=!own.children.length;
}
addEventListener('ss-state',()=>{drawToast();draw();});
addEventListener('ss-tabs',draw);
addEventListener('ss-profiles',()=>{toastWas='';tryWas=[];drawToast();draw();});
})();
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const btn=(text,fn,cls)=>{const b=mk('button',cls||'',text);b.type='button';b.addEventListener('click',()=>fn(b));return b;};
const E=window.ssEnv||{where:'local'};
const nameOf=(u)=>(window.ssProfiles?ssProfiles.name(u):u),namesOf=(us)=>[...new Set(us.map(nameOf))];
const remote=E.where==='remote';
const act=(o,el)=>ssTabs.act('plugins',o,el).catch(()=>{});
const computer=()=>(ssTabs.topics.env&&ssTabs.topics.env.computer)||'the computer serving this page';
if(E.pop==='plugins')document.body.classList.add('tfpoptab');
const EXTRAS='The extras, and whatever of the pack isn’t here. About 1.3 GB, most of it a grand piano and a drum kit.';
const shown={};
const anyShown=()=>Object.values(shown).some(Boolean);
const want=()=>{if(anyShown()&&!document.hidden)act({want:true});};
setInterval(want,10000);
document.addEventListener('visibilitychange',want);
let last=null;
const onShow=(name)=>(v)=>{shown[name]=v;if(v){act({want:true});last=null;draw();}};
const roNote=()=>{const p=mk('p','dim tfnote tfro');p.hidden=!remote;return p;};
const saidLine=()=>{const p=mk('p','pnote tfsaid');p.setAttribute('role','status');return p;};
const head=(text,id)=>{const h=mk('h2','',text);if(id)h.id=id;return h;};
const field=(label,el)=>{const l=mk('label','pfield');l.append(document.createTextNode(label+ ' '),el);return l;};
const pPage=mk('section','tfp');
pPage.setAttribute('aria-labelledby','tfp-h');
const pRo=roNote(),pSaid=saidLine();
const apply=btn('Apply stand-ins here',(b)=>act({apply:true},b),'tfyes tfapply');
apply.title='Adds the studio’s stand-in right after each plug-in this computer doesn’t have, so you hear something close. Only on this computer; the original stays in the project for everyone who has it.';
apply.hidden=true;
const rows=mk('ul','tflist tfrows'),pEmpty=mk('p','dim tfnote');
rows.setAttribute('aria-live','polite');
const mineBox=mk('div'),mineH=head('','tfmine-h'),mineRows=mk('ul','tflist tfmine');
mineBox.setAttribute('role','region');mineBox.setAttribute('aria-labelledby','tfmine-h');
mineBox.append(mineH,mineRows);
mineBox.hidden=true;
function mineRow(r){
const li=mk('li','tfitem'),info=mk('span','tfinfo'),full=r.name+ (r.maker?' '+ r.maker:'');
info.append(mk('span','tfname',r.name),mk('span','dim',(r.maker?' by '+ r.maker:'')+ ' · '+ (r.tracks||[]).join(', ')));
if(r.hear)info.append(mk('br'),mk('span','dim',(remote?'Plays instead: ':'You hear: ')+ r.hear));
li.append(info);
if(r.get&&!remote){
const b=btn(r.get==='pack'?'Get the pack':'Get the extras',(b)=>act({get:r.get},b),'tfget');
b.title=r.get==='pack'?'It’s in StudioSync’s free plug-in pack: opens the installer in a window of its own.':EXTRAS;
li.append(b);
}
const a=mk('a','btn','Find it');
a.href=r.find;
a.target='_blank';
a.rel='noopener noreferrer';
a.title='Searches the web for “'+ full+ ' plugin”';
li.append(a);
return li;
}
const picker=mk('div','tfpicker');
picker.hidden=true;
const pickFor=mk('p','tfnote'),pickQ=mk('input','tfsearch'),pickList=mk('ul','tflist tfpicks'),pickMore=mk('p','dim tfnote');
pickQ.type='search';pickQ.placeholder='Type to search your plug-ins';pickQ.maxLength=80;pickQ.setAttribute('aria-label','Search your plug-ins for a stand-in');
let picking=null,pqt=0;
pickQ.addEventListener('input',()=>{clearTimeout(pqt);pqt=setTimeout(()=>act({pick:pickQ.value},pickQ),300);});
picker.append(pickFor,pickQ,pickList,pickMore,btn('Cancel',()=>{picking=null;picker.hidden=true;}));
function openPicker(r){
picking=r;
pickFor.textContent='Something close to '+ r.name+ ', from your plug-ins:';
pickQ.value='';
pickList.replaceChildren();
picker.hidden=false;
act({pick:''});
pickQ.focus();
}
const dSel=mk('p','tfnote'),dStat=mk('p','dim tfnote');
const dFrom=mk('select'),dTo=mk('select');
dFrom.className='tfdfrom';dTo.className='tfdto';
dFrom.addEventListener('change',()=>act({drum:{from:dFrom.value}},dFrom));
dTo.addEventListener('change',()=>act({drum:{to:dTo.value}},dTo));
const dRow=mk('div','prow');
dRow.append(field('Written for',dFrom),field('Played here on',dTo));
const make=mk('details','tfmake');
make.hidden=remote;
const makeName=mk('input','tfsearch'),makeKit=mk('div','tfkit'),makeWhy=mk('p','pnote tfsaid');
makeName.placeholder='The drum plug-in’s name';makeName.maxLength=64;makeName.setAttribute('aria-label','The drum plug-in’s name');
const kitInputs={};
make.append(mk('summary','','Make a map…'),mk('p','dim tfnote','Name a drum plug-in and say which note plays what (its manual lists them, or play it and watch). Everyone in the studio can use the map once it’s made; only the choice above is yours.'),
makeName,makeKit,btn('Save',(b)=>{
const notes={};
for(const k in kitInputs)notes[k]=Number(kitInputs[k].value);
const n=makeName.value.trim();
if(!n||n.toLowerCase()==='gm'){makeWhy.textContent='Give it the plug-in’s name.';return;}
makeWhy.textContent='';
act({map:{name:n,notes}},b);
make.open=false;
},'tfyes tfsave'),makeWhy);
const fInfo=mk('p','tfnote'),fBtn=btn('Update the folder now',(b)=>act({folder:true},b),'tffolder');
fBtn.title='Send your plug-in list and rebuild the FX browser folder of what everyone has now.';
fBtn.hidden=remote;
const fAbout=mk('p','dim tfnote');
const fq=mk('input','tfsearch tffq'),fcat=mk('select'),fonly=mk('input'),fTarget=mk('p','dim tfnote'),fRows=mk('ul','tflist tffound'),fCount=mk('p','dim tfnote'),fSaid=saidLine();
fq.type='search';fq.placeholder='Search your plug-ins to add one';fq.maxLength=80;fq.setAttribute('aria-label','Search your plug-ins to add one');
fcat.className='tfcat';
fcat.title='REAPER’s own categories (its FX browser’s Category list), and Instruments.';
fonly.type='checkbox';fonly.checked=true;fonly.className='tfonly';
const fonlyL=field('Only what everyone has',fonly);
fonlyL.title='On: only plug-ins every computer in the studio has (and JSFX), so the part sounds the same everywhere. Off: all of yours, the ones everyone has marked.';
let fqt=0;
const findNow=()=>act({find:{q:fq.value,cat:fcat.value||'All',only:fonly.checked}},fq);
fq.addEventListener('input',()=>{clearTimeout(fqt);fqt=setTimeout(findNow,300);});
fcat.addEventListener('change',findNow);
fonly.addEventListener('change',findNow);
const fBar=mk('div','prow');
fBar.append(fq,field('Category',fcat),fonlyL);
const fBox=mk('div','tffind');
fBox.hidden=remote;
fBox.append(fBar,fTarget,fSaid,fRows,fCount);
const kRo=roNote(),kSaid=saidLine(),kRows=mk('div','tfpackrows'),kOthers=mk('p','tfnote tfwarn'),kList=mk('ul','tflist tfpack');
const kWhat=mk('details');
kWhat.append(mk('summary','','What’s in them'),kList);
const kCard=mk('section','card tfpackcard');
kCard.append(mk('h3','','The plug-in pack'),mk('p','dim tfnote','Free, open-source plug-ins, so a part made with one plays and can be changed on every computer in the studio. Get opens StudioSync’s installer in a window of its own: only the plug-ins, nothing else.'),
kRo,kSaid,kRows,kOthers,kWhat);
const fold=(title,...els)=>{const d=mk('details','card tffold');d.append(mk('summary','',title),...els);return d;};
const pWait=mk('div');
const pMain=mk('div','tfmain'),pSide=mk('div','tfside');
pMain.append(mineBox,fBox,head('This project’s plug-ins','tfp-h'),mk('p','dim tfnote','Who doesn’t have each one, and the studio’s stand-in for it.'),
pRo,pSaid,pWait,apply,rows,pEmpty,picker);
pSide.append(kCard,
fold('Drum maps (this computer only)',mk('p','dim tfnote','Every drum plug-in has kick, snare and hats on its own notes. If a part was written for a different plug-in than yours, say which: the notes reach your plug-in on the right drums. Nobody else’s project changes, and the part stays as written.'),
dSel,dRow,dStat,make),
fold('Plug-ins everyone has',fAbout,fInfo,fBtn));
pPage.classList.add('sspage','tfall');
pPage.append(pMain,pSide);
ssTabs.sub('plugins','project','This project',pPage,onShow('project'));
function said(el,s){el.textContent=s&&s.text&&Date.now()/ 1000- (s.at||0)<120?s.text:'';}
function options(sel,list,cur,words){
const key=list.join('\n');
if(sel.dataset.k!==key){
sel.replaceChildren(...list.map((v)=>{const o=mk('option','',words(v));o.value=v;return o;}));
sel.dataset.k=key;
}
if(document.activeElement!==sel)sel.value=cur;
}
const mapWords=(n)=>(n===''?'not set':n==='gm'?'General MIDI':n);
function drawProject(m){
pRo.textContent='Read only here: stand-ins, drum maps and the folder are set in REAPER on '+ computer()+ '.';
said(pSaid,m.said);
const list=m.project||[],mine=m.mine||[];
mineBox.hidden=!mine.length;
mineH.textContent=remote?'Plug-ins '+ computer()+ ' doesn’t have':'Plug-ins you don’t have';
ssTabs.rows(mineRows,mine,(r)=>r.key,mineRow);
apply.hidden=remote||!list.some((r)=>r.standin&&r.missing.length);
rows.replaceChildren(...list.map((r)=>{
const li=mk('li','tfitem tfrow');
const who=r.js?mk('span','dim','everyone has it (JSFX)'):r.missing.length?mk('span','tfwarn','Missing for '+ namesOf(r.missing).join(', ')):mk('span','dim','everyone has it');
const info=mk('span','tfinfo');
info.append(mk('span','tfname',r.name),mk('span','dim',' · '+ (r.tracks||[]).join(', ')),mk('br'),who);
if(r.standin)info.append(mk('br'),mk('span','tfstand','Stand-in: '+ r.standin.to+ (r.standin.by?' (set by '+ nameOf(r.standin.by)+ ')':'')));
li.append(info);
if(!remote){
li.append(btn(r.standin?'Change':'Set a stand-in',()=>openPicker(r),'tfset'));
if(r.standin){
const rm=btn('Remove',(b)=>{
const project=ssAsk.project();
ssAsk.confirm('Nobody in the studio gets '+ r.standin.to+ ' in place of '+ r.name+ ' any more. You can set one again.',{title:'Remove this stand-in?',yes:'Remove for everyone',danger:true})
.then((yes)=>{if(yes)act({unstandin:r.key,...project},b);});
},'tfrm');
rm.title='Remove the studio’s stand-in for '+ r.name+ ' (for everyone in the studio)';
li.append(rm);
}
}
return li;
}));
pEmpty.textContent='No plug-ins in this project yet.';
pEmpty.hidden=!!list.length;
if(picking&&m.pick){
pickList.replaceChildren(...m.pick.names.map((n)=>{
const li=mk('li','tfitem');
li.append(mk('span','',n),btn('Use it',(b)=>{act({standin:{key:picking.key,to:n}},b);picking=null;picker.hidden=true;},'tfyes'));
return li;
}));
pickMore.textContent=m.pick.total>m.pick.names.length?'Showing '+ m.pick.names.length+ ' of '+ m.pick.total+ ': type to narrow it down.':m.pick.total?'':'Nothing here matches.';
}
const d=m.drums||{};
dSel.textContent=!d.n?'Select a drum track in REAPER.':d.n===1?'Track: '+ d.track:d.n+ ' tracks selected';
dSel.className='tfnote'+ (d.n?'':' tfwarn');
dRow.hidden=!d.n;
dFrom.disabled=dTo.disabled=remote;
const maps=[''].concat(d.maps||[]);
options(dFrom,maps,d.from||'',mapWords);
options(dTo,maps,d.to||'',mapWords);
dStat.textContent=d.moved!=null?'On: '+ d.moved+ ' note'+ (d.moved===1?'':'s')+ ' moved, here only.':d.same?'Those two use the same notes: nothing to move.':'';
if(d.kit&&!makeKit.children.length){
for(const k of d.kit){
const i=mk('input');
i.type='number';i.min='0';i.max='127';i.value=String(k.gm);
kitInputs[k.id]=i;
makeKit.append(field(k.label,i));
}
}
fAbout.textContent='Each computer sends the studio its list of plug-ins (names only) when Live sync starts. What all of you have goes in the FX browser folder “'+ (m.folder||'')+ '”: use those and the project sounds the same on every computer.'+ ((m.people||[]).length?' Lists from '+ m.people.join(', ')+ '.':'');
fInfo.textContent=m.folder_info||'';
}
function drawFind(m){
const f=m.find;
if(!f)return;
said(fSaid,m.said);
options(fcat,f.cats||['All'],f.cat||'All',(c)=>c);
if(document.activeElement!==fq&&fq.value!==f.q)fq.value=f.q||'';
fonly.checked=!!f.only;
const asked=!!(fq.value.trim()||(f.cat&&f.cat!=='All'));
fRows.hidden=fCount.hidden=fTarget.hidden=!asked;
fTarget.textContent=f.target?'Add puts it on '+ f.target+ ', its window open.'+ (f.master?' The master is never printed, so “Only what everyone has” comes back on for it.':''):'Select a track in REAPER first: Add puts the plug-in on it.';
fRows.replaceChildren(...(f.rows||[]).map((r)=>{
const li=mk('li','tfitem'+ (r.everyone||f.only?'':' tfnotall'));
const b=btn('Add',(b)=>act({add:r.key},b),'tfadd');
b.disabled=!f.target;
if(!f.only)li.title=r.everyone?'Everyone in the studio has it.':'Not everyone has it: their copy plays a print of the part.';
li.append(mk('span','tfname',r.label),mk('span','dim',r.cats),b);
return li;
}));
fCount.textContent=(f.shown||0)+ ' shown'+ (f.shown>(f.rows||[]).length?' (the first '+ f.rows.length+ ' listed: type to narrow it down)':'')+ '. New plug-ins show after REAPER restarts (it lists them when it starts).';
}
function drawPack(m){
const k=m.pack;
if(!k)return;
kRo.textContent='Read only here: Get runs the installer on '+ computer()+ ', from REAPER there.';
said(kSaid,m.said);
const row=(label,g,extras)=>{
const r=mk('div','prow');
r.append(mk('span','',label+ ': '+ g.have+ ' of '+ g.total+ ' here'));
if(g.missing.length)r.title='Not here: '+ g.missing.join(', ');
if(!g.missing.length&&(!extras||!k.pack.missing.length))r.append(mk('span','dim','all here'));
else if(!remote){
const b=btn(extras?'Get the extras':'Get the pack',(b)=>act({get:extras?'extras':'pack'},b),'tfyes tfget');
if(extras)b.title=EXTRAS;
r.append(b);
}
return r;
};
kRows.replaceChildren(row('Plug-in pack',k.pack,false),row('Extras',k.extras,true));
const lack=k.others||[];
kOthers.textContent=lack.length?'Others in the studio have '+ lack.map((x)=>x.name+ ' ('+ namesOf(x.who).join(', ')+ ')').join(', ')+ '. Without them you hear those parts, but can’t play or change them.':'';
kOthers.hidden=!lack.length;
kList.replaceChildren(...(k.items||[]).map((it)=>{
const li=mk('li','tfitem');
li.append(mk('span',it.here?'tfname':'',(it.here?'here · ':'')+ it.name+ (it.alt?' ('+ it.alt+ ' on Linux)':'')),
mk('span','dim',it.none?'no Linux version':it.what+ (it.extras?' (extras)':'')));
return li;
}));
}
function draw(){
if(!anyShown())return;
const m=ssTabs.topics.plugins;
if(m===last)return;
last=m;
pSide.hidden=!m||!!m.error;
if(!m||m.error){
const box=mk('div','state tfwait '+ (m?'error':ssTabs.engine()===false?'offline':'loading'));
box.setAttribute('role','status');
box.append(mk('p','',m?'Couldn’t read the plug-ins here: '+ m.error
:ssTabs.engine()===false?'Live sync isn’t running here, so the plug-ins can’t be read yet.':'Asking Live sync for the project’s plug-ins…'));
if(!m&&ssTabs.engine()!==false)box.append(mk('p','later','Still nothing: is REAPER open on '+ computer()+ ', with a studio project?'));
const again=btn('Try again',()=>ssTabs.act('plugins',{want:true},again).catch(()=>{}));
box.append(again);
pWait.replaceChildren(box);
return;
}
pWait.replaceChildren();
drawProject(m);
drawFind(m);
drawPack(m);
}
addEventListener('ss-state',draw);
addEventListener('ss-tabs',draw);
addEventListener('ss-profiles',()=>{last=null;draw();});
})();
