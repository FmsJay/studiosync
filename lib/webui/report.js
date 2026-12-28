'use strict';
window.ssReport=(()=>{
const REPO='https://github.com/FmsJay/studiosync',KEY='ss-report';
const URL_MAX=7000,MAIL_MAX=1800;
const KINDS={
bug:{pick:'Report a bug',tag:'[Bug] ',label:'bug',ask:'What happened, and what did you expect? The steps that make it happen again help most.'},
feature:{pick:'Request a feature',tag:'[Feature] ',label:'enhancement',ask:'What should it do, and what would you use it for?'},
};
const mk=(tag,cls,words)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(words!=null)e.textContent=words;return e;};
const button=(words,cls)=>{const b=mk('button',cls||'',words);b.type='button';return b;};
const topics=()=>(window.ssTabs&&ssTabs.topics)||{};
const PLAIN=/^(main|open|you|me|everyone|someone|nobody|driver|owner|admin|member|guest|none|\d+)$/i;
const NAMES=new Set(['studio','song','project','computer','user','me','who','by','driver','parent_driver','from','used','host','room','folder','drive','cur','prev','next']);
const NAMED=new Set(['env','home','rooms','lobby','session','setlist','profiles','people']);
function names(){
const out=new Set();
const add=(v)=>{for(const s of[v,v.replace(/\.rpp$/i,'')])if(s.trim().length>1&&s.length<=200&&!PLAIN.test(s.trim()))out.add(s.trim());};
const walk=(o,named)=>{
if(Array.isArray(o)){for(const x of o)if(typeof x==='object')walk(x,named);return;}
for(const k in o||{}){
const v=o[k];
if(typeof v==='string'){if(NAMES.has(k)||(named&&k==='name'))add(v);}else if(v&&typeof v==='object')walk(v,named||k==='people');
}
};
const T=topics();
for(const t in T)if(T[t]&&typeof T[t]==='object')walk(T[t],NAMED.has(t));
return[...out].sort((a,b)=>b.length- a.length);
}
function clean(text){
let s=String(text)
.replace(/[^\s<>"“”(]+@[^\s<>"“”)]+/g,'(address)')
.replace(/\b[a-z][a-z0-9+.-]{1,20}:\/\/\S+|\bwww\.\S+/gi,'(link)')
.replace(/(^|[^A-Za-z])[A-Za-z]:[\\/][^\n"“”<>|]*/g,'$1(folder)')
.replace(/\\\\[^\n"“”<>|]+/g,'(folder)')
.replace(/(^|[\s("“'])(?:~|\/(?:home|Users|Volumes|mnt|media|tmp|var|opt|private|data|storage|sdcard)\b)\/[^\n"“”]*/g,'$1(folder)')
.replace(/\b(?:[\w-]+\.)+(?:net|com|org|io|app|me|local|dev|ca|uk)\b(?:[:/]\S*)?/gi,'(address)')
.replace(/\b\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?\b|\b(?:[0-9a-f]{0,4}:){3,7}[0-9a-f]{1,4}\b/gi,'(address)')
.replace(/\bstudiosync-\S+/gi,'(code)')
.replace(/\b(?=[\w-]*\d)[\w-]{16,}|\b(?=[A-Z0-9-]*\d)[A-Z0-9]{3,}(?:-[A-Z0-9]{3,})+\b/g,'(code)')
.replace(/\+?\d[\d ()-]{8,}\d/g,'(number)');
const esc=(n)=>n.replace(/[.*+?^${}()|[\]\\]/g,'\\$&'),all=names();
for(const[list,flags]of[[all.filter((n)=>n.length>3),'giu'],[all.filter((n)=>n.length<=3),'gu']]){
if(list.length)s=s.replace(new RegExp('(^|[^\\p{L}\\p{N}])(?:'+ list.map(esc).join('|')+ ')(?![\\p{L}\\p{N}])',flags),'$1(name)');
}
return s;
}
const cleanError=(s)=>clean(String(s).replace(/“[^”]*”|"[^"]*"/g,'“(name)”')).slice(0,500);
const LEVEL={red:'needs fixing',yellow:'worth a look',grey:'for information'};
function facts(route){
const h=topics().health||{},r=h.report||{},E=window.ssEnv||{};
const out=['- Page: '+ route+ ', '+ innerWidth+ ' × '+ innerHeight+ ', '+ (E.where==='reaper'?'in REAPER':E.where==='local'?'a browser on the same computer':'another device')];
out.push(...(r.system||['StudioSync '+ (h.ver||'(version not known here)')]).map((l)=>'- '+ l));
if(h.ext)out.push('- Extension '+ h.ext);
out.push('- Browser: '+ navigator.userAgent.replace(/^Mozilla\/5\.0 /,''));
if(h.rows){
const bad=h.rows.filter((x)=>!x.ok).map((x)=>(/^[a-z]+/i.exec(x.id)||['?'])[0]+ ' '+ (LEVEL[x.level]||'worth a look'));
out.push('- Health: '+ (bad.length?bad.join(', ')+ '; ':'')+ (h.rows.length- bad.length)+ ' fine');
}
return out.join('\n');
}
let own=null;
function ownWords(){
own=own||Promise.all([location.pathname,...[...document.scripts].map((s)=>s.src).filter(Boolean)].map((u)=>fetch(u).then((r)=>(r.ok?r.text():''),()=>''))).then((t)=>t.join('\n'));
return own;
}
async function picture(){
const words=await ownWords(),known=new Set(names()),seen=new Map(),W=innerWidth,H=innerHeight;
const mine=(t)=>!known.has(t)&&["'"+ t+ "'",'>'+ t+ '<','"'+ t+ '"'].some((x)=>words.includes(x));
const mask=(s)=>{
const t=s.trim();
if(!t)return s;
if(!seen.has(t))seen.set(t,mine(t));
return seen.get(t)?s:s.replace(/[\p{L}\p{N}]/gu,'•');
};
const root=document.documentElement,copy=root.cloneNode(true);
const from=root.querySelectorAll('*'),to=copy.querySelectorAll('*');
from.forEach((el,i)=>{
const c=to[i],tag=el.localName;
if(/^(script|link|style|meta|title|iframe|audio|dialog|template)$/.test(tag)||el.classList.contains('sstip')){c.remove();return;}
if(el.scrollTop&&c.firstElementChild)c.firstElementChild.style.marginTop=-el.scrollTop+ 'px';
if(tag==='canvas'||tag==='img'||tag==='video'){
const im=mk('img',el.className);
im.style.cssText=el.style.cssText;
im.style.width=el.clientWidth+ 'px';
im.style.height=el.clientHeight+ 'px';
if(tag==='canvas'&&el.width&&el.height){
const s=mk('canvas');
s.width=Math.max(1,Math.round(el.clientWidth/ 10));
s.height=Math.max(1,Math.round(el.clientHeight/ 10));
s.getContext('2d').drawImage(el,0,0,s.width,s.height);
im.src=s.toDataURL();
}
c.replaceWith(im);
}else if(tag==='input'){
if(/^(checkbox|radio)$/.test(el.type))c.toggleAttribute('checked',el.checked);
else c.setAttribute('value',el.type==='range'?el.value:mask(el.value));
if(el.placeholder)c.setAttribute('placeholder',mask(el.placeholder));
}else if(tag==='textarea')c.textContent=mask(el.value);
else if(tag==='option')c.toggleAttribute('selected',el.selected);
});
const walk=document.createTreeWalker(copy,NodeFilter.SHOW_TEXT);
while(walk.nextNode())walk.currentNode.data=mask(walk.currentNode.data);
copy.classList.add('sspic');
copy.dataset.theme=root.dataset.theme||(matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light');
const css=[...document.styleSheets].map((s)=>{try{return[...s.cssRules].map((r)=>r.cssText).join('\n');}catch(e){return'';}}).join('\n');
copy.querySelector('head').replaceChildren(mk('style','',css.replace(/:root\b/g,'.sspic')
+ '\n.sspic{display:block;width:'+ W+ 'px;height:'+ H+ 'px;overflow:hidden}*{animation:none!important;transition:none!important}'));
const svg='<svg xmlns="http://www.w3.org/2000/svg" width="'+ W+ '" height="'+ H+ '"><foreignObject width="'+ W+ '" height="'+ H+ '">'
+ new XMLSerializer().serializeToString(copy)+ '</foreignObject></svg>';
const im=new Image();
im.src='data:image/svg+xml;charset=utf-8,'+ encodeURIComponent(svg);
await im.decode();
const cv=mk('canvas');
cv.width=W;
cv.height=H;
const g=cv.getContext('2d');
g.fillStyle=getComputedStyle(document.body).backgroundColor;
g.fillRect(0,0,W,H);
g.drawImage(im,0,0);
cv.toDataURL();
return cv;
}
let open=null,n=0;
const draft=()=>{try{return JSON.parse(localStorage.getItem(KEY))||{};}catch(e){return{};}};
function form(kind,o){
const E=window.ssEnv||{},route=window.ssTabs?ssTabs.route():'studio',d=draft();
if(open)return;
let shot=null;
const box=open=mk('dialog','ssask ssreport'),id='ssreport'+ (++n);
const h=mk('h2','');
h.id=id;
box.setAttribute('aria-labelledby',id);
const seg=mk('div','seg'),kinds={};
seg.setAttribute('role','group');
seg.setAttribute('aria-label','Kind');
for(const k in KINDS){
kinds[k]=button(KINDS[k].pick);
kinds[k].addEventListener('click',()=>{d.kind=k;draw();ta.focus();});
seg.append(kinds[k]);
}
const ta=mk('textarea','rpbody');
ta.rows=6;
ta.maxLength=6000;
ta.value=d.text||'';
if(o.error){
const line='StudioSync said: “'+ cleanError(o.error)+ '”';
if(!ta.value.includes(line))ta.value=(ta.value.trim()?ta.value.trim()+ '\n\n':'')+ line+ '\n';
}
const tick=(cls,words)=>{const l=mk('label','pfield '+ cls),i=mk('input');i.type='checkbox';l.append(i,document.createTextNode(' '+ words));return[l,i];};
const[factsL,factsI]=tick('rpfacts','Add versions and Health’s checks');
const[picL,picI]=tick('rppic','Make a picture of this page, with names and texts blanked');
factsI.checked=d.facts!==false;
const see=mk('details','rpsee'),pre=mk('pre',''),im=mk('img','rpshot'),picRow=mk('div','rppicrow');
see.open=true;
see.append(mk('summary','','What’s sent'),pre,mk('p','dim','Names StudioSync knows, folders, addresses and codes are taken out. Something left? Change your words above.'));
const canCopyPic=window.ClipboardItem&&isSecureContext&&navigator.clipboard;
const picB=button(canCopyPic?'Copy picture':'Save picture','rpcopypic');
picRow.append(picB,mk('span','dim','Add it to your email or the GitHub page yourself.'));
const said=mk('p','rpsaid');
said.setAttribute('role','status');
const row=mk('div','ssaskbtns'),again=button('Start again','quiet rpagain'),close=button('Close','ssaskno'),copyB=button('Copy','rpcopy');
const link=(words,cls)=>{const a=mk('a','btn '+ cls,words);a.target='_blank';a.rel='noopener noreferrer';return a;};
const mail=link('Email it','rpmail'),hub=link('Post it on GitHub','rphub'),saveB=button('Save in the studio’s folder','rpsave');
const other=mk('details','rpother'),who=mk('p','dim rpwho'),saveRow=mk('div','rppicrow'),copyRow=mk('div','rppicrow');
copyRow.append(copyB,mk('span','dim','What’s sent, to paste anywhere.'));
saveRow.append(saveB,mk('span','dim','Everyone in your studio can read that file. StudioSync’s makers don’t get it.'));
other.append(mk('summary','','Other ways'),copyRow,picL,picRow,im,saveRow);
row.append(again,close,hub,mail);
box.append(h,seg,ta,factsL,see,other,who,said,row);
const parts=()=>{
const K=KINDS[d.kind],text=clean(ta.value.trim()),first=(text.split('\n').find((l)=>l.trim())||'').trim();
return{title:K.tag+ (first.length>80?first.slice(0,79)+ '…':first),body:text+ (factsI.checked?'\n\n'+ facts(route):''),label:K.label};
};
const fit=(make,body,max)=>{
let u=make(body);
for(let cut=body.length;u.length>max&&cut>0;){cut=Math.floor(cut*0.8);u=make(body.slice(0,cut).replace(/[\uD800-\uDBFF]$/,'')+ '\n\n(cut short: press Copy in StudioSync and paste the rest here)');}
return u;
};
function draw(){
const K=KINDS[d.kind],p=parts(),q=encodeURIComponent,email=((topics().health||{}).report||{}).email;
h.textContent=K.pick;
for(const k in kinds)kinds[k].setAttribute('aria-pressed',String(k===d.kind));
ta.placeholder=K.ask;
ta.setAttribute('aria-label',d.kind==='bug'?'What happened':'What you’d like');
pre.textContent=p.title+ '\n\n'+ p.body;
hub.href=fit((b)=>REPO+ '/issues/new?title='+ q(p.title)+ '&labels='+ q(p.label)+ '&body='+ q(b),p.body,URL_MAX);
mail.hidden=!email;
mail.classList.toggle('primary',!!email);
hub.classList.toggle('primary',!email);
who.textContent='GitHub’s page is public and needs a free account.'+ (email?' An email goes to StudioSync’s makers.':'');
if(email)mail.href=fit((b)=>'mailto:'+ email+ '?subject='+ q('StudioSync: '+ p.title)+ '&body='+ q(b),p.body,MAIL_MAX);
picRow.hidden=im.hidden=!shot;
again.hidden=!ta.value;
saveRow.hidden=E.where==='remote'||!topics().health||topics().health.noproject===true;
d.text=ta.value;
d.facts=factsI.checked;
try{if(d.text)localStorage.setItem(KEY,JSON.stringify({kind:d.kind,text:d.text,facts:d.facts}));else localStorage.removeItem(KEY);}catch(e){}
}
const empty=(e)=>{if(ta.value.trim())return false;if(e)e.preventDefault();said.textContent='Write a few words first.';ta.focus();return true;};
async function copyText(text){
try{if(!isSecureContext)throw 0;await navigator.clipboard.writeText(text);return true;}catch(e){
const t=mk('textarea');
t.value=text;
box.append(t);
t.select();
const ok=document.execCommand('copy');
t.remove();
return ok;
}
}
ta.addEventListener('input',()=>{said.textContent='';draw();});
factsI.addEventListener('change',draw);
picI.addEventListener('change',async()=>{
shot=null;
draw();
if(!picI.checked)return;
picI.disabled=true;
try{
shot=await picture();
im.src=shot.toDataURL();
im.alt='The page as it would be sent, names and texts blanked';
}catch(e){
picI.checked=false;
said.textContent='This browser can’t make the picture. A screenshot of your own works too: look what’s in it before you send it.';
}
picI.disabled=false;
draw();
});
picB.addEventListener('click',()=>{
if(!canCopyPic){const a=mk('a');a.href=shot.toDataURL();a.download='studiosync-page.png';a.click();return;}
navigator.clipboard.write([new ClipboardItem({'image/png':new Promise((res)=>shot.toBlob(res))})])
.then(()=>{said.textContent='Picture copied.';},()=>{said.textContent='The browser didn’t let it be copied: right-click the picture and copy it there.';});
});
copyB.addEventListener('click',async()=>{if(empty())return;const p=parts();said.textContent=(await copyText(p.title+ '\n\n'+ p.body))?'Copied.':'Not copied: select the text under What’s sent.';});
for(const a of[mail,hub])a.addEventListener('click',(e)=>{if(!empty(e))said.textContent=a===hub?'Send it on GitHub’s page. What you wrote stays here until Start again.':'Send it from your mail app. What you wrote stays here until Start again.';});
let wait=null;
saveB.addEventListener('click',()=>{
if(empty())return;
const p=parts();
wait=(topics().health||{}).said_n||0;
said.textContent='Saving…';
ssTabs.act('health',{feedback:{kind:d.kind,subject:p.title.replace(KINDS[d.kind].tag,''),body:p.body}}).catch(()=>{wait=null;said.textContent='Not saved: Live sync didn’t answer. What you wrote is still here.';});
});
const onState=()=>{
const x=topics().health||{};
if(wait===null||(x.said_n||0)===wait)return;
wait=null;
said.textContent=x.said||'';
};
addEventListener('ss-state',onState);
again.addEventListener('click',()=>{ta.value='';said.textContent='';draw();ta.focus();});
const done=()=>{removeEventListener('ss-state',onState);open=null;box.close();box.remove();};
close.addEventListener('click',done);
box.addEventListener('keydown',(e)=>{e.stopPropagation();if(e.key==='Escape'){e.preventDefault();done();}});
box.addEventListener('click',(e)=>e.stopPropagation());
box.addEventListener('pointerdown',(e)=>e.stopPropagation());
box.addEventListener('cancel',(e)=>{e.preventDefault();done();});
d.kind=KINDS[kind]?kind:KINDS[d.kind]?d.kind:'bug';
draw();
document.body.append(box);
box.showModal();
ta.focus();
if(E.reaper&&E.send)E.send('win:focus');
}
const more=document.getElementById('ssmenu'),E0=window.ssEnv||{};
if(more&&!E0.pop){
const b=button('','ssfeedback'),TOLD='ss-feedback-told';
b.append(ssIcon('feedback'),mk('span','','Feedback'));
b.title='Report a bug or request a feature';
b.setAttribute('aria-label','Feedback');
more.before(b);
ssShell.fold(b,'Feedback…');
let told=false;
try{told=!!localStorage.getItem(TOLD);}catch(e){}
let note=null;
const seen=()=>{
told=true;
try{localStorage.setItem(TOLD,'1');}catch(e){}
if(note){removeEventListener('resize',place);note.remove();note=null;}
};
const place=()=>{
if(!note)return;
const r=(b.getClientRects().length?b:more).getBoundingClientRect(),mid=r.left+ r.width/ 2,w=note.offsetWidth;
const left=Math.max(8,Math.min(mid- w/ 2,innerWidth- w- 8));
note.style.left=left+ 'px';
note.style.top=r.bottom+ 10+ 'px';
note.style.setProperty('--at',mid- left+ 'px');
};
b.addEventListener('click',()=>{seen();form('',{});});
if(!told&&E0.where!=='remote')addEventListener('ss-state',()=>setTimeout(()=>{
if(told)return;
const ok=button('Got it','primary');
note=mk('div','ssfbnote');
note.setAttribute('role','status');
note.append(mk('strong','','StudioSync is new'),mk('p','','Found a bug, or missing a feature? Tell us here.'),ok);
ok.addEventListener('click',seen);
document.body.append(note);
place();
addEventListener('resize',place);
new ResizeObserver(place).observe(note);
},800),{once:true});
}
const asked=(hash)=>{const m=/^#?\/?health\/(bug|feature)$/.exec(hash);return m&&m[1];};
let navSeen=null;
addEventListener('ss-state',()=>{
const v=topics().nav,E=window.ssEnv||{};
if(!v||v.id===navSeen)return;
navSeen=v.id;
if(E.where==='reaper'&&!E.pop&&v.page==='health'&&KINDS[v.sub]&&Math.abs(Date.now()/ 1000- v.at)<=5)form(v.sub,{});
});
const first=asked(location.hash);
if(first)addEventListener('load',()=>form(first,{}));
addEventListener('hashchange',(e)=>{const k=asked(new URL(e.newURL).hash);if(k)form(k,{});});
return Object.assign((kind,o)=>form(kind,o||{}),{clean,picture,support:()=>window.open('https://ko-fi.com/fmsjay','_blank','noopener')});
})();
