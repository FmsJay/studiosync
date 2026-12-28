'use strict';
(()=>{
const section=document.getElementById('chat');
if(!section||!window.ssTabs)return;
const css=document.createElement('link');
css.rel='stylesheet';css.href='chat.css';
document.head.append(css);
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const HERE=[['room','This room'],['song','This project'],['band','Studio']];
const topicOf=(sc)=>({song:'chat',room:'chat_room',band:'chat_band'})[sc]||'chat_'+ String(sc).replace(':','_');
const okScope=(sc)=>typeof sc==='string'&&(['room','song','band'].includes(sc)||/^(dm:[0-9a-f]{16}|ch:[0-9a-f]{12})$/.test(sc));
const KINDS=[['msgs','Messages'],['todo','To-do'],['links','Links'],['all','All']];
let scope='song',kind='msgs',pending=[];
const index=()=>ssTabs.topics.chat_index||null;
const me=()=>{const x=index();if(x&&x.me)return x.me;const p=ssTabs.topics.presence;const y=p&&(p.people||[]).find((z)=>z.me);return y?y.user:null;};
const msgs=document.getElementById('msgs'),say=document.getElementById('say'),input=document.getElementById('text');
const convs=mk('nav','cconvs'),nowB=mk('button','cnow'),nowName=mk('span','cname'),nowN=mk('span');
convs.setAttribute('aria-label','Conversations: what you see and who you’re writing to');
nowB.type='button';
nowB.append(nowName,nowN,ssIcon('chevron'));
ssTip(nowB,{does:'What you see and who you’re writing to. Press for the other conversations.'});
const bar=mk('div','cbar');
const kinds=mk('div','seg ckinds');
kinds.setAttribute('role','group');
kinds.setAttribute('aria-label','Show');
const kindBtn={};
for(const[k,t]of KINDS){const b=mk('button','',t);b.type='button';b.addEventListener('click',()=>{kind=k;layout();want();});kindBtn[k]=b;kinds.append(b);}
const admin=mk('div','cadmin');
const ONPC=!window.ssEnv||window.ssEnv.where!=='remote';
const onlySel=mk('select','conly');
onlySel.setAttribute('aria-label','Whose messages, to-dos, links and notes show');
onlySel.title='Show only one person’s messages, to-dos, links and notes'+ (ONPC?', on this computer':', on this device');
let onlyHere='',onlyAsked=null;
const only=()=>{
if(!ONPC)return onlyHere;
const said=(index()&&index().only)||'';
if(onlyAsked!==null&&said===onlyAsked)onlyAsked=null;
return onlyAsked!==null?onlyAsked:said;
};
const shows=(e)=>{const o=only();return!o||!e||e.user===o;};
onlySel.addEventListener('change',()=>{
if(ONPC){onlyAsked=onlySel.value;ssTabs.act('chat',{only:onlySel.value}).catch(oops);}else onlyHere=onlySel.value;
draw(true);
});
function fillOnly(){
const x=index(),o=only();
const names=[...new Set([].concat(x&&x.me?[x.me]:[],(x&&x.people)||[],o?[o]:[]))];
const keys=names.join('\n');
if(onlySel.dataset.keys!==keys){
onlySel.dataset.keys=keys;
onlySel.replaceChildren(...[''].concat(names).map((u)=>{const op=mk('option','',u===''?'Everyone':'only '+ (window.ssProfiles?ssProfiles.name(u):u));op.value=u;return op;}));
}
if(document.activeElement!==onlySel)onlySel.value=o;
}
const noteForm=mk('form','cform cnoteform'),noteText=mk('input'),noteAdd=mk('button','csend','Note at cursor'),likeB=mk('button','tab','Like selected take');
noteText.maxLength=2000;noteText.placeholder='a note for everyone (e.g. “try the chorus an octave up”)';noteText.autocomplete='off';
noteText.setAttribute('aria-label','A note for everyone at this spot');
noteAdd.type='submit';likeB.type='button';
const noteSel=mk('p','dim cnotesel');
noteForm.append(noteText,noteAdd,likeB,noteSel);
if(!ONPC){noteText.disabled=noteAdd.disabled=likeB.disabled=true;noteSel.textContent='Notes and likes go on the timeline in REAPER: add them on the computer itself.';}
noteForm.addEventListener('submit',(e)=>{
e.preventDefault();
const was=noteText.value,text=clean(was);
if(text&&!tooLong(text))send({mark:{kind:'note',text}},e.submitter||noteAdd,{boxes:[[noteText,was]],words:text}).catch(()=>{});
});
likeB.addEventListener('click',()=>send({mark:{kind:'like'}},likeB).catch(()=>{}));
const drawB=mk('button','quiet cdraw','Draw in REAPER');
drawB.type='button';
drawB.title='Draw on the tracks in REAPER for everyone in this room: the tools show at the foot of the tracks (Done or Esc stops).';
drawB.hidden=!ONPC;
drawB.addEventListener('click',()=>ssTabs.act('chat',{draw:true},drawB).catch(()=>{}));
bar.append(nowB,kinds,onlySel,drawB,admin);
section.querySelector('h2').after(convs,bar);
const groupForm=mk('form','cgroup');
groupForm.hidden=true;
bar.after(groupForm);
const todoList=mk('ul','clist ctodo'),linkList=mk('ul','clist clinks'),allList=mk('ul','clist call');
const todoForm=mk('form','cform'),todoText=mk('input'),todoFor=mk('select','ctodofor');
todoFor.setAttribute('aria-label','Who the to-do is for');
todoText.maxLength=2000;todoText.placeholder='add a to-do';todoText.setAttribute('aria-label','A new to-do');todoText.autocomplete='off';
const todoAdd=mk('button','csend','Add');todoAdd.type='submit';
todoForm.append(todoText,todoFor,todoAdd);
const linkForm=mk('form','cform'),linkTitle=mk('input'),linkUrl=mk('input');
linkTitle.maxLength=200;linkTitle.placeholder='title (lyrics, chart…)';linkTitle.setAttribute('aria-label','The link’s title');linkTitle.autocomplete='off';
linkUrl.maxLength=2000;linkUrl.placeholder='link or file path';linkUrl.setAttribute('aria-label','The link');linkUrl.autocomplete='off';
const linkAdd=mk('button','csend','Add');linkAdd.type='submit';
linkForm.append(linkTitle,linkUrl,linkAdd);
say.after(todoList,todoForm,linkList,linkForm,noteForm,allList);
const attach=mk('button','cattach','+ File');attach.type='button';
attach.title='Send a file to this conversation (or drop one on this page). Audio, MIDI, video, pictures, PDFs, text, presets and zips; never programs.';
const picker=mk('input');picker.type='file';picker.multiple=true;picker.hidden=true;
attach.addEventListener('click',()=>picker.click());
picker.addEventListener('change',()=>{sendFiles([...picker.files]);picker.value='';});
say.prepend(attach,picker);
const FIELDS=[input,todoText,linkTitle,linkUrl,noteText];
const drafts={},whys={},titles={},gone=new Set();
let key=null,kept='',back=null;
const why=mk('p','cwhy');
why.setAttribute('role','alert');
why.hidden=true;
say.before(why);
const front=()=>(ssTabs.topics.env&&ssTabs.topics.env.front)||{};
const placeNow=(sc)=>{const c=front().chat;return(c&&c[sc==='song'||sc==='room'?sc:'studio'])||'';};
const placeOf=(k)=>(k?k.slice(k.indexOf('|')+ 1):'');
const convKey=(sc)=>{const p=placeNow(sc);return!p&&key&&key.startsWith(sc+ '|')?key:sc+ '|'+ p;};
const isOpen=(sc,k)=>convKey(sc)===k;
const titleOf=(k)=>titles[k]||nameOf(k.slice(0,k.indexOf('|')));
function sayWhy(){
const w=whys[key]||kept||(key&&!isOpen(scope,key)?titleOf(key)+ ' isn’t open now. What you’re writing stays here until it is.':'');
ssTabs.text(why,w);
why.hidden=!w;
}
function follow(opened){
let sc=scope;
if((sc==='room'||sc==='song')&&noProject())sc='band';
else if(back&&placeNow(back))sc=back;
else if(/^(dm|ch):/.test(sc)&&key&&!opened&&!isOpen(sc,key)&&placeOf(key))sc=noProject()?'band':'song';
const k=convKey(sc),was=scope;
if(gone.delete(k))whys[k]='';
if(k===key){sayWhy();return false;}
const learned=key===null||(!placeOf(key)&&k.startsWith(key));
const words=FIELDS.map((x)=>x.value),typed=words.some((x)=>x.trim());
if(!learned&&!opened&&typed&&shown()&&document.hasFocus()&&section.contains(document.activeElement)){sayWhy();return false;}
if(!learned){
drafts[key]=words;
kept=typed&&!opened?'What you wrote to '+ titleOf(key)+ ' is kept there, not sent. It’s back when that’s open again.':'';
const d=drafts[k]||[];
FIELDS.forEach((x,i)=>{x.value=d[i]||'';});
}
if(!opened)back=sc!=='band'?null:was==='band'?back:was;
scope=sc;
key=k;
const f=front();
if(f.project&&sc==='song')titles[k]='“'+ f.project+ '”';
if(f.project&&sc==='room')titles[k]='“'+ f.project+ '”’s '+ (f.room||'main')+ ' room';
atClose();
sayWhy();
return sc!==was;
}
let shownC=null,shownK=null;
function convTopic(){
const c=ssTabs.topics[topicOf(scope)],p=placeOf(key);
if(c&&isOpen(scope,key)&&(!c.place||!p||c.place===p)){shownC=c;shownK=key;}
return shownK===key?shownC:null;
}
const clean=(s)=>s.replace(/[\x00-\x1f\x7f]/g,' ').trim();
const TEXT_MAX=2000;
function tooLong(...words){
const n=Math.max(...words.map((w)=>new TextEncoder().encode(w).length));
kept='';
whys[key]=n>TEXT_MAX?'Not sent: too long ('+ n+ ' of '+ TEXT_MAX+ '; an emoji counts as 4, an accented letter as 2). Shorten it.':'';
sayWhy();
return n>TEXT_MAX;
}
function swap(k,field,from,to){
if(k===key){if(field.value!==from)return false;field.value=to;return true;}
const d=drafts[k]||(drafts[k]=[]),i=FIELDS.indexOf(field);
if((d[i]||'')!==from)return false;
d[i]=to;
return true;
}
const WAIT=20000;
function send(o,el,o2){
const w=Object.assign({sc:scope,k:key,boxes:[],n:String(Date.now())+ String(Math.floor(Math.random()*1e6)),at:Date.now()},o2);
if(!isOpen(w.sc,w.k)){notSent(w,' It’s still in the box.');return Promise.reject(Object.assign(new Error('not open'),{words:titleOf(w.k)+ ' isn’t open now.'}));}
pending.push(w);
return ssTabs.act('chat',Object.assign({scope:w.sc,n:w.n},placeOf(w.k)?{place:placeOf(w.k)}:{},o),el).then(()=>{
w.at=Date.now();
if(!w.bad)for(const[field,was]of w.boxes)swap(w.k,field,was,'');
draw(true);
return w;
},(e)=>{pending=pending.filter((p)=>p!==w);draw(true);if(!el)oops(e);throw e;});
}
function notSent(w,still){
w.bad=true;
const closed=!isOpen(w.sc,w.k),came=w.boxes.filter(([field,was])=>swap(w.k,field,'',was)).length>0;
const t=(w.words?'Not sent':'Not done')+ (w.k===key?'':(w.words?' to ':' in ')+ titleOf(w.k))+ (w.words?': “'+ w.words+ '”. ':'. ')
+ (closed?titleOf(w.k)+ ' isn’t open now.':'Live sync didn’t take it (its log says why).')
+ (still&&w.boxes.length?still:came?(w.k===key?' It’s back in the box.':' It’s kept there.'):'');
whys[key]=t;
if(closed&&w.k===key)gone.add(key);else gone.delete(key);
sayWhy();
}
function settle(){
const u=me(),told=new Map(((ssTabs.topics.left instanceof Array&&ssTabs.topics.left)||[]).map((r)=>[r.n,r.ok]));
let changed=false;
pending=pending.filter((w)=>{
if(w.file)return true;
if(told.get(w.n)===false){changed=true;notSent(w);return false;}
const here=w.text&&w.k===key&&isOpen(w.sc,w.k),c=here&&convTopic();
const m=c&&(c.msgs||[]).find((x)=>x.user===u&&x.text===w.text&&!w.had.has(x.id));
if(m){for(const q of pending)if(q.had)q.had.add(m.id);changed=true;return false;}
if(told.get(w.n)&&!here)return false;
if(Date.now()- w.at<WAIT)return true;
changed=true;
if(w.words&&!told.get(w.n))notSent(w);
return false;
});
return changed;
}
setInterval(()=>{if(settle())draw(true);},1000);
function convOf(sc){const x=index();return x&&(x.convs||[]).find((c)=>c.scope===sc);}
const noProject=()=>{const e=ssTabs.topics.env;return!!(e&&e.front&&!e.front.project);};
function nameOf(sc){
const c=convOf(sc),h=HERE.find((x)=>x[0]===sc);
if(h)return h[1];
return c?(c.kind==='ch'?'#'+ c.name:c.name):'a conversation';
}
function layout(){
for(const[k]of KINDS)kindBtn[k].setAttribute('aria-pressed',String(k===kind));
msgs.hidden=say.hidden=kind!=='msgs';
todoList.hidden=todoForm.hidden=kind!=='todo';
linkList.hidden=linkForm.hidden=kind!=='links';
allList.hidden=kind!=='all';
noteForm.hidden=kind!=='all'||!NOTED.includes(scope);
const c=convOf(scope);
input.placeholder=scope==='band'?'Message the whole studio':scope==='room'?'Message this room':scope==='song'?'Message everyone'
:c&&c.archived?'This channel is archived':'Message '+ nameOf(scope);
input.disabled=!!(c&&c.archived);
drawConvs();
draw(true);
}
const main=section.closest('main');
const shown=()=>!document.hidden&&document.body.dataset.win!=='slim'&&!(main&&main.hidden);
const NOTED=['room','song'];
const want=()=>{
if(!shown())return;
if(scope!=='song')ssTabs.act('chat',{want:scope,scope}).catch(()=>{});
if(kind==='all'&&NOTED.includes(scope))ssTabs.act('chat',{notes:true,scope}).catch(()=>{});
};
setInterval(want,10000);
document.addEventListener('visibilitychange',()=>{want();draw(true);});
addEventListener('ss-shrunk',()=>queueMicrotask(()=>{if(shown()){want();draw(true);}}));
if(main)new MutationObserver(()=>{want();draw(true);}).observe(main,{attributes:true,attributeFilter:['hidden']});
function pick(sc){
if(!okScope(sc))return;
back=null;
if(sc===scope&&isOpen(sc,key))return;
scope=sc;
follow(true);
want();
layout();
}
section.addEventListener('focusout',()=>setTimeout(()=>{if(!isOpen(scope,key))draw(false);}));
const atList=mk('ul','cat-list');
atList.id='cat-list';
atList.hidden=true;
atList.setAttribute('role','listbox');
atList.setAttribute('aria-label','Names to mention');
say.append(atList);
for(const[a,v]of[['role','combobox'],['aria-autocomplete','list'],['aria-controls',atList.id],['aria-expanded','false']])input.setAttribute(a,v);
const fullName=(u)=>(window.ssProfiles?ssProfiles.name(u):u);
const shownName=(u)=>(window.ssProfiles?ssProfiles.bare(u):u);
let atNames=[],atSel=0;
function atWord(){
const m=/(^|\s)@([^@]*)$/.exec(input.value.slice(0,input.selectionStart));
return m?{at:m.index+ m[1].length,q:m[2].toLowerCase()}:null;
}
function atClose(){
atNames=[];
atList.hidden=true;
input.setAttribute('aria-expanded','false');
input.removeAttribute('aria-activedescendant');
}
function atMark(i){
atSel=(i+ atNames.length)%atNames.length;
[...atList.children].forEach((li,n)=>li.setAttribute('aria-selected',String(n===atSel)));
input.setAttribute('aria-activedescendant',atList.children[atSel].id);
atList.children[atSel].scrollIntoView({block:'nearest'});
}
function atOffer(){
const w=atWord(),x=index();
if(!w)return atClose();
const c=convOf(scope),users=(c&&c.members)||(x&&x.people)||[];
const all=[...new Set(users.filter((u)=>u!==me()).map(shownName).concat('everyone'))];
const done=all.some((n)=>n.toLowerCase()===w.q.trimEnd());
atNames=all.filter((n)=>n.toLowerCase().startsWith(w.q));
if(done&&(atNames.length<2||w.q!==w.q.trimEnd()))atNames=[];
if(!atNames.length)return atClose();
atList.replaceChildren(...atNames.map((n,i)=>{
const li=mk('li','',n);
li.id='cat-'+ i;
li.setAttribute('role','option');
li.addEventListener('mousedown',(e)=>e.preventDefault());
li.addEventListener('click',()=>atPick(n));
return li;
}));
atList.hidden=false;
input.setAttribute('aria-expanded','true');
atMark(0);
}
function atPick(name){
const w=atWord();
atClose();
if(!w)return;
const head=input.value.slice(0,w.at)+ '@'+ name+ ' ';
input.value=head+ input.value.slice(input.selectionStart).replace(/^ /,'');
input.focus();
input.setSelectionRange(head.length,head.length);
}
input.addEventListener('input',atOffer);
input.addEventListener('click',atOffer);
input.addEventListener('blur',atClose);
input.addEventListener('keydown',(e)=>{
if(atList.hidden||e.isComposing)return;
if(e.key==='ArrowDown'||e.key==='ArrowUp')atMark(atSel+ (e.key==='ArrowDown'?1:-1));
else if(e.key==='Enter'||(e.key==='Tab'&&!e.shiftKey))atPick(atNames[atSel]);
else if(e.key==='Escape')atClose();
else{if(['ArrowLeft','ArrowRight','Home','End'].includes(e.key))atClose();return;}
e.preventDefault();
e.stopPropagation();
});
function reply(user){
const tag='@'+ shownName(user)+ ' ';
if(!input.value.includes(tag.trimEnd()))input.value=tag+ input.value;
input.focus();
input.setSelectionRange(input.value.length,input.value.length);
}
const unread=(c)=>(c&&c.n?' ('+ c.n+ ' unread'+ (c.at?' · '+ c.at+ (c.at===1?' mention':' mentions'):'')+ ')':'');
const menu=ssShell.drop(nowB,convs);
nowB.addEventListener('click',()=>{if(!convs.hidden)convs.querySelector('[tabindex="0"]').focus();});
const roomy=matchMedia('(min-width: 760px)');
function fit(){
menu.close();
convs.style.top=convs.style.right='';
convs.hidden=!roomy.matches;
convs.classList.toggle('ssmenulist',!roomy.matches);
section.classList.toggle('cbeside',roomy.matches);
}
roomy.addEventListener('change',fit);
fit();
const convBtns=()=>[...convs.querySelectorAll('button')];
const stop=(el)=>{for(const b of convBtns())b.tabIndex=b===el?0:-1;};
convs.addEventListener('focusin',(e)=>stop(e.target));
convs.addEventListener('keydown',(e)=>{
const all=convBtns(),i=all.indexOf(document.activeElement);
const to={ArrowDown:(i+ 1)%all.length,ArrowUp:(i+ all.length- 1)%all.length,Home:0,End:all.length- 1}[e.key];
if(i<0||to===undefined)return;
e.preventDefault();
all[to].focus();
});
convs.addEventListener('click',(e)=>{
const b=e.target.closest('button'),v=b&&b.dataset.scope;
if(!v)return;
if(!roomy.matches){menu.close();nowB.focus();}
if(v==='+ch')ssAsk.prompt('The new channel’s name','',{yes:'Make the channel'}).then((n)=>{if(n&&n.trim())ssTabs.act('chat',{channel:{new:n.trim()}},roomy.matches?b:nowB).catch(oops);});
else if(v==='+group'){groupForm.hidden=false;drawGroup();}
else if(v.startsWith('person:'))openTo([v.slice(7)]);
else pick(v);
});
function openTo(names){
const was=scope;
openDm(names).then((sc)=>{if(scope===was)pick(sc);}).catch(oops);
}
const WHO={room:'Everyone in this room.',song:'Everyone on this project, in every room.',band:'Everyone in the studio, on any project.'};
function count(el,n,at){el.className='cbadge'+ (at?' cat':'');el.hidden=!n;ssTabs.text(el,n?(at?'@ ':'')+ n:'');}
let lastIdx=null;
function fillFor(){
const x=index(),want=[''].concat(x&&x.me?[x.me]:[],(x&&x.people)||[]);
if(todoFor.dataset.keys===want.join('\n'))return;
todoFor.dataset.keys=want.join('\n');
const cur=todoFor.value;
todoFor.replaceChildren(...want.map((u)=>{const o=mk('option','',u===''?'for anyone':u===(x&&x.me)?'for me':'for '+ u);o.value=u;return o;}));
todoFor.value=want.includes(cur)?cur:'';
}
function drawConvs(){
fillFor();
fillOnly();
const x=index();
lastIdx=x;
const opts=[];
const add=(g,v,t,c,does)=>opts.push({g,v,t,n:(c&&c.n)||0,at:(c&&c.at)||0,does});
for(const[sc,t]of HERE)if(sc==='band'||!noProject())add('Here',sc,t,convOf(sc),WHO[sc]);
if(x){
for(const c of(x.convs||[]).filter((d)=>d.kind==='ch'&&(!d.archived||x.admin)))add('Channels',c.scope,'#'+ c.name+ (c.archived?' (archived)':''),c,'Everyone in the studio can read it.');
if(x.admin)add('Channels','+ch','New channel…',null,'Make a channel for the whole studio.');
const dms=(x.convs||[]).filter((c)=>c.kind==='dm');
for(const p of x.people||[]){
const c=dms.find((d)=>(d.members||[]).length===2&&d.members.includes(p));
add('Direct',c?c.scope:'person:'+ p,p,c,'Shown to you and '+ p+ '. Others in the studio could open its files.');
}
for(const c of dms.filter((d)=>(d.members||[]).length>2))add('Direct',c.scope,c.name,c,'Shown to the people in it. Others in the studio could open its files.');
if((x.people||[]).length>1)add('Direct','+group','New group…',null,'Pick who’s in it.');
}
if(!opts.some((o)=>o.v===scope))add('Here',scope,nameOf(scope),null,'');
ssTabs.rows(convs,['Here','Channels','Direct'].filter((g)=>opts.some((o)=>o.g===g)),(g)=>g,(g)=>{
const had=document.getElementById('cconvs-'+ g);
if(had)return had.parentElement;
const e=mk('div'),h=mk('p','dim',g),ul=mk('ul');
h.id='cconvs-'+ g;
ul.setAttribute('aria-labelledby',h.id);
e.append(h,ul);
return e;
});
for(const e of convs.children)ssTabs.rows(e.lastChild,opts.filter((o)=>o.g===e.firstChild.textContent),(o)=>o.v,(o)=>{
const li=mk('li'),b=mk('button',o.v[0]==='+'?'cnew':''),n=mk('span');
b.type='button';b.dataset.scope=o.v;b.tabIndex=-1;
b.append(mk('span','cname',o.t),n);
count(n,o.n,o.at);
b.setAttribute('aria-label',o.t+ unread(o));
ssTip(b,{does:o.does+ (o.n?' '+ unread(o).slice(2,-1)+ '.':'')});
li.append(b);
return li;
});
let open=null;
for(const b of convBtns()){
if(b.dataset.scope===scope){open=b;b.setAttribute('aria-current','true');}else b.removeAttribute('aria-current');
}
stop(convs.contains(document.activeElement)?document.activeElement:open);
const rest=opts.filter((o)=>o.v!==scope).reduce((a,o)=>({n:a.n+ o.n,at:a.at+ o.at}),{n:0,at:0});
ssTabs.text(nowName,nameOf(scope));
count(nowN,rest.n,rest.at);
nowB.setAttribute('aria-label',nameOf(scope)+ (rest.n?' ('+ rest.n+ ' unread elsewhere)':''));
admin.replaceChildren();
const c=convOf(scope);
if(c&&c.kind==='ch'&&x.admin){
const ren=mk('button','tab','Rename');ren.type='button';
ren.addEventListener('click',()=>ssAsk.prompt('The channel’s new name',c.name,{yes:'Rename'}).then((n)=>{if(n&&n.trim())ssTabs.act('chat',{channel:{id:c.scope.slice(3),name:n.trim()}}).catch(oops);}));
const arc=mk('button','tab',c.archived?'Unarchive':'Archive');arc.type='button';
arc.title=c.archived?'Open it again for messages':'Hide it from everyone’s list and stop new messages (kept, and admins can open it again)';
arc.addEventListener('click',()=>(c.archived?Promise.resolve(true):ssAsk.confirm('Archive #'+ c.name+ ' for everyone?',{yes:'Archive for everyone',danger:true}))
.then((yes)=>{if(yes)ssTabs.act('chat',{channel:{id:c.scope.slice(3),archive:!c.archived}}).catch(oops);}));
admin.append(ren,arc);
}
}
function drawGroup(){
const x=index();
groupForm.replaceChildren();
if(!x)return;
groupForm.append(mk('span','dim','With: '));
for(const p of x.people||[]){
const l=mk('label'),box=mk('input');
box.type='checkbox';box.value=p;
l.append(box,document.createTextNode(' '+ p));
groupForm.append(l);
}
const go=mk('button','csend','Start');go.type='submit';
groupForm.append(go);
}
groupForm.addEventListener('submit',(e)=>{
e.preventDefault();
const names=[...groupForm.querySelectorAll('input:checked')].map((b)=>b.value);
const x=index(),max=(x&&x.dm_max)||8;
if(!names.length||names.length>max- 1)return ssAsk.alert('Pick 1 to '+ (max- 1)+ ' people.');
groupForm.hidden=true;
openTo(names);
});
function openDm(names){
const user=me();
const want=[...new Set([user,...names])].sort().join('\n');
const find=()=>{const x=index();const c=x&&(x.convs||[]).find((d)=>d.kind==='dm'&&[...d.members].sort().join('\n')===want);return c&&c.scope;};
const now=find();
if(now)return Promise.resolve(now);
return ssTabs.act('chat',{dm:names}).then(()=>new Promise((res,rej)=>{
const t0=Date.now();
const look=()=>{const sc=find();if(sc)return res(sc);if(Date.now()- t0>15000)return rej(new Error('Live sync didn’t open it'));setTimeout(look,300);};
look();
}));
}
function oops(e){
const conn=document.getElementById('conn');
if(conn){conn.textContent='couldn’t send';conn.className='conn bad';}
if(e&&e.message)console.warn('chat:',e.message);
}
function when(iso){
const d=new Date(iso||'');
if(isNaN(d))return'';
const t=d.toLocaleTimeString([],{hour:'2-digit',minute:'2-digit'});
return d.toDateString()===new Date().toDateString()?t:d.toLocaleDateString([],{month:'short',day:'numeric'})+ ' '+ t;
}
const size=(n)=>n>=1048576?(n/ 1048576).toFixed(1)+ ' MB':Math.max(1,Math.round(n/ 1024))+ ' KB';
const mentions=(text,user)=>!!user&&[user,window.ssProfiles?ssProfiles.bare(user):null,'everyone']
.some((n)=>!!n&&new RegExp('@'+ n.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')+ '(?![\\w])','i').test(text||''));
function del(k,e){
const b=mk('button','cdel','×');
b.type='button';
b.title='Delete yours (for everyone)';
b.setAttribute('aria-label','Delete this for everyone');
b.addEventListener('click',()=>{
const at={sc:scope,k:key};
ssAsk.confirm('Delete this for everyone?',{yes:'Delete for everyone',danger:true}).then((yes)=>{if(yes)send({delete:{kind:k,id:e.id}},b,at).catch(()=>{});});
});
return b;
}
const asked={};
function fileBox(m,mine,told){
const f=m.file,box=mk('div','cfile');
box.append(mk('span','cfname',f.name),mk('span','dim',' '+ size(f.size)));
const st=mk('div','cfstate dim');
if(mine&&f.state!=='waiting')st.textContent=f.via==='link'?'sent over the direct link':'sent (through the shared folder)';
else if(f.state==='coming')st.textContent='arriving… '+ (f.bytes?Math.min(100,Math.round(f.bytes*100/ f.size))+ '%':'');
else if(f.state==='waiting')st.textContent='on its way';
else if(f.state==='bad')st.textContent='didn’t arrive whole: ask them to send it again';
if(f.saved)st.textContent='saved to '+ f.saved;
if(st.textContent)box.append(st);
if(!mine&&m.id&&(f.state==='coming'||f.state==='waiting')){
const row=mk('div','cfbtns'),t=ssShell.tellBtn(told,f.name,(on,el)=>send({tell:m.id,on},el));
t.classList.add('tab');
row.append(t);
box.append(row);
}
if(f.state==='ready'&&m.id){
const row=mk('div','cfbtns');
const b=(t,title,o)=>{const x=mk('button','tab',t);x.type='button';x.title=title;x.addEventListener('click',()=>send(o,x).catch(()=>{}));return x;};
if(!mine)row.append(b('Save','Save it on the computer running StudioSync, in its Received files folder. Nothing opens it.',{save:m.id}));
if(f.audio)row.append(b(mine?'To project folder':'Save to project folder','Copy it into this project’s own folder, ready to drag onto a track',{save:m.id,into:'project'}));
const dl=mk('button','tab','Download');dl.type='button';
dl.title='Download it to this device (checked against the sender’s fingerprint first)';
dl.addEventListener('click',()=>{asked[m.id]=true;send({download:m.id},dl).catch(()=>{});if(f.dl)fetchDl(m);});
row.append(dl);
box.append(row);
if(asked[m.id]&&f.dl)fetchDl(m);
}
return box;
}
function fetchDl(m){
delete asked[m.id];
const a=mk('a');a.href='api/file?id='+ encodeURIComponent(m.file.dl);a.download=m.file.name;a.hidden=true;
document.body.append(a);a.click();a.remove();
}
function barsIn(m){
const c=ONPC&&NOTED.includes(scope)&&!m.file&&convTopic(),n=c&&c.bars;
const found=n?ssBars.find(m.text,(bar)=>bar>=n[0]&&bar<=n[1]):[];
return found.length?found:undefined;
}
function goBar(f,b){
const t=(ssTabs.topics.env||{}).transport||{};
if(t.recording||t.take)return ssTip.say(b,'REAPER is recording: the cursor stays where it is. Press again after the take.');
send({go_bar:f.bar,beat:f.beat||undefined},b).catch(()=>{});
}
function line(m,mine,isPending,user,links,told){
const li=mk('li',(mine?'mine':'')+ (isPending?' pending':'')+ (!mine&&mentions(m.text,user)?' cmention':''));
const who=mk('div','who',(mine?'':(window.ssProfiles?ssProfiles.name(m.user):m.user)+ '  ')+(isPending?'sending…':when(m.time)+ (m.where?' · '+ m.where:'')));
if(mine&&!isPending&&m.id)who.append(del('msgs',m));
if(!mine&&m.user&&!input.disabled){
const b=mk('button','creply','Reply');
b.type='button';
b.setAttribute('aria-label','Reply to '+ shownName(m.user));
b.addEventListener('click',()=>reply(m.user));
who.append(' ',b);
}
li.append(who);
if(m.file)li.append(fileBox(m,mine,told));else li.append(ssBars.put(mk('div','bubble'),m.text||'',links,goBar));
if(m.join&&window.ssInvite)li.append(ssInvite.joinBox(m,scope,mine));
return li;
}
let lastC=null,lastN=null,lastT=null,lastSeen={};
function draw(force){
if(follow()){want();layout();return;}
const c=convTopic(),nt=ssTabs.topics.chat_notes||null,told=((ssTabs.topics.tell||{}).chat||[]).join();
const settled=settle();
if(index()!==lastIdx){drawConvs();layout();}
if(c===lastC&&nt===lastN&&told===lastT&&!force&&!settled)return;
lastC=c;lastN=nt;lastT=told;
const user=me();
const atEnd=msgs.scrollHeight- msgs.scrollTop- msgs.clientHeight<40;
const ms=(c&&c.msgs)||[];
const waiting=pending.filter((p)=>p.k===key&&(p.text||'pct'in p));
fillOnly();
const rowsM=ms.filter(shows).map((m,i)=>({k:m.id||'i'+ i,m,mine:m.user===user,user,scope,off:input.disabled,links:barsIn(m),told:m.file&&m.id?told.split(',').includes(m.id):undefined}))
.concat(waiting.map((p,i)=>({k:'p'+ i,m:p.file?{text:'sending '+ p.file+ (p.pct!=null?' '+ p.pct+ '%':'')}:p,mine:true,pend:true,user,scope,off:input.disabled})));
if(!c)rowsM.push({k:'ask',dim:'Asking Live sync…'});
else if(!ms.length&&!waiting.length)rowsM.push({k:'none',dim:scope.startsWith('dm:')?'No messages yet. StudioSync shows this conversation only to the people in it. Its files are in the studio’s shared folder, so anyone in the studio could open them there.'
:'No messages yet: write one below. Everyone in it sees it, even if they’re not in the project right now.'});
ssTabs.rows(msgs,rowsM,(r)=>r.k,(r)=>(r.dim?mk('li','dim',r.dim):line(r.m,r.mine,!!r.pend,r.user,r.links,r.told)));
if(atEnd)msgs.scrollTop=msgs.scrollHeight;
const newest=ms.length?ms[ms.length- 1].id:null;
if(newest&&isOpen(scope,key)&&shown()&&(kind==='msgs'||kind==='all')&&lastSeen[key]!==newest){
const k=key;
lastSeen[k]=newest;
ssTabs.act('chat',Object.assign({seen:true,scope},placeOf(k)?{place:placeOf(k)}:{})).catch(()=>{lastSeen[k]=null;});
}
const todos=((c&&c.todo)||[]).filter(shows).map((d)=>({d,user}));
if(c&&!(c.todo||[]).length)todos.push({dim:'No to-dos yet.'});
ssTabs.rows(todoList,todos,(r)=>(r.d?'t'+ r.d.id:r.dim),(r)=>{
if(r.dim)return mk('li','dim',r.dim);
const d=r.d,li=mk('li',d.done?'done':'');
const l=mk('label'),box=mk('input');
box.type='checkbox';box.checked=!!d.done;
box.addEventListener('change',()=>send({done:d.id,on:box.checked},box).catch(()=>{}));
l.append(box,document.createTextNode(' '+ d.text));
li.append(l);
const meta=(d.done&&d.by?'('+ fullName(d.by)+ ') ':'')+ (d.user!==user?fullName(d.user):'')+ (d.for?' → for '+ (d.for===user?'you':fullName(d.for)):'')+ (d.where?' · '+ d.where:'');
if(meta.trim())li.append(mk('span','dim cmeta',meta));
if(d.user===user&&d.id)li.append(del('todo',d));
return li;
});
const links=((c&&c.links)||[]).filter(shows).map((k)=>({k,user}));
if(c&&!(c.links||[]).length)links.push({dim:'No links yet.'});
ssTabs.rows(linkList,links,(r)=>(r.k?'l'+ (r.k.id||r.k.url):r.dim),(r)=>(r.dim?mk('li','dim',r.dim):linkLine(r.k,r.user,true)));
const rows=[];
for(const m of ms)rows.push(['message',m]);
for(const d of(c&&c.todo)||[])rows.push(['to-do',d]);
for(const k of(c&&c.links)||[])rows.push(['link',k]);
if(NOTED.includes(scope)&&nt)for(const e of nt.notes||[])if(e&&(e.type==='note'||e.type==='like'))rows.push([e.type,e]);
if(NOTED.includes(scope)&&nt)for(const d of nt.draws||[])if(d&&d.id)rows.push(['drawing',d]);
if(ONPC){
ssTabs.text(noteAdd,nt&&nt.sel?'Note on selected take':'Note at cursor');
likeB.disabled=!(nt&&nt.sel);
ssTabs.text(noteSel,nt&&nt.sel?'Selected: a take on '+ nt.sel.track+ ', bar '+ nt.sel.bar+ '. With a time selection over it, the note covers that stretch.':'No take selected: a note goes at the edit cursor; select a take to like it.');
}
for(let i=rows.length- 1;i>=0;i--)if(!shows(rows[i][1]))rows.splice(i,1);
rows.sort((a,z)=>String(z[1].time||'').localeCompare(String(a[1].time||'')));
const all=rows.slice(0,300).map(([what,e])=>({what,e,user,links:what==='message'?barsIn(e):undefined}));
if(c&&!rows.length)all.push({dim:'Nothing here yet.'});
ssTabs.rows(allList,all,(r)=>(r.e?r.what+ (r.e.id||r.e.time):r.dim),(r)=>{
if(r.dim)return mk('li','dim',r.dim);
const{what,e}=r,li=mk('li',what==='message'&&e.user!==user&&mentions(e.text,user)?'cmention':'');
li.append(mk('span','dim cmeta',when(e.time)+ ' '),mk('span','ckind',what),document.createTextNode(' '+ (window.ssProfiles?ssProfiles.name(e.user):e.user)+ ': '));
if(what==='link')li.append(linkLine(e,user,false));
else if(what==='note'||what==='like')noteRow(li,e);
else if(what==='drawing')drawRow(li,e);
else if(r.links)ssBars.put(li,e.text,r.links,goBar);
else li.append(document.createTextNode(what==='to-do'?(e.done?'[done] ':'[ ] ')+ e.text:e.file?'a file: '+ e.file.name:e.text));
if(e.where)li.append(mk('span','dim cmeta',' ('+ e.where+ ')'));
return li;
});
}
function noteWords(e){
const at=typeof e.pos==='number'&&isFinite(e.pos)&&e.pos>=0?' (at '+ Math.floor(e.pos/ 60)+ ':'+ (e.pos%60).toFixed(1).padStart(4,'0')+ ')':'';
return(e.type==='like'?'liked a take'+ (e.track?' on '+ e.track:''):String(e.text||'')+ (e.track?' · '+ e.track:''))+ at;
}
function noteRow(li,e){
if(e.type==='note'){
const box=mk('input');
box.type='checkbox';box.checked=!!e.resolved;box.disabled=!ONPC||!e.id;
box.title=ONPC?(e.resolved?(e.done_by?'Ticked off by '+ e.done_by:'Resolved')+ '. Untick to open it again, for everyone.':'Resolved: tick it off, for everyone.'):'Tick it off in REAPER on the computer itself.';
box.setAttribute('aria-label','Resolved');
box.addEventListener('change',()=>send({resolve:e.id,on:box.checked},box).catch(()=>{}));
li.append(box,' ');
if(e.resolved)li.classList.add('cresolved');
}
if(ONPC&&e.id){
const go=mk('button','tab cgo','Go');go.type='button';
go.title='Put the edit cursor there';
go.addEventListener('click',()=>send({go:e.id},go).catch(()=>{}));
li.append(go,' ');
}
li.append(document.createTextNode(noteWords(e)));
if(e.resolved&&e.done_by)li.append(mk('span','dim cmeta',' ✓ '+ e.done_by));
}
function drawRow(li,d){
const on=typeof d.pos==='number'&&isFinite(d.pos)&&d.pos>=0;
if(ONPC&&on){
const go=mk('button','tab cgo','Go');go.type='button';
go.title='Put the edit cursor where it starts, its track in view';
go.addEventListener('click',()=>send({go_draw:d.id},go).catch(()=>{}));
li.append(go,' ');
}
li.append(document.createTextNode((d.kind==='text'?'text: '+ String(d.text||''):String(d.kind||'pen')+ ' drawing')+ (d.mixer?' on the Mixer'
:on?' (at '+ Math.floor(d.pos/ 60)+ ':'+ (d.pos%60).toFixed(1).padStart(4,'0')+ ')':'')));
}
function linkLine(k,user,full){
const li=full?mk('li'):mk('span');
if(/^https?:\/\//i.test(k.url)){
const a=mk('a','',k.title||k.url);
a.href=k.url;a.target='_blank';a.rel='noopener noreferrer';a.title=k.url;
li.append(a);
}else{
li.append(mk('span','',(k.title?k.title+ ': ':'')),mk('code','',k.url));
}
if(full){
li.append(mk('span','dim cmeta',' ('+ fullName(k.user)+ (k.where?' · '+ k.where:'')+ ')'));
if(k.user===user&&k.id)li.append(del('links',k));
}
return li;
}
addEventListener('ss-state',()=>draw(false));
addEventListener('ss-tabs',()=>draw(false));
say.addEventListener('submit',(e)=>{
e.preventDefault();
const was=input.value,text=clean(was);
atClose();
if(!text||tooLong(text))return;
const had=new Set((((convTopic()||{}).msgs)||[]).filter((m)=>m.text===text).map((m)=>m.id));
send({text,want:scope},null,{text,had,words:text,boxes:[[input,was]]})
.catch((e2)=>{if(e2.words)return;whys[key]='Not sent: couldn’t reach StudioSync. It’s still in the box.';sayWhy();});
});
todoForm.addEventListener('submit',(e)=>{
e.preventDefault();
const was=todoText.value,text=clean(was);
if(text&&!tooLong(text))send({todo:text,todofor:todoFor.value||undefined},e.submitter||todoText,{words:text,boxes:[[todoText,was]]}).catch(()=>{});
});
linkForm.addEventListener('submit',(e)=>{
e.preventDefault();
const wasT=linkTitle.value,was=linkUrl.value,title=clean(wasT),url=clean(was);
if(url&&!tooLong(title,url))send({title,url},e.submitter||linkUrl,{words:title||url,boxes:[[linkTitle,wasT],[linkUrl,was]]}).catch(()=>{});
});
const queue=[];
let busy=false;
addEventListener('dragover',(e)=>{if(e.dataTransfer&&[...e.dataTransfer.types].includes('Files'))e.preventDefault();});
addEventListener('drop',(e)=>{if(e.dataTransfer&&e.dataTransfer.files.length)e.preventDefault();});
section.addEventListener('dragover',(e)=>{
if(input.disabled||![...e.dataTransfer.types].includes('Files'))return;
e.preventDefault();
e.dataTransfer.dropEffect='copy';
section.dataset.drop='Drop to send to '+ (scope==='band'?'the whole studio':nameOf(scope).replace(/^This /,'this '));
});
section.addEventListener('dragleave',(e)=>{if(!section.contains(e.relatedTarget))delete section.dataset.drop;});
section.addEventListener('drop',(e)=>{
delete section.dataset.drop;
if(input.disabled||!e.dataTransfer.files.length)return;
e.preventDefault();
if(kind!=='msgs'){kind='msgs';layout();}
sendFiles([...e.dataTransfer.files]);
});
function sendFiles(files){
const t={sc:scope,k:key};
const x=index(),max=(x&&x.file_max)||150*1048576,exts=(x&&x.file_ext)||[];
const bad=[];
for(const f of files){
const ext=(f.name.match(/\.([A-Za-z0-9]+)$/)||[])[1];
if(!ext||(exts.length&&!exts.includes(ext.toLowerCase())))bad.push(f.name+ ': only audio, MIDI, video, pictures, PDFs, text, presets and zips (never programs)');
else if(f.size>max)bad.push(f.name+ ': over '+ Math.round(max/ 1048576)+ ' MB');
else if(!f.size)bad.push(f.name+ ': empty');
else queue.push({f,t});
}
if(bad.length)ssAsk.alert('Not sent:\n'+ bad.join('\n'));
pump();
}
function upload(f,progress){
return new Promise((res,rej)=>{
const r=new XMLHttpRequest();
r.open('POST','api/upload');
r.setRequestHeader('X-StudioSync','1');
r.setRequestHeader('Content-Type','application/octet-stream');
r.upload.onprogress=(e)=>{if(e.lengthComputable)progress(Math.round(e.loaded*100/ e.total));};
r.onload=()=>{try{const j=JSON.parse(r.responseText);if(r.status===200&&j.ok)return res(j.id);}catch(e){}rej(new Error(r.status===413?'too big for one upload':r.status===503?'the computer is busy with other uploads: send it again in a minute':'the computer said '+ r.status));};
r.onerror=()=>rej(new Error('the connection dropped'));
r.send(f);
});
}
async function pump(){
if(busy)return;
busy=true;
while(queue.length){
const{f,t}=queue.shift();
const p=Object.assign({file:f.name,pct:0},t);
const here=()=>{if(!isOpen(t.sc,t.k))throw new Error(titleOf(t.k)+ ' isn’t open now');};
const arrived=()=>{const c=ssTabs.topics[topicOf(t.sc)],u=me();return!!c&&isOpen(t.sc,t.k)&&(c.msgs||[]).some((m)=>m.user===u&&m.file&&m.file.name===f.name);};
try{
here();
pending.push(p);draw(true);
const id=await upload(f,(n)=>{p.pct=n;draw(true);});
here();
const w=await send({file:{id,name:f.name,size:f.size}},null,Object.assign({file:f.name},t));
pending=pending.filter((x)=>x!==w);
want();
const t0=Date.now(),told=()=>((ssTabs.topics.left instanceof Array&&ssTabs.topics.left)||[]).find((r)=>r.n===w.n);
const went=()=>arrived()||(told()&&(told().ok===false||!isOpen(t.sc,t.k)));
while(!went()&&Date.now()- t0<15000)await new Promise((r)=>setTimeout(r,400));
if(!arrived()&&!(told()&&told().ok)){here();throw new Error('Live sync didn’t take it (its log says why)');}
}catch(e){
await ssAsk.alert('Not sent: '+ f.name+ ': '+ (e&&e.message?e.message:e));
}
pending=pending.filter((x)=>x!==p);draw(true);
}
busy=false;
}
layout();
want();
})();
