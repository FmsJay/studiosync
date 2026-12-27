'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const tip=(el,does,why)=>{if(window.ssTip&&(does||why))ssTip(el,{does,why});return el;};
const btn=(text,does,cls)=>{const b=mk('button',cls||'',text);b.type='button';return tip(b,does);};
const act=(x,el)=>ssTabs.act('home',{lobby:x},el);
const want=()=>ssTabs.act('home',{want:true}).catch(()=>{});
const PAD=6000;
const hex=(u8)=>Array.from(u8,(x)=>x.toString(16).padStart(2,'0')).join('');
function newPad(){const b=new Uint8Array(PAD);crypto.getRandomValues(b);return hex(b);}
function unbox(box,pad){
const n=box.length/ 2,out=new Uint8Array(n);
for(let i=0;i<n;i++)out[i]=parseInt(box.substr(2*i,2),16)^parseInt(pad.substr(2*i,2),16);
return new TextDecoder().decode(out);
}
let pend=null;
function ask(what,x,el){
const id='p'+ Date.now().toString(36)+ Math.floor(Math.random()*1e6).toString(36);
pend={id,pad:newPad(),what};
x.id=id;
x.pad=pend.pad;
want();
said('Making it… waiting for REAPER on this computer.',true);
setTimeout(()=>{if(pend&&pend.id===id)said('Still waiting for REAPER on this computer. Is it open, with Syncthing running? Health shows what’s wrong.',false);},10000);
return act({[what]:x},el).catch(()=>{pend=null;said('Couldn’t reach StudioSync on this computer. Is REAPER open here?',false);});
}
const page=mk('section','sspage home people');
page.setAttribute('aria-labelledby','people-h');
const h2=mk('h2','hhello','Collaborators');
h2.id='people-h';
const saidP=mk('p','hsaid');
saidP.setAttribute('role','status');
saidP.hidden=true;
const cards=mk('div','hcards');
const topState=mk('div','htop');
const stateEl=(kind,text,later,label,onClick)=>{
const d=mk('div','state '+ kind);
d.setAttribute('role',kind==='loading'?'status':'alert');
d.append(mk('p','',text));
if(later)d.append(mk('p','later',later));
if(label){const b=mk('button','',label);b.type='button';b.addEventListener('click',onClick);d.append(b);}
return d;
};
const tsWait=mk('p','ptswait'),tsWaitWords=mk('span'),tsWaitA=mk('a','','Approve them on Tailscale’s page');
tsWait.hidden=true;
tsWaitA.target='_blank';
tsWaitA.rel='noopener noreferrer';
tip(tsWaitA,'Opens your Tailscale network’s Users page in the browser, showing who waits');
tsWait.append(tsWaitWords,tsWaitA);
page.append(h2,saidP,topState,tsWait,cards);
function card(cls,title){
const c=mk('div','hcard '+ cls),h=mk('h3','',title),body=mk('div','hbody');
c.append(h,body);
cards.append(c);
return{c,body};
}
function said(text,ok){saidP.textContent=text;saidP.className='hsaid'+ (ok?' dim':' bad');saidP.hidden=!text;}
const inv=card('pinvite','Invite someone');
const radio=(name,value,text,on)=>{const l=mk('label','htick'),r=mk('input');r.type='radio';r.name=name;r.value=value;r.checked=!!on;l.append(r,mk('span','',text));return[l,r];};
const kindRow=mk('div','prow');
const[kMemL,kMem]=radio('pkind','member','A collaborator: in the studio for good',true);
const[kGstL,kGst]=radio('pkind','guest','A studio guest with REAPER: until a day you pick');
kindRow.append(kMemL,kGstL);
const guestBox=mk('div','pguest');
guestBox.hidden=true;
const endsSel=mk('select','pends');
endsSel.setAttribute('aria-label','Their access ends');
const dateIn=mk('input','pdate');
dateIn.placeholder='or a day: YYYY-MM-DD';
dateIn.maxLength=10;
dateIn.setAttribute('aria-label','Their access ends on this day');
const[allL,allR]=radio('psee','all','Every project',true);
const[someL,someR]=radio('psee','some','Only these');
const songsBox=mk('div','psongs');
songsBox.hidden=true;
const endsRow=mk('label','prow'),seeRow=mk('div','prow');
endsRow.append(mk('span','dim','Their access ends'),endsSel,dateIn);
seeRow.append(mk('span','dim','They see'),allL,someL);
const HIDDEN='The other projects are hidden on their computer, not locked.';
const hiddenP=mk('p','dim phidden',HIDDEN);
hiddenP.hidden=true;
const noReaper=mk('p','dim','No REAPER? '),webB=btn('Make a browser guest link','Session > Who’s here: a link that opens in their browser');
webB.addEventListener('click',()=>ssTabs.go('session/here'));
noReaper.append(webB);
guestBox.append(endsRow,seeRow,songsBox,hiddenP,noReaper);
const whoRow=mk('label','prow');
const whoSel=mk('select','pwho');
for(const[v,t]of[['new','New: sets up REAPER and everything'],['has','Has StudioSync'],['both','Not sure']]){const o=mk('option','',t);o.value=v;whoSel.append(o);}
whoSel.value='both';
whoRow.append(mk('span','dim','Who is it for?'),whoSel);
const MAKE_TIP='A message to send them: install lines for someone new, a join code for someone with StudioSync';
const makeB=btn('Make the invitation',MAKE_TIP,'primary pmake');
const out=mk('div','pout');
out.hidden=true;
const outT=mk('textarea','ptext');
outT.readOnly=true;
outT.rows=8;
outT.setAttribute('aria-label','The invitation');
const copyB=btn('Copy','Puts the message on the clipboard again','pcopy');
const outNote=mk('p','dim hempty');
out.append(outNote,outT,copyB);
const tsNote=mk('p','dim hempty');
const tsLinks=mk('p','dim hempty ptslinks'),tsWords=mk('span'),tsSet=btn('','Settings > Studio: one link from Tailscale’s own page for each person','quiet');
tsSet.addEventListener('click',()=>ssTabs.go('settings/studio'));
tsLinks.append(tsWords,' ',tsSet);
inv.body.append(kindRow,guestBox,whoRow,makeB,out,tsNote,tsLinks);
const syncKind=()=>{guestBox.hidden=!kGst.checked;songsBox.hidden=hiddenP.hidden=!someR.checked;};
for(const r of[kMem,kGst,allR,someR])r.addEventListener('change',syncKind);
let made=false;
whoSel.addEventListener('change',()=>{if(made)ask('invite',{again:true,who:whoSel.value});});
makeB.addEventListener('click',()=>{
const x={kind:kGst.checked?'guest':'member',who:whoSel.value};
if(kGst.checked){
if(dateIn.value.trim())x.date=dateIn.value.trim();else x.days=Number(endsSel.value);
if(someR.checked)x.songs=[...songsBox.querySelectorAll('input:checked')].map((c)=>c.value);
}
makeB.disabled=true;
setTimeout(()=>{makeB.disabled=false;},3000);
ask('invite',x,makeB);
});
async function copy(text,b){
try{await navigator.clipboard.writeText(text);b.textContent='Copied';}catch(e){b.textContent='Select it and copy';}
setTimeout(()=>{b.textContent='Copy';},2500);
}
copyB.addEventListener('click',()=>copy(outT.value,copyB));
const lk=card('plinks','Invitation links');
lk.body.append(mk('p','dim hempty','A studiosync:// link that lets one computer in, once, within a day. Only for someone already on your Tailscale network: anyone else needs the message above.'));
const lkRow=mk('div','prow');
const lkMem=btn('Link for a collaborator','The link holds no key: it asks this computer for the invitation','plink'),lkGst=btn('Link for a guest','The link holds no key: it asks this computer for the invitation','plink');
lkMem.dataset.role='member';
lkGst.dataset.role='guest';
lkRow.append(lkMem,lkGst);
const lkOut=mk('div','pout');
lkOut.hidden=true;
const lkIn=mk('input','plinkout');
lkIn.readOnly=true;
lkIn.setAttribute('aria-label','The invite link');
const lkCopy=btn('Copy','Puts the link on the clipboard','pcopy');
lkCopy.addEventListener('click',()=>copy(lkIn.value,lkCopy));
lkOut.append(lkIn,lkCopy);
const lkTs=ssGetTs('Invite links need');
lk.body.append(lkTs,lkRow,lkOut);
for(const b of[lkMem,lkGst])b.addEventListener('click',()=>{b.disabled=true;setTimeout(()=>{b.disabled=false;},3000);ask('link',{role:b.dataset.role},b);});
const invs=card('pinvites','Invitations'),gsts=card('pguests','Guests');
const hold=(b)=>{b.disabled=true;setTimeout(()=>{b.disabled=false;},3000);};
const noInvs=mk('p','dim hempty'),il=mk('ul','hlist'),noGsts=mk('p','dim hempty','No guests in this studio.'),gl=mk('ul','hlist');
invs.body.append(noInvs,il);
gsts.body.append(noGsts,gl);
let lastL=null,lastTs=false,songsKey='';
function draw(){
const lob=ssTabs.topics.lobby;
const noTs=!!(ssTabs.topics.env||{}).ts;
if(lob===lastL&&noTs===lastTs)return;
lastL=lob;
lastTs=noTs;
if(pend&&lob&&lob.box&&lob.box.id===pend.id){
const text=unbox(String(lob.box.box||''),pend.pad);
if(pend.what==='invite'){outT.value=text;out.hidden=false;made=true;outNote.textContent='Paste it into a message to the person you’re inviting. It’s on this computer’s clipboard too.';}
else{lkIn.value=text;lkOut.hidden=false;}
pend=null;
}
if(lob&&lob.said&&lob.said.text)said(lob.said.text,lob.said.ok);else if(!pend)said('',true);
const p=lob&&lob.people;
h2.textContent=p?'Collaborators in '+ p.studio:'Collaborators';
cards.hidden=!p;
if(!p){
const off=ssTabs.engine()===false;
const k=!lob?(off?'off':'wait'):'none';
if(topState.dataset.k!==k){
topState.dataset.k=k;
topState.replaceChildren(k==='none'?stateEl('empty','You’re not in a studio yet. Join or start one on Home.',null,'Go to Home',()=>ssTabs.go('studio/overview'))
:k==='off'?stateEl('offline','Live sync isn’t running on this computer, so there’s nothing to show yet.',null,'Check Health',()=>ssTabs.go('health/checks'))
:stateEl('loading','Asking StudioSync on this computer…','Still waiting. Is REAPER open here, with StudioSync running? Health shows what’s wrong.','Open Health',()=>ssTabs.go('health/checks')));
}
return;
}
topState.dataset.k='';
topState.replaceChildren();
tsNote.textContent=p.needs_tailscale?'Joining needs no Tailscale in this studio. Still needing it: '+ p.needs_tailscale+ '.':'';
tsNote.hidden=!p.needs_tailscale;
makeB.disabled=!p.my_id;
tip(makeB,MAKE_TIP,'Waiting for Syncthing: it has to be running on this computer. Health shows whether it is.');
if(!endsSel.options.length)for(const c of p.guest_for||[]){const o=mk('option','',c.label);o.value=String(c.days);endsSel.append(o);}
if(endsSel.options.length&&!endsSel.dataset.set){endsSel.value='7';endsSel.dataset.set='1';}
const sk=(p.songs||[]).join('\u0000');
if(sk!==songsKey){
songsKey=sk;
const was=new Set([...songsBox.querySelectorAll('input:checked')].map((c)=>c.value));
songsBox.replaceChildren();
for(const s of p.songs||[]){const l=mk('label','htick'),c=mk('input');c.type='checkbox';c.value=s;c.checked=was.has(s);l.append(c,mk('span','',s));songsBox.append(l);}
if(!(p.songs||[]).length)songsBox.append(mk('p','dim hempty','No projects in this studio yet.'));
}
tsLinks.hidden=!p.may;
tsWords.textContent=p.ts_left==null?'New people can get onto your Tailscale network from the invitation too: set it up once.'
:'Each invitation takes one of your Tailscale links. '+ (p.ts_left?p.ts_left+ ' left.':'None left: new people have to be invited there by hand.');
tsSet.textContent=p.ts_left==null?'Set it up':'Add links';
const tw=p.ts_waiting||[];
tsWait.hidden=!tw.length;
tsWaitWords.textContent=(tw.length>1?tw.slice(0,-1).join(', ')+ ' and ':'')+ tw[tw.length- 1]+ (tw.length>1?' wait':' waits')+ ' for your yes to join your Tailscale network. ';
if(tw.length)tsWaitA.href=p.ts_approve;
lk.c.hidden=!(p.may&&(p.links||noTs));
lkRow.hidden=!p.links;
ssTabs.rows(il,(p.invites||[]).map((r)=>[r,p.may]),(x)=>x[0].id,([r])=>{
const li=mk('li','hline pinv');
li.dataset.id=r.id;
li.append(mk('span','',r.by+ '’s, for a '+ r.role+ (r.used?': used by '+ r.used:': open until '+ r.ends)+ (r.state?'. '+ r.state:'')));
if(!r.used&&p.may){
const b=btn('Revoke','It lets nobody in from now on','prevoke');
b.addEventListener('click',()=>{hold(b);act({revoke:r.id},b).catch(()=>{}).finally(want);});
li.append(b);
}
return li;
});
il.hidden=!(p.invites||[]).length;
ssTabs.text(noInvs,il.hidden?'No open invitations.':'Revoke one to stop it letting anyone in.');
const gs=[];
for(const g of p.guests||[]){gs.push([g,p.may,p.guest_for,seesOpen===g.device]);if(p.may&&seesOpen===g.device)gs.push([g,p.songs]);}
ssTabs.rows(gl,gs,(x)=>(x.length>2?'g':'s')+ x[0].device,(x)=>{
const g=x[0];
if(x.length===2)return seesBox(g,p);
const li=mk('li','hline pgst');
li.dataset.device=g.device;
li.append(mk('span','',g.user+ ', until '+ g.ends));
if(p.may){
const b=btn('End now','Every computer stops syncing with theirs within a minute','danger pend');
b.addEventListener('click',()=>{
ssAsk.confirm('Every computer stops syncing with theirs within a minute, in every studio of yours they’re a guest in, and Tailscale lets them go too. Their copy stays with them.',
{title:'End '+ g.user+ '’s time as a guest?',yes:'End guest access',danger:true}).then((yes)=>{
if(!yes)return;
hold(b);act({guest_end:g.device,sure:true},b).catch(()=>{}).finally(want);
});
});
li.append(...guestMore(g,p),b);
}
return li;
});
gl.hidden=!gs.length;
noGsts.hidden=!gl.hidden;
}
let seesOpen=null,seesDraft=null;
function guestMore(g,p){
const longer=mk('select','plonger');
longer.setAttribute('aria-label','Give '+ g.user+ ' longer');
tip(longer,'Their time as a guest goes on this much longer');
longer.append(Object.assign(mk('option','','Longer…'),{value:''}),...(p.guest_for||[]).map((c)=>Object.assign(mk('option','','+ '+ c.label),{value:String(c.days)})));
longer.addEventListener('change',()=>{
if(!longer.value)return;
hold(longer);act({guest_longer:{device:g.device,days:Number(longer.value)}},longer).catch(()=>{}).finally(want);
longer.value='';
});
const proj=btn('Projects…','Every project, or only those you tick: the others stay hidden on their computer','pgproj');
proj.setAttribute('aria-expanded',String(seesOpen===g.device));
proj.addEventListener('click',()=>{seesOpen=seesOpen===g.device?null:g.device;seesDraft=null;lastL=null;draw();});
return[longer,proj];
}
function seesBox(g,p){
if(!seesDraft)seesDraft={all:!g.sees,set:new Set(g.sees||[])};
const d=seesDraft,box=mk('li','hline pgsees');
const[aL,aR]=radio('psees-'+ g.device,'all','Every project',d.all),[sL,sR]=radio('psees-'+ g.device,'some','Only these',!d.all);
const ticks=mk('div','psongs');
ticks.hidden=d.all;
for(const s of p.songs||[]){
const l=mk('label','htick'),c=mk('input');c.type='checkbox';c.value=s;c.checked=d.set.has(s);
c.addEventListener('change',()=>{if(c.checked)d.set.add(s);else d.set.delete(s);});
l.append(c,mk('span','',s));ticks.append(l);
}
const hid=mk('p','dim phidden',HIDDEN);
hid.hidden=d.all;
for(const r of[aR,sR])r.addEventListener('change',()=>{d.all=aR.checked;ticks.hidden=hid.hidden=d.all;});
const save=btn('Save','Their computer shows only these from now on','primary pgsave');
save.addEventListener('click',()=>{
hold(save);
act({guest_songs:d.all?{device:g.device,all:true}:{device:g.device,songs:[...d.set].filter((s)=>(p.songs||[]).includes(s))}},save)
.then(()=>{seesOpen=null;seesDraft=null;lastL=null;draw();}).catch(()=>{}).finally(want);
});
box.append(aL,sL,ticks,hid,save);
return box;
}
let shown=false,timer=0;
ssTabs.sub('studio','people','Collaborators',page,(on)=>{
shown=on;
clearInterval(timer);
if(on){want();timer=setInterval(want,10000);lastL=null;draw();}
},{envs:['reaper','local']});
addEventListener('ss-state',()=>{if(shown||pend)draw();});
addEventListener('ss-tabs',()=>{if(shown)draw();});
window.ssPeople={unbox};
})();
