'use strict';
(()=>{
const here=document.getElementById('here');
if(!here||!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const box=mk('div','gbox');
box.hidden=true;
const h=mk('h3','','Browser guests');
const form=mk('form');
const name=mk('input');
name.maxLength=32;name.placeholder='Their name';name.setAttribute('aria-label','Guest’s name');
const make=mk('button','','Make a guest link');
make.type='submit';
const makeP=mk('button','','Make a public link');
makeP.type='button';
makeP.hidden=true;
ssTip(makeP,{does:'For someone without Tailscale: it works over the open internet'});
form.append(name,make,makeP);
const note=mk('p','dim small','For someone without REAPER: they hear you, play along and record from a browser. The link works once.');
const peopleB=mk('button','','Invite collaborators');
peopleB.type='button';peopleB.title='Studio > Collaborators';
peopleB.addEventListener('click',()=>ssTabs.go('studio/people'));
const other=mk('p','dim small','They have REAPER? ');
other.append(peopleB);
const last=mk('p','small');
const ul=mk('ul');
const getTs=mk('div');
getTs.append(ssGetTs('Browser guests need'));
box.append(h,note,other,getTs,form,last,ul);
document.getElementById('heremore').append(box);
const act=(o)=>ssTabs.act('guestweb',o).catch(()=>{last.textContent='Couldn’t reach Live sync.';});
form.addEventListener('submit',(e)=>{e.preventDefault();if(name.value.trim())act({make:{name:name.value.trim()}});name.value='';});
makeP.addEventListener('click',async()=>{
const t=ssTabs.topics.guestweb||{},who=name.value.trim();
const project=ssAsk.project();
if(!who)return name.focus();
if(!t.public_on){
if(!(await ssAsk.confirm((t.warning||'Public links open this computer to the internet.')+ '\n\nTurn Public links on and make this guest link?',{yes:'Turn on and make the link'})))return;
ssTabs.act('audience',{public:{on:true,sure:true},...project},makeP).catch(()=>{});
}
act({make:{name:who,public:true},...project});
name.value='';
});
const levels={};
function draw(){
const t=ssTabs.topics.guestweb;
box.hidden=!t;
if(!t)return;
form.hidden=note.hidden=getTs.hidden=!t.may;
makeP.hidden=!t.owner;
last.textContent=t.last?t.last.text:'';
last.className='small'+ (t.last&&t.last.bad?' bad':'');
const focused=document.activeElement&&ul.contains(document.activeElement)?document.activeElement.dataset.gid:null;
if(focused)return;
ul.replaceChildren();
for(const g of t.guests||[]){
const li=mk('li');
const state=g.live?'live':g.joined?'joined, not live':'hasn’t opened the link yet';
li.append(mk('b','',g.name),mk('span','dim',' · '+ (g.pub?'public · ':'')+ state+ (g.here?'':' · paused until '+ g.song+ (g.room!=='main'?' / '+ g.room:'')+ ' is in front')));
if(g.link){
const inp=mk('input','glink');
inp.readOnly=true;inp.value=g.link;inp.setAttribute('aria-label','Guest link for '+ g.name);
const copy=mk('button','','Copy');
copy.type='button';
copy.addEventListener('click',()=>{inp.select();(navigator.clipboard?navigator.clipboard.writeText(g.link):Promise.reject()).then(()=>{copy.textContent='Copied';}).catch(()=>document.execCommand&&document.execCommand('copy'));});
li.append(inp,copy);
}
const row=mk('div','gbtns');
const m=mk('meter');
m.min=0;m.max=1;m.value=Math.min(1,g.peak||0);m.title='Their level here';
const vol=mk('input');
vol.type='range';vol.min=0;vol.max=2;vol.step=0.01;vol.value=levels[g.gid]!=null?levels[g.gid]:(g.gain!=null?g.gain:1);
vol.dataset.gid=g.gid;vol.setAttribute('aria-label',g.name+ '’s volume here');
vol.addEventListener('change',()=>{levels[g.gid]=Number(vol.value);act({gain:{gid:g.gid,v:Number(vol.value)}});vol.blur();});
row.append(m,vol);
if(t.may){
const end=mk('button','','End');
end.type='button';
end.addEventListener('click',()=>{
const project=ssAsk.project();
ssAsk.confirm('End '+ g.name+ '’s session now? Their link stops working.',{yes:'End their session',danger:true}).then((yes)=>{if(yes)act({kick:g.gid,...project});});
});
row.append(end);
}
li.append(row);
if(g.live&&(g.under||g.drops))li.append(mk('div','dim small','Their sound has broken up '+ ((g.under||0)+ (g.drops||0))+ '×'));
ul.append(li);
}
}
addEventListener('ss-state',draw);
addEventListener('ss-tabs',draw);
draw();
})();
