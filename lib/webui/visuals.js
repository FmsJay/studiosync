'use strict';
(()=>{
if(!window.ssTabs||!window.ssBeat)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const page=mk('section','beatpage');
page.setAttribute('aria-label','Beat');
const state=mk('div','bstate'),big=mk('div','bbig'),dots=mk('div','bdots'),sec=mk('div','bsec'),next=mk('div','bnext dim');
const foot=mk('div','bfoot'),full=mk('button','','Full screen'),note=mk('span','dim bnote');
const jamline=mk('div','bnext bjam');
full.type='button';
big.setAttribute('aria-live','off');
foot.append(full,note);
const stuck=mk('div','state error'),stuckT=mk('p'),stuckB=mk('div','prow'),again=mk('button','','Try again'),health=mk('button','','Open Health');
again.type=health.type='button';
stuck.setAttribute('role','status');
stuck.hidden=true;
stuckB.append(again,health);
stuck.append(stuckT,stuckB);
again.addEventListener('click',()=>{since=0;ssBeat.retry();});
health.addEventListener('click',()=>ssTabs.go('health/checks'));
page.append(state,stuck,big,dots,sec,next,jamline,foot);
let shown=false,raf=0,lock=null,since=0;
const set=(e,v)=>{if(e.textContent!==v)e.textContent=v;};
function waiting(now,after){
if(!since)since=performance.now();
const late=performance.now()- since>10000;
set(state,late?'':now);
if(late)set(stuckT,after);
if(stuck.hidden===late)stuck.hidden=!late;
}
function frame(){
raf=shown&&!document.hidden?requestAnimationFrame(frame):0;
const s=ssTabs.topics.beat;
if(!s)return waiting('Asking Live sync…','Live sync hasn’t answered, so there’s no beat to show. Is REAPER open with this project?');
if(s.noclock){set(state,'This needs a newer StudioSync extension (Extensions > ReaPack > Synchronize packages).');return;}
if(ssBeat.now()==null)return waiting('Setting the clock…','Couldn’t set the clock, so the beat would be wrong. Is StudioSync running on the studio computer, and this device connected to it?');
since=0;
if(!stuck.hidden)stuck.hidden=true;
const pos=ssBeat.pos(),w=ssBeat.where(pos),due=ssBeat.due(),cin=ssBeat.countin(pos);
const mode=due!=null?'due':cin?'cin':s.rec?'rec':s.playing?'play':'stop';
if(page.dataset.mode!==mode)page.dataset.mode=mode;
set(state,due!=null?'Starting together':cin?(s.rec?'Count-in: recording next':'Count-in'):s.rec?'Recording':s.playing?'Playing':'Stopped');
set(big,due!=null?String(Math.ceil(due)):cin?String(cin):w?w.bar+ '.'+ w.beat:'–');
big.style.setProperty('--n',String(big.textContent.length));
const n=w?Math.min(w.beats,16):0;
if(dots.childElementCount!==n)dots.replaceChildren(...Array.from({length:n},(_,i)=>mk('span',i===0?'one':'')));
for(let i=0;i<n;i++)dots.children[i].classList.toggle('on',!!w&&w.beat===i+ 1);
const{cur,next:nx}=ssBeat.sections(ssBeat.timeline(),pos==null?-1:pos);
set(sec,cur?cur.name:'');
let then='';
if(nx){
const a=ssBeat.where(nx.pos);
const bars=a&&w?a.bar- w.bar:null;
then='Next: '+ nx.name+ (bars!=null&&bars>=0&&s.playing?(bars===0?' (this bar)':' in '+ bars+ (bars===1?' bar':' bars')):'');
}
set(next,then);
const j=s.jam;
let jt='';
if(j&&j.bars>=1){
jt='Jam, every '+ j.bars+ (j.bars===1?' bar':' bars');
if(w&&w.bar>=1)jt+=': interval '+ (Math.floor((w.bar- 1)/ j.bars)+ 1)+ (j.bars>1?', bar '+ (((w.bar- 1)%j.bars)+ 1)+ ' of '+ j.bars:'');
jt+=Array.isArray(j.who)&&j.who.length?' · hearing '+ j.who.join(', ')+ ' an interval late':' · nobody else jamming yet';
}
set(jamline,jt);
}
function go(){if(!raf&&shown&&!document.hidden)raf=requestAnimationFrame(frame);}
document.addEventListener('visibilitychange',go);
addEventListener('ss-state',go);
async function awake(on){
try{
if(on&&!lock&&navigator.wakeLock)lock=await navigator.wakeLock.request('screen');
else if(!on&&lock){await lock.release();lock=null;}
}catch(e){lock=null;}
}
full.addEventListener('click',()=>{
if(document.fullscreenElement)document.exitFullscreen().catch(()=>{});
else if(page.requestFullscreen)page.requestFullscreen().catch(()=>{});
});
document.addEventListener('fullscreenchange',()=>{
const on=document.fullscreenElement===page;
set(full,on?'Leave full screen':'Full screen');
awake(on);
});
page.addEventListener('dblclick',()=>full.click());
ssTabs.add('beat','Beat',page,(on)=>{
shown=on;
since=0;
ssBeat.show('beat',on);
set(note,'Every computer and phone here shows the same beat, from the studio’s shared clock.');
if(on)go();
});
})();
