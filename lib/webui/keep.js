'use strict';
(()=>{
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const name=(u)=>(window.ssProfiles?ssProfiles.name(u):u);
const list=(a)=>(a.length<2?a[0]||'':a.slice(0,-1).join(', ')+ ' and '+ a[a.length- 1]);
const mmss=(s)=>Math.floor(s/ 60)+ ':'+ String(Math.floor(s%60)).padStart(2,'0');
const button=(text,title)=>{const b=mk('button','',text);b.type='button';b.title=title;return b;};
const bar=mk('span','keepbar');
bar.hidden=true;
const words=mk('span','keepwho'),face=mk('span','keepword'),barKeep=button('','');
words.setAttribute('role','status');
barKeep.append(ssIcon('keep'),face);
bar.append(words,barKeep);
document.querySelector('header .ssundo, #ssmenu').before(bar);
if(window.ssShell)ssShell.fold(barKeep);
const length=(s)=>(s>=120?'the last '+ Math.floor(s/ 60)+ ' minutes':s>=60?'the last minute':s>=10?'the last '+ Math.floor(s/ 10)*10+ ' seconds':'the last few seconds');
const card=mk('section','hcard pcard keepcard');
card.setAttribute('aria-labelledby','keep-h');
const h=mk('h2','','Keep the last few minutes');
h.id='keep-h';
const how=mk('p','dim','Played something good with nobody recording? Keep the last minutes of it.');
const help=['While this is on, this computer keeps the last minutes of what you send to the others (your mic, not while muted, and your armed tracks), and drops what’s older.',
'“Save the last minutes”, at the top of every page, puts them into the project for everyone who has it on: each on their own track, lined up, past the end of the song.'];
const{head,what}=ssCardHead(h,help);
const onL=mk('label'),on=mk('input'),minL=mk('label'),min=mk('select');
on.type='checkbox';
onL.append(on,' Keep what I play');
for(let i=1;i<=10;i++){const o=mk('option','',i===1?'1 minute':i+ ' minutes');o.value=i;min.append(o);}
minL.append('the last ',min);
minL.title='Also the most that saving asks everyone for. Another number starts over.';
const row=mk('div','keeprow');
row.append(onL,minL);
const state=mk('p','dim'),others=mk('p','dim'),said=mk('p');
said.setAttribute('role','status');
card.append(head,what,how,row,state,others,said);
(document.querySelector('section.play:not(.prooms)')||document.getElementById('studiomain')).append(card);
const act=(o)=>ssTabs.act('keep',o).catch(()=>{said.textContent='Couldn’t reach Live sync.';});
barKeep.addEventListener('click',()=>{barKeep.disabled=true;setTimeout(draw,3000);ssTabs.act('keep',{keep:true},barKeep.getClientRects().length?barKeep:document.getElementById('ssmenu')).catch(()=>{});});
on.addEventListener('change',()=>act({on:on.checked}));
let asking=false;
min.addEventListener('change',async()=>{
const t=ssTabs.topics.keep,minutes=Number(min.value);
if(!t||minutes===Number(t.minutes)||asking)return;
if(t.have>0){
asking=min.disabled=true;
const yes=await ssAsk.confirm('Changing the minutes drops what is kept now and starts a new recording. Change it?',{yes:'Change the minutes',title:'Change the minutes',danger:true});
asking=false;
min.disabled=!!(window.ssEnv&&ssEnv.where==='remote');
if(!yes){min.value=t.minutes;return;}
}
act({minutes});
});
let tip=null;
function draw(){
const t=ssTabs.topics.keep;
card.hidden=!t;
if(!t){bar.hidden=true;return;}
const who=Array.isArray(t.others)?t.others:[],off=Array.isArray(t.off)?t.off:[],mine=!!(t.on&&t.can&&t.active),any=mine||who.length>0;
const here=!window.ssEnv||ssEnv.where!=='remote';
on.checked=!!t.on;
on.disabled=!t.can||!here;
min.disabled=!here||asking;
onL.title=here?'':'Turn it on or off on the computer itself.';
if(document.activeElement!==min)min.value=t.minutes;
const secs=Math.min((t.minutes||0)*60,Math.max(mine&&t.have||0,...who.map((x)=>x.have||0)));
ssTabs.text(face,'Save '+ length(secs));
barKeep.disabled=!any||!secs;
ssTabs.text(state,!t.can?'Keeping what you play needs a newer StudioSync extension (Extensions > ReaPack > Synchronize packages). You can still save what the others keep.'
:t.on?(t.why?t.why[0].toUpperCase()+ t.why.slice(1)+ '.':'Keeping: '+ mmss(t.have||0)+ ' so far.'):'Off. On, it uses '+ t.mb+ ' MB of this computer’s disk, no more, and everyone here sees that it’s on.');
ssTabs.text(others,who.length?'Also keeping: '+ list(who.map((x)=>name(x.user)))+ '.'+ (off.length?' Off, so not in it: '+ list(off.map(name))+ '.':''):'');
ssTabs.text(said,t.said?t.said[0].toUpperCase()+ t.said.slice(1)+ '.':t.last||'');
bar.hidden=!any;
const them=list(who.map((x)=>name(x.user)));
ssTabs.text(words,!any?'':(!mine?them+ (who.length>1?' are':' is'):who.length?'You and '+ them+ ' are':'You are')+ ' keeping the last few minutes of what '+ (mine?'you':'they')+ ' play.');
if(any&&tip!==words.textContent)barKeep.title=(tip=words.textContent)+ ' This puts it in the project, for everyone.';
}
addEventListener('ss-state',draw);
addEventListener('ss-tabs',draw);
draw();
})();
