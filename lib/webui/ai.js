'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const button=(text,cls)=>{const b=mk('button',cls,text);b.type='button';return b;};
const clock=(s)=>{s=Math.max(0,Math.floor(Number(s)||0));return Math.floor(s/ 60)+ ':'+ String(s%60).padStart(2,'0');};
const page=mk('section','aipage');
page.setAttribute('aria-labelledby','ai-h');
const h=mk('h2','','Tools (optional)');
h.id='ai-h';
const state=mk('p','pnote'),privacy=mk('p','dim pnote');
privacy.textContent='Every run asks first and shows exactly what goes where. Split into stems and Audio to MIDI run on that computer: '+
'nothing leaves it (a tool may use the graphics card for a few minutes).';
const asksH=mk('h2','','Waiting for your yes'),asks=mk('ul','aiasks');
asks.setAttribute('aria-live','polite');
const featsH=mk('h2','','Choose a tool'),feats=mk('ul','aifeats');
const jobsH=mk('h2','','Runs'),jobs=mk('ul','aijobs');
const said=mk('p','pnote psaid');
said.setAttribute('role','status');
const wait=mk('div');
page.append(h,state,wait,privacy,said,asksH,asks,featsH,feats,jobsH,jobs);
let shown=false;
const want=()=>{if(shown&&!document.hidden)ssTabs.act('ai',{want:true}).catch(()=>{});};
setInterval(want,10000);
document.addEventListener('visibilitychange',want);
ssTabs.add('ai','Tools',page,(on)=>{shown=on;if(on){want();draw(true);}});
const send=(o,el)=>ssTabs.act('ai',o,el).catch(()=>{said.textContent='Couldn’t reach Live sync.';said.classList.add('bad');});
const picks={};
function takeSelect(f,m){
const sel=mk('select');
sel.setAttribute('aria-label',f.label+ ': which take');
if(f.id==='stems')sel.append(new Option(m.mix?'The newest mix ('+ m.mix+ ')':'The newest mix (none yet)','mix'));
for(const t of m.takes||[])sel.append(new Option((t.track||'?')+ ': '+ (t.name||'(no name)')+ ' @ '+ clock(t.pos),t.g));
if(!sel.options.length)sel.append(new Option('No takes yet',''));
if(picks[f.id]!=null&&[...sel.options].some((o)=>o.value===picks[f.id]))sel.value=picks[f.id];
sel.addEventListener('change',()=>{picks[f.id]=sel.value;});
return sel;
}
const pc=()=>{const e=ssTabs.topics.env;return window.ssEnv&&ssEnv.where==='remote'?(e&&e.computer)||(last&&last.me)||'the studio computer':'this computer';};
const hold=(b)=>{b.disabled=true;setTimeout(()=>{b.disabled=false;},3000);};
let last=null;
function draw(force){
const m=ssTabs.topics.ai;
if(!shown||(m===last&&!force))return;
last=m;
if(!m){
state.textContent='';
const box=mk('div','state '+ (ssTabs.engine()===false?'offline':'loading'));
box.setAttribute('role','status');
box.append(mk('p','',ssTabs.engine()===false?'Live sync isn’t running here, so the tools can’t be read yet.':'Asking Live sync for the tools…'));
if(ssTabs.engine()!==false)box.append(mk('p','later','Still nothing: is REAPER open, with Live sync on?'));
const again=button('Try again');
again.addEventListener('click',()=>send({want:true},again));
box.append(again);
wait.replaceChildren(box);
return;
}
wait.replaceChildren();
state.textContent=m.on?'On for this studio. Runs happen on '+ pc()+ '.'
:'Off for this studio'+ (m.may?': turn them on in Settings > Studio (Stem separation and other tools).':': the owner or an admin turns them on in Settings > Studio (Stem separation and other tools).');
if(m.note){said.textContent=m.note;said.classList.remove('bad');}
ssTabs.rows(asks,(m.asks||[]).map((a)=>[a,pc(),m.phone_yes]),(r)=>r[0].id,([a])=>{
const li=mk('li','aiask '+ (a.here?'here':'away'));
li.append(mk('strong','',a.label+ '?'),mk('span','badge '+ (a.here?'play':'rec'),a.here?pc():'sent away'),
mk('pre','aisends',a.sends),mk('p','dim pnote','Comes back: '+ a.result+ ' (This ask runs out 2 minutes after it was made.)'));
const yes=button('Yes, run it','primary'),no=button('No');
yes.addEventListener('click',()=>{hold(no);send({yes:a.id},yes);});
no.addEventListener('click',()=>{hold(yes);send({no:a.id},no);});
const row=mk('div','prow');
row.append(yes,no);
li.append(row);
if(!m.phone_yes)li.append(mk('p','dim pnote','From a phone this yes only counts if '+ pc()+ ' allows it.'));
return li;
});
asksH.hidden=asks.hidden=!(m.asks||[]).length;
ssTabs.rows(feats,(m.features||[]).map((f)=>[f,m.on,m.mix,m.takes,pc()]),(r)=>r[0].id,([f])=>{
const li=mk('li','aifeat');
const head=mk('div','prow');
head.append(mk('strong','',f.label));
if(f.provider==='none')head.append(mk('span','badge','not set up'));
else head.append(mk('span','badge '+ (f.where==='here'?'play':'rec'),f.where==='here'?pc():f.where==='away'?'sent away':f.where));
li.append(head);
if(f.provider==='none'){li.append(mk('p','dim pnote',f.why||''));return li;}
const row=mk('div','prow');
let sel=null,tracks=null;
if(f.input==='take'||f.input==='audio'){sel=takeSelect(f,m);row.append(sel);}
if(f.id==='stems'){
tracks=mk('input');tracks.type='checkbox';tracks.checked=picks.stemsTracks!==false;
tracks.addEventListener('change',()=>{picks.stemsTracks=tracks.checked;});
const l=mk('label','pfield');l.append(tracks,document.createTextNode(' also as new tracks'));
row.append(l);
}
const go=button('Ask…');
go.disabled=!m.on;
if(window.ssTip)ssTip(go,m.on?{does:'Makes an ask that shows what goes where. Nothing runs until you say Yes.'}:{why:'The tools are off for this studio.'});
go.addEventListener('click',()=>{
const ask={feature:f.id};
if(sel){if(sel.value==='mix')ask.mix=true;else if(sel.value)ask.take=sel.value;}
if(tracks)ask.tracks=tracks.checked;
send({ask},go);
});
row.append(go);
li.append(row);
return li;
});
ssTabs.rows(jobs,(m.jobs||[]).length?m.jobs:[{none:1}],(j)=>j.id||'none',(j)=>{
if(j.none)return mk('li','dim','None yet.');
const li=mk('li','aijob '+ j.state);
li.append(mk('strong','',j.label),mk('span','badge'+ (j.state==='failed'?' rec':j.state==='done'?' play':''),j.state),
mk('span','dim',j.secs!=null?' '+ clock(j.secs):''));
if(j.msg)li.append(mk('p','pnote',j.msg));
if(j.state==='running'){
const c=button('Cancel');
c.addEventListener('click',()=>send({cancel:j.id},c));
li.append(c);
}
return li;
});
}
addEventListener('ss-state',()=>draw(false));
addEventListener('ss-tabs',()=>draw(false));
})();
