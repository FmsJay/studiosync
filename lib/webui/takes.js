'use strict';
(()=>{
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const post=(a,el)=>ssTabs.act('takes',a,el).catch(()=>{});
const page=mk('section','sspage takes'),saidP=mk('p','dim'),list=mk('ul','votetracks sent');
page.setAttribute('aria-label','Takes');
saidP.setAttribute('role','status');
const voteSaid=mk('p','dim votesaid'),votes=mk('div','votes'),tracksP=mk('p','dim voteempty'),tracks=mk('ul','votetracks'),voteH=mk('h2','','Vote on takes');
voteSaid.setAttribute('role','status');
voteH.hidden=true;
page.append(voteH,voteSaid,votes,tracksP,tracks,mk('h2','','Takes from phones and guests'),saidP,list);
const STATE={phone:'saved on the phone',sending:'sending to this computer…',saving:'being saved',waiting:'waiting',refused:'refused',in:'in the project'};
let shown=false,drawn='';
const s=ssTabs.sub('session','takes','Takes',page,(on)=>{shown=on;look(on);if(on)draw();else stop();},{envs:['reaper','local']});
setInterval(()=>{if(shown&&!document.hidden)look(true);},10000);
function look(on){post({want:on});cast({want:on});}
function cast(a,el){return ssTabs.act('vote',a,el).catch(()=>{});}
const vb=(text,cls,does,why,fn)=>{
const b=mk('button',cls,text);
b.type='button';b.title=why||does;b.disabled=!!why;
b.addEventListener('click',()=>fn(b));
return b;
};
const REC='This computer is recording. Vote after the take.';
const count=(n,one)=>n+ ' '+ one+ (n===1?'':'s');
let on=null;
const heard=()=>{const h=(ssTabs.topics.vote||{}).hear;return h&&on&&h.id===on.id&&h.ready?h:null;};
function quiet(){if(on&&on.au)on.au.pause();if(on)on.clip=on.au=null;}
function stop(why){quiet();on=null;if(why)voteSaid.textContent=why;mark();}
function listen(id,k,el){
if(on&&on.id===id&&on.k===k)return stop();
voteSaid.textContent='';
if(on&&on.id===id){quiet();on.k=k;}else{quiet();on={id,k,t:null,files:new Map()};}
if(!heard())cast({hear:id},el);
mark();play();
}
function play(){
const h=heard(),o=h&&h.opts.find((x)=>x.k===on.k);
if(!o)return;
if(o.why)return stop(o.why);
const now=performance.now();
if(on.t==null){
on.t=0;
for(const x of h.opts)for(const c of x.clips)if(!on.files.has(c.url)){const a=new Audio(c.url);a.preload='auto';on.files.set(c.url,a);}
}else if(on.clip){if(!on.au.paused&&!on.au.seeking)on.t=Math.max(on.t,on.clip.at+ (on.au.currentTime- on.clip.off)/ on.clip.rate);}else on.t+=(now- on.was)/ 1000;
on.was=now;
if(on.clip&&(on.t>=on.clip.at+ on.clip.len||on.au.ended)){on.t=Math.max(on.t,on.clip.at+ on.clip.len);quiet();}
if(on.t>=h.len)return stop();
if(on.clip)return;
const c=o.clips.find((x)=>on.t>=x.at- 0.005&&on.t<x.at+ x.len);
if(!c)return;
const a=on.files.get(c.url),mine=on;
on.clip=c;on.au=a;
a.currentTime=c.off+ Math.max(0,on.t- c.at)*c.rate;a.playbackRate=c.rate;a.volume=c.vol;
a.play().catch((e)=>{
if(on!==mine||on.au!==a||e.name==='AbortError')return;
stop(e.name==='NotAllowedError'?'Your browser held the sound back. Press Listen again.':'This browser can’t play '+ on.k+ '’s sound. Try Chrome or Edge.');
});
}
setInterval(()=>{if(on)play();},40);
function mark(){
for(const b of votes.querySelectorAll('.votehear')){
const me=!!on&&on.id===b.dataset.id&&on.k===b.dataset.k;
ssTabs.text(b,me?'Stop':'Listen');
b.setAttribute('aria-label',(me?'Stop ':'Listen to ')+ b.dataset.k);
}
}
function option(v,o,i){
const li=mk('li'),said=mk('span','votewho');
const hear=vb('Listen','votehear','Plays it here, only for you. Changing take keeps the place in the song.',v.rec?REC:o.why,(b)=>listen(v.id,o.k,b));
hear.dataset.id=v.id;hear.dataset.k=o.k;
li.append(mk('b','',o.k),hear);
if(!v.result){
const p=vb(o.mine?'Your pick':'Pick','votepick','Your favourite. You can change it until the vote closes.',v.rec&&REC,(b)=>cast({pick:v.id,k:o.k},b));
p.setAttribute('aria-pressed',String(!!o.mine));
p.setAttribute('aria-label',(o.mine?'Your pick: ':'Pick ')+ o.k);
li.append(p);
return li;
}
const name=o.name&&o.name!=='Lane '+ o.lane?' ('+ o.name+ ')':'';
said.append(mk('span','',(o.who||[]).map(ssNameOf).join(', ')||'Someone'),mk('span','dim',o.lane?', lane '+ o.lane+ name:', not in the project any more'),
mk('br'),mk('span','dim',count(o.n,'vote')+ (o.mine?', your pick':'')));
const won=i===0&&o.n>0&&v.result[1].n<o.n;
li.append(said,vb('Use this take','voteuse'+ (won&&!o.on?' primary':''),'Makes its lane the one that plays, for everyone. One undo brings the other back.',
v.rec?REC:!o.lane?'It isn’t in the project any more.':o.on?'It’s the one playing.':'',(b)=>cast({use:v.id,k:o.k},b)));
return li;
}
function card(v){
const c=mk('section','card votecard'),top=mk('div','votetop'),ul=mk('ul');
const by=v.mine?'You ask':ssNameOf(v.by)+ ' asks';
top.append(mk('h3','',v.track),mk('span','dim',v.result?'The vote is closed.':v.closed?'It closed while you were away. Pick yours to see how it went.'
:by+ ' which is best. '+ v.voted+ ' of '+ v.here+ ' here have voted.'));
if(v.mine&&!v.closed)top.append(vb('End the vote','quiet voteend','Shows everyone here how it went, without waiting for the rest.',v.rec&&REC,(b)=>cast({stop:v.id},b)));
ul.append(...(v.result||v.opts).map((o,i)=>option(v,Object.assign({why:(v.gone||{})[o.k]},o),i)));
c.setAttribute('aria-label','Vote on '+ v.track);
c.append(top,ul,mk('p','dim votehint','As recorded, without the track’s plug-ins'+ (v.level===false?'.':', at matched levels.')));
return c;
}
function trackRow(t){
const li=mk('li');
li.append(mk('span','',t.name),mk('span','dim',count(t.n,'take')),
vb('Vote blind','votestart','Everyone hears its takes as A, B, C, not knowing whose they are, and picks one.',t.rec?REC:t.why,(b)=>cast({start:t.id},b)));
return li;
}
let votesDrawn='';
function drawVotes(){
const X=ssTabs.topics.vote||{},h=X.hear&&X.hear.ready?X.hear:null,sig=JSON.stringify(X);
if(sig===votesDrawn||!Array.isArray(X.votes))return;
votesDrawn=sig;voteH.hidden=false;
ssTabs.text(voteSaid,X.said);
ssTabs.rows(votes,X.votes.map((v)=>{
const mine=h&&h.id===v.id,gone={};
if(mine)for(const o of h.opts)if(o.why)gone[o.k]=o.why;
return Object.assign({rec:X.rec,level:mine?h.matched:undefined,gone},v);
}),(v)=>v.id,card);
const T=Array.isArray(X.tracks)?X.tracks:[];
ssTabs.rows(tracks,T.map((t)=>Object.assign({rec:X.rec},t)),(t)=>t.id,trackRow);
tracksP.hidden=T.length>0;
ssTabs.text(tracksP,'A track with takes in two or more lanes shows here. In REAPER, turn on Fixed item lanes for a track and record it again.');
if(on&&!X.votes.some((v)=>v.id===on.id))stop();else mark();
}
function row(r){
const li=mk('li'),what=mk('span','takewho');
what.append(mk('b','',(r.who||'?')+ (r.guest?' (guest)':'')+ (r.name?': '+ r.name:'')),
mk('span','dim',(r.len?Math.round(r.len)+ ' s, ':'')+ STATE[r.state]+ (r.text?': '+ r.text:'')));
li.append(what);
const btn=(text,a)=>{const b=mk('button','',text);b.type='button';b.addEventListener('click',()=>post(a,b));li.append(b);};
if(r.url&&r.ext!=='mid'){const au=mk('audio');au.controls=true;au.preload='none';au.src=r.url;li.append(au);}
if(r.put)btn('Put in',{put:r.key});
if(r.put){
const b=mk('button','','Remove');
b.type='button';
b.addEventListener('click',async()=>{if(await ssAsk.confirm('Remove this take? Its sound on this computer is deleted.',{yes:'Remove take',title:'Remove take',danger:true}))post({drop:r.key},b);});
li.append(b);
}
if(r.url){
const a=mk('a','','Save a copy');
a.href=r.url;a.download=String(r.name||'take').replace(/[\\/:*?"<>|]/g,'_')+ '.'+ r.ext;
li.append(a);
}else if(r.listen||r.save)btn(r.listen?'Listen or save':'Save',{open:r.key});
return li;
}
function draw(){
drawVotes();
const X=ssTabs.topics.takes||{},rows=Array.isArray(X.rows)?X.rows:[],sig=JSON.stringify([rows,X.said]);
if(sig===drawn)return;
drawn=sig;
saidP.textContent=X.said||'';
list.replaceChildren(...(rows.length?rows.map(row):[mk('li','dim','No takes yet. They show here when someone records from a phone or as a guest.')]));
}
function onState(){
if(!ssTabs.topics.takes&&!ssTabs.topics.vote)return;
const need=((ssTabs.topics.takes||{}).need||0)+ ((ssTabs.topics.vote||{}).need||0),n=need?' ('+ need+ ')':'';
s.btn.textContent=s.label+ n;
const top=document.querySelector('#sstabs button[data-tab="session"]');
if(top)top.textContent='Session'+ n;
if(shown)draw();
}
addEventListener('ss-state',onState);
addEventListener('ss-tabs',onState);
onState();
})();
