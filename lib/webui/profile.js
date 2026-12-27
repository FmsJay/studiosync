'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const PIC_MAX=9800;
let P=null,rev=0;
const people=()=>(P&&P.people)||{};
function initials(s){
const w=String(s||'?').trim().split(/\s+/).filter(Boolean);
return((w[0]||'?')[0]+ (w.length>1?w[w.length- 1][0]:'')).toUpperCase();
}
const bare=(u)=>{const p=people()[u];return(p&&p.name)||u;};
const personOf=(u)=>(people()[u]||{}).person||u;
const name=(u)=>{const n=bare(u);return n!==u&&Object.keys(people()).some((o)=>bare(o)===n&&personOf(o)!==personOf(u))?n+ ' ('+ u+ ')':n;};
const names=(us)=>{const all=us.map(name);return all.map((n,i)=>(n!==us[i]&&all.indexOf(n)!==all.lastIndexOf(n)?n+ ' ('+ us[i]+ ')':n));};
const colour=(u)=>{const p=people()[u];return(p&&p.colour)||null;};
const lum=(h)=>{const m=/^#?([0-9a-f]{6})$/i.exec(h||'');if(!m)return null;
return[0,2,4].map((i)=>parseInt(m[1].slice(i,i+ 2),16)/ 255).map((x)=>(x<=0.03928?x/ 12.92:((x+ 0.055)/ 1.055)**2.4))
.reduce((a,x,i)=>a+ x*[0.2126,0.7152,0.0722][i],0);};
const ink=(a,c)=>{const L=lum(c);if(L==null)return;a.style.setProperty('--avc',c);a.style.color=(L+ 0.05)/ 0.05>1.05/ (L+ 0.05)?'#1c1c1e':'#fff';};
function avatar(u,px){
const p=people()[u]||{};
const a=mk('span','av');
a.dataset.avKey=u+ '|'+ (p.pic?p.pic.length+ p.pic.slice(-24):'')+ '|'+ (p.colour||'')+ '|'+ (p.name||'');
if(px){a.style.width=a.style.height=px+ 'px';a.style.fontSize=Math.max(12,Math.round(px*0.42))+ 'px';}
if(p.colour)ink(a,p.colour);
if(p.pic&&/^data:image\/(png|jpeg);base64,[A-Za-z0-9+/=]+$/.test(p.pic)){
const i=mk('img');
i.src=p.pic;i.alt='';i.decoding='async';
a.append(i);
}else a.textContent=initials(p.name||u);
a.setAttribute('aria-hidden','true');
a.title=name(u);
return a;
}
function decorate(root){
const list=root.matches&&root.matches('[data-av-user]')?[root]:[];
if(root.querySelectorAll)list.push(...root.querySelectorAll('[data-av-user]'));
for(const e of list){
const u=e.dataset.avUser,first=e.firstElementChild;
const fresh=avatar(u,Number(e.dataset.avSize)||0);
if(first&&first.classList.contains('av')){if(first.dataset.avKey!==fresh.dataset.avKey)first.replaceWith(fresh);}
else e.prepend(fresh);
}
}
new MutationObserver((ms)=>{
for(const m of ms)for(const n of m.addedNodes)if(n.nodeType===1&&!n.classList.contains('av'))decorate(n);
}).observe(document.body,{childList:true,subtree:true});
function take(){
const p=ssTabs.topics.profiles;
if(!p||p===P)return;
P=p;
rev++;
decorate(document.body);
dispatchEvent(new CustomEvent('ss-profiles'));
if(P.reply&&pendingId&&P.reply.id===pendingId){pendingId=null;said(P.reply.ok?'Saved.':'Not saved: '+ (P.reply.why||'refused'),!P.reply.ok);if(P.reply.ok)setTimeout(()=>dlg.open&&dlg.close(),700);}
}
addEventListener('ss-state',take);
addEventListener('ss-tabs',take);
const dlg=mk('dialog','pfdlg');
dlg.setAttribute('aria-labelledby','pfdlg-h');
dlg.innerHTML='<form method="dialog" class="pfform">'+
'<h2 id="pfdlg-h">Your profile</h2>'+
'<div class="pfrow1"><span class="pfprev"></span><div class="pfpick">'+
'<label class="pfbtn">Choose a picture<input type="file" accept="image/png,image/jpeg" hidden></label>'+
'<button type="button" class="pfnopic">No picture</button>'+
'<p class="dim pfnote">PNG or JPEG. Cropped square and made small here; everyone in the studio sees it.</p></div></div>'+
'<label class="pffield2">Display name <input class="pfname" maxlength="40" autocomplete="off" placeholder="as the others know you"></label>'+
'<div class="pffield2">Colour <input type="color" class="pfcol" aria-label="Your colour"> <button type="button" class="pfcoldef">Default</button>'+
'<span class="dim pfnote">yours in every studio: drawings, chat and here</span></div>'+
'<p class="pfsaid" role="status"></p>'+
'<div class="pfacts"><button type="button" class="pfcancel">Cancel</button><button type="submit" class="pfsave">Save</button></div>'+
'</form>';
document.body.append(dlg);
const q=(s)=>dlg.querySelector(s);
const prev=q('.pfprev'),file=q('input[type=file]'),nameIn=q('.pfname'),col=q('.pfcol'),saidEl=q('.pfsaid');
let pic=undefined,colDefault=false,pendingId=null,me=null;
function said(t,bad){saidEl.textContent=t||'';saidEl.classList.toggle('bad',!!bad);}
function preview(){
prev.replaceChildren();
const a=avatar(me,72);
if(pic===''){a.replaceChildren();a.textContent=initials(nameIn.value||me);}
else if(pic){a.replaceChildren();const i=mk('img');i.src=pic;i.alt='';a.append(i);}
ink(a,col.value);
prev.append(a);
}
function edit(){
me=(P&&P.me)||null;
if(!me){const p=ssTabs.topics.presence;const x=p&&(p.people||[]).find((y)=>y.me);me=x?x.user:null;}
if(!me)return;
const p=people()[me]||{};
nameIn.value=p.name||'';
col.value=p.colour||'#d9822b';
pic=undefined;colDefault=false;file.value='';said('');
preview();
if(dlg.showModal)dlg.showModal();else dlg.setAttribute('open','');
nameIn.focus();
}
function encode(f){
return new Promise((res,rej)=>{
if(!/^image\/(png|jpeg)$/.test(f.type))return rej(new Error('only PNG or JPEG pictures'));
if(f.size>20*1024*1024)return rej(new Error('that file is too big'));
const fr=new FileReader();
fr.onerror=()=>rej(new Error('that file couldn’t be read'));
fr.onload=()=>{
const img=new Image();
img.onerror=()=>rej(new Error('that isn’t a picture this browser can read'));
img.onload=()=>{
const c=document.createElement('canvas'),N=96;
c.width=c.height=N;
const s=Math.min(img.naturalWidth,img.naturalHeight);
const g=c.getContext('2d');
g.fillStyle='#ffffff';g.fillRect(0,0,N,N);
g.drawImage(img,(img.naturalWidth- s)/ 2,(img.naturalHeight- s)/ 2,s,s,0,0,N,N);
for(let qy=0.86;qy>0.25;qy-=0.1){
const u=c.toDataURL('image/jpeg',qy);
if((u.length- u.indexOf(',')- 1)*3/ 4<=PIC_MAX)return res(u);
}
rej(new Error('that picture couldn’t be made small enough'));
};
img.src=fr.result;
};
fr.readAsDataURL(f);
});
}
file.addEventListener('change',()=>{
const f=file.files&&file.files[0];
if(!f)return;
said('Making it small…');
encode(f).then((u)=>{pic=u;said('');preview();}).catch((e)=>{said('Not used: '+ e.message,true);file.value='';});
});
q('.pfnopic').addEventListener('click',()=>{pic='';file.value='';preview();});
col.addEventListener('input',()=>{colDefault=false;preview();});
q('.pfcoldef').addEventListener('click',()=>{colDefault=true;said('Back to your default colour when you save.');});
nameIn.addEventListener('input',preview);
q('.pfcancel').addEventListener('click',()=>dlg.close());
q('.pfform').addEventListener('submit',(e)=>{
e.preventDefault();
const p=people()[me]||{};
const o={id:'p'+ Date.now().toString(36)};
const n=nameIn.value.trim();
if(n!==(p.name||''))o.name=n;
if(colDefault)o.colour='';
else if(col.value.toLowerCase()!==(p.colour||'').toLowerCase())o.colour=col.value.toLowerCase();
if(pic!==undefined)o.pic=pic;
if(Object.keys(o).length===1){dlg.close();return;}
pendingId=o.id;
said('Saving…');
ssTabs.act('profile',o).catch(()=>{pendingId=null;said('Couldn’t reach Live sync.',true);});
});
window.ssProfiles={rev:()=>rev,avatar,name,names,bare,colour,edit,decorate,initials};
take();
})();
