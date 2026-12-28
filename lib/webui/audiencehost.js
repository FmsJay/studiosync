'use strict';
(()=>{
const here=document.getElementById('here');
if(!here||!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const btn=(text,fn)=>{const b=mk('button','',text);b.type='button';b.addEventListener('click',fn);return b;};
const box=mk('div','gbox abox');
box.hidden=true;
const note=mk('p','dim small','Anyone with the link hears you live in a browser, or your latest mix while nobody plays. They hear what you say, too.');
const hours=mk('select');
hours.setAttribute('aria-label','How long the link works');
for(const h of[1,4,12,24,48,168]){const o=mk('option','',h<24?h+ ' h':h/ 24+ (h===24?' day':' days'));o.value=h;if(h===4)o.selected=true;hours.append(o);}
const act=(o)=>ssTabs.act('audience',o).catch(()=>{last.textContent='Couldn’t reach Live sync.';});
const makeT=btn('Make a listening link',()=>act({make:{hours:Number(hours.value)}}));
const makeP=btn('Make a public link',()=>act({make:{hours:Number(hours.value),public:true}}));
ssTip(makeP,{does:'For someone without Tailscale: it works over the open internet'});
const row=mk('div','gbtns');
row.append(hours,makeT,makeP);
const last=mk('p','small');
const stats=mk('p','dim small');
const ul=mk('ul');
const capRow=mk('div','gbtns');
const cap=mk('input');
cap.type='number';cap.min=1;cap.max=100;cap.setAttribute('aria-label','Listeners at most');
const kbps=mk('select');
kbps.setAttribute('aria-label','Sound quality');
for(const k of[64,96,128,160]){const o=mk('option','',k+ ' kbit/s');o.value=k;kbps.append(o);}
capRow.append(mk('span','dim small','At most'),cap,mk('span','dim small','people, sound'),kbps,btn('Save',()=>act({cap:Number(cap.value),kbps:Number(kbps.value)})));
const more=mk('details'),tech=mk('p','dim small'),pubBox=mk('div');
const pubText=mk('p','small');
const pubOn=btn('Turn on Public links…',()=>{
const t=ssTabs.topics.audience||{};
const project=ssAsk.project();
ssAsk.confirm((t.warning||'Public links open this computer to the internet.')+ '\n\nTurn it on?',{yes:'Turn Public links on'}).then((yes)=>{if(yes)act({public:{on:true,sure:true},...project});});
});
const pubOff=btn('Turn Public links off',()=>act({public:{on:false}}));
pubBox.append(pubText,pubOff);
more.append(mk('summary','','More'),capRow,tech,pubOn);
box.append(mk('h3','','Listening links'),note,ssGetTs('Listening links need'),row,last,stats,ul,pubBox,more);
document.getElementById('heremore').append(box);
function draw(){
const t=ssTabs.topics.audience;
box.hidden=!t||!t.may;
if(box.hidden)return;
makeP.hidden=!t.public;
last.textContent=t.last?t.last.text:'';
last.className='small'+ (t.last&&t.last.bad?' bad':'');
stats.hidden=!(t.links||[]).length;
stats.textContent=(t.live?'Live now':t.mix?'Playing the latest mix, '+ t.mix:'Nothing to hear yet: no mix, and nobody plays')+ ' · '+ (t.listeners||0)+ ' listening';
tech.textContent=[typeof t.enc_load==='number'?'Processor: '+ (t.enc_load*100).toFixed(1)+ '% of a core':'',
typeof t.out_kbps==='number'&&t.listeners?'Upload: '+ Math.round(t.out_kbps)+ ' kbit/s':''].filter(Boolean).join(' · ');
if(document.activeElement!==cap)cap.value=t.cap||10;
if(document.activeElement!==kbps)kbps.value=String(t.kbps||96);
pubOn.hidden=!t.owner||!!t.public;
pubOff.hidden=!t.public||!t.owner;
pubText.textContent=t.public?'Public links are on until '+ new Date(t.public.until*1000).toLocaleTimeString([],{hour:'2-digit',minute:'2-digit'})+
': anyone with one can listen'+ (t.public.err?'. '+ t.public.err:'.'):typeof t.closing==='string'?'Public links are off and none works, but Tailscale couldn’t close this computer’s public address yet ('+ t.closing+ '). StudioSync keeps trying. Check that Tailscale is running.'
:t.closing?'Public links are off. This computer’s public address is being closed…':'';
if(ul.contains(document.activeElement))return;
ul.replaceChildren();
for(const k of t.links||[]){
const li=mk('li');
const ends=new Date(k.ends*1000);
li.append(mk('b','',k.pub?'Public link':'Listening link'),mk('span','dim',' · '+ (k.n||0)+ ' listening · until '+
ends.toLocaleString([],{weekday:'short',hour:'2-digit',minute:'2-digit'})+
(k.here||!k.song?'':' · paused until '+ k.song+ (k.room!=='main'?' / '+ k.room:'')+ ' is in front')));
if(k.url){
const inp=mk('input','glink');
inp.readOnly=true;inp.value=k.url;inp.setAttribute('aria-label','Listening link');
const copy=btn('Copy',()=>{inp.select();(navigator.clipboard?navigator.clipboard.writeText(k.url):Promise.reject()).then(()=>{copy.textContent='Copied';}).catch(()=>document.execCommand&&document.execCommand('copy'));});
li.append(inp,copy);
}
li.append(btn('Stop link',()=>{
const project=ssAsk.project();
ssAsk.confirm('Stop this link now? Nobody can listen on it any more.',{yes:'Stop the link',danger:true}).then((yes)=>{if(yes)act({revoke:k.id,...project});});
}));
ul.append(li);
}
}
addEventListener('ss-state',draw);
addEventListener('ss-tabs',draw);
draw();
})();
