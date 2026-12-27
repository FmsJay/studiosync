'use strict';
(()=>{
if(!window.ssTabs)return;
const mk=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const button=(text,cls)=>{const b=mk('button',cls,text);b.type='button';return b;};
const tip=(el,o)=>(window.ssTip?ssTip(el,o):el);
const remote=()=>!!(window.ssEnv&&window.ssEnv.where==='remote');
const computer=()=>{const e=ssTabs.topics.env;return(e&&e.computer)||'that computer';};
const act=(o,el)=>ssTabs.act('health',o,el).catch(()=>{});
function stateBox(kind,words,later,label,fn){
const d=mk('div','state '+ kind);
d.setAttribute('role','status');
d.append(mk('p','',words));
if(later)d.append(mk('p','later',later));
if(label){const b=button(label);b.addEventListener('click',()=>fn(b));d.append(b);}
return d;
}
const waiting=(what,retry)=>(ssTabs.engine()===false
?stateBox('offline','Live sync isn’t running here, so '+ what+ ' can’t be read yet.',null,'Try again',retry)
:stateBox('loading','Asking Live sync for '+ what+ '…','Still nothing: is REAPER open on '+ computer()+ ', with a studio project?','Try again',retry));
function copy(text,btn){
const was=btn.textContent;
const fallback=()=>{const t=mk('textarea');t.value=text;document.body.append(t);t.select();try{document.execCommand('copy');}catch(e){}t.remove();};
(navigator.clipboard&&window.isSecureContext?navigator.clipboard.writeText(text):Promise.reject()).catch(fallback)
.finally(()=>{btn.textContent='Copied';setTimeout(()=>{btn.textContent=was;},1500);});
}
let showHidden=false;
let last={},lastLog={};
const shows=(r,other)=>(r.hidden?showHidden:!(r.other&&!other&&r.level!=='red'));
const page=mk('section','sspage health hchecks');
page.setAttribute('aria-labelledby','health-h');
const h=mk('h2','','Checks');
h.id='health-h';
const vers=mk('p','dim hvers'),list=mk('ul','hrows'),foot=mk('p','dim hfoot');
list.setAttribute('aria-live','polite');
const said=mk('p','pnote psaid');
said.setAttribute('role','status');
const setupAll=button('Set up everything I can','primary hsetup');
setupAll.addEventListener('click',()=>act({act:'@setup'},setupAll));
const top=mk('div','prow htop');
top.append(setupAll);
const bar=mk('div','prow hswitches');
const hiddenBtn=button('Show hidden','quiet hshowhidden');
hiddenBtn.setAttribute('aria-pressed','false');
hiddenBtn.addEventListener('click',()=>{showHidden=!showHidden;last={};draw();});
const otherBox=mk('input');
otherBox.type='checkbox';
otherBox.className='hother';
otherBox.addEventListener('change',()=>act({other:otherBox.checked},otherBox));
const otherLabel=mk('label','pfield');
const otherCount=mk('span','dim hothercount');
otherLabel.append(otherBox,document.createTextNode(' Show messages about other scripts '),otherCount);
const recheck=button('Check other scripts now','quiet hcompat');
tip(recheck,{does:'Looks through every script in REAPER’s Actions list for clashes.'});
recheck.addEventListener('click',()=>{
recheck.disabled=true;
ssTabs.act('health',{compat:true},recheck).catch(()=>{}).finally(()=>setTimeout(()=>{recheck.disabled=false;},10000));
});
bar.append(otherLabel,hiddenBtn,recheck);
const main=mk('div','hmain');
main.append(h,vers,top,said,list,foot,bar);
const side=mk('div','hside');
const card=(cls,title,intro,open)=>{
const c=mk('section','card '+ cls);
const hh=mk('h3','',title);
c.append(hh);
if(intro)c.append(mk('p','dim pnote',intro));
const body=mk('div','hcardbody');
body.hidden=true;
const b=button(open,'hcardopen');
b.setAttribute('aria-expanded','false');
c.append(b,body);
return{c,body,b};
};
const toggle=(k,on)=>{k.body.hidden=!on;k.b.setAttribute('aria-expanded',String(on));k.b.hidden=on;};
const con=card('hhear','Check my connection','Can’t hear each other, or the sound drops out? This looks at each step and says what’s wrong. It changes nothing.','Check my connection');
const conWait=mk('div','ccwait'),conAll=mk('div','ccall');
const conVerdict=mk('div','ccverdict'),conSay=mk('p','ccsay');
conVerdict.setAttribute('role','status');
conVerdict.append(mk('span','hdot'),conSay);
const conNext=mk('p','ccnext'),conDo=button('','primary ccdo'),conNote=mk('p','dim ccnote'),conSteps=mk('ul','ccsteps');
conDo.addEventListener('click',()=>act({act:conDo.value},conDo));
const conMore=mk('details','ccmore'),conLines=mk('ul','cclines');
conMore.append(mk('summary','','Numbers'),conLines);
const conCopy=button('Copy','quiet cccopy'),conAgain=button('Check again','ccagain'),conHide=button('Hide','quiet cchide');
conCopy.addEventListener('click',()=>{if(conLast&&conLast.copy)copy(conLast.copy,conCopy);});
conHide.addEventListener('click',()=>toggle(con,false));
tip(con.b,{does:'Looks at the internet, Syncthing, each collaborator, live audio and Tailscale. A few seconds.'});
tip(conAgain,{does:'Runs every step once more.'});
tip(conHide,{does:'Closes this card.'});
const conRow=mk('div','prow');
conRow.append(conAgain,conCopy,conHide);
const DOES={'@setup':'Starts Syncthing and Live sync. The rest needs you.','@get tailscale':'Installs it if it isn’t here (your computer asks first), then opens its sign-in.',
'live audio':'Lets live audio through this computer’s firewall. Your computer asks first.','@update':'Gets the newest StudioSync, with its extension.'};
const tips=mk('details','cctips'),tipList=mk('ul','hhearlist'),getTs=button('Get Tailscale','quiet hgetts');
tip(getTs,{does:DOES['@get tailscale']});
getTs.addEventListener('click',()=>act({act:'@get tailscale'},getTs));
tipList.append(...['Wired internet, rather than Wi-Fi.',
'A strict router or a work network can stop computers reaching each other directly. A VPN between you gets around that: Get Tailscale installs it and opens its sign-in. Whoever runs the studio invites you to its network.',
'On a Mac: System Settings > Privacy & Security > Microphone, with REAPER switched on. Without it, Talk and Real time send silence.',
'Discord, Zoom or another call app open too? Talk through StudioSync instead (Hold to talk, beside the microphone at the top). Or mute the call’s microphone while you play, and turn off its noise suppression and echo cancellation.'].map((t)=>mk('li','',t)));
tips.append(mk('summary','','Other things to try'),tipList,getTs);
conAll.append(conVerdict,conNext,conDo,conNote,conSteps,conMore,conRow);
con.body.append(conWait,conAll,tips);
let conLate=0,conLast=null,conOld=null;
const conCheck=(el)=>{conOld=ssTabs.topics.concheck||null;conLast=null;act({check:true},el);drawCon();
clearTimeout(conLate);
conLate=setTimeout(()=>{if(!conLast)conNote.textContent='Still nothing: is REAPER open here, with a studio project?';},10000);
};
con.b.addEventListener('click',()=>{toggle(con,true);conCheck(con.b);});
conAgain.addEventListener('click',()=>conCheck(conAgain));
function drawCon(){
if(con.body.hidden)return;
const m=ssTabs.topics.concheck,fresh=!!m&&m!==conOld,off=ssTabs.engine()===false&&!fresh;
conAll.hidden=off;
if(off!==!!conWait.firstChild)conWait.replaceChildren(...(off?[waiting('your connection',conCheck)]:[]));
if(off||(fresh&&(m===conLast||JSON.stringify(m)===JSON.stringify(conLast))))return;
const r=fresh?m:{kind:'wait',say:'Checking…'};
conLast=fresh?m:null;
conVerdict.className='ccverdict '+ r.kind;
if(conSay.textContent!==r.say)conSay.textContent=r.say;
const next=r.next||{};
const above=next.act==='@setup';
conNext.textContent=(next.text||'')+ (above?' “'+ setupAll.textContent+ '” at the top of this page does it.':'');
conDo.hidden=!next.act||above;
conDo.value=next.act||'';
conDo.textContent=next.label||'';
tip(conDo,{does:DOES[next.act]});
conNote.textContent=r.note||'';
if(r.steps)conSteps.replaceChildren(...r.steps.map((s)=>{const li=mk('li','ccstep '+ s.state),w=mk('span');w.append(mk('b','',s.name+ ': '),s.text);li.append(mk('span','hdot'),w);return li;}));
conMore.hidden=!(r.more&&r.more.length);
conLines.replaceChildren(...(r.more||[]).map((t)=>mk('li','',t)));
conCopy.disabled=!r.copy;
tip(conCopy,r.copy?{does:'The whole result as text, to send a collaborator. No addresses or codes in it.'}:{why:'When the check has finished.'});
}
const prep=card('hprep','Prepare this project','Takes into lanes, clear track names, media in the project folder, tidy-up. A backup copy is saved first.','Prepare this project…');
const prepBody=mk('div','hprepbody');
const prepSaid=mk('p','pnote psaid hprepsaid');
prepSaid.setAttribute('role','status');
prep.body.append(prepSaid,prepBody);
const sact=(o,el)=>ssTabs.act('settings',o,el).catch(()=>{});
let prepOpen=false,prepLast={},prepTicks={};
const prepScan=(el)=>{prepTicks={};prepLast={};sact({want:true});sact({prep:'scan'},el);drawPrep();};
prep.b.addEventListener('click',()=>{prepOpen=true;toggle(prep,true);prepScan(prep.b);});
function prepClose(){prepOpen=false;toggle(prep,false);}
function drawPrep(){
if(!prepOpen)return;
const s=ssTabs.topics.settings||{};
const m=s.prep;
if(m===prepLast)return;
prepLast=m;
prepSaid.textContent=s.said&&/^Prepare/.test(s.said.text||'')?s.said.text:'';
prepSaid.classList.toggle('bad',!!(s.said&&s.said.bad));
prepBody.replaceChildren();
const again=button('Look again','quiet hprepscan');
again.addEventListener('click',()=>prepScan(again));
if(!m){prepBody.append(stateBox('loading','Looking at the project in front…','Still nothing: Live sync answers while a studio project is open in REAPER here.','Look again',prepScan));return;}
if(m.done){
const ul=mk('ul','hprepdone');
for(const l of m.done)ul.append(mk('li','',l));
const close=button('Close','hprepclose');
close.addEventListener('click',()=>{sact({prep:'close'},close);prepClose();});
prepBody.append(mk('p','','Done:'),ul,mk('p','dim','Undo (Ctrl+Z; Cmd+Z on a Mac) takes back the project changes; converted files’ originals are in “StudioSync originals”.'),close,again);
return;
}
const todo=(m.rows||[]).filter((r)=>r.todo);
const close=button('Close','quiet hprepclose');
close.addEventListener('click',()=>{sact({prep:'close'});prepClose();});
if(!todo.length){prepBody.append(mk('p','','Nothing to do: this project is ready for StudioSync.'),close);return;}
if(m.shared)prepBody.append(mk('p','pnote bad','This project is already shared: what you change here goes to everyone as your changes, and whatever isn’t yours to change is put back. Best done when nobody else is working on it.'));
const ul=mk('ul','hpreprows');
for(const r of m.rows||[]){
const li=mk('li','hrow hpreprow');
li.dataset.key=r.key;
if(r.todo){
const box=mk('input');
box.type='checkbox';
box.checked=r.key in prepTicks?prepTicks[r.key]:r.on;
box.addEventListener('change',()=>{prepTicks[r.key]=box.checked;go.disabled=!ul.querySelector('input:checked');});
const l=mk('label','pfield');
l.append(box,document.createTextNode(' '+ r.title));
li.append(l);
}else li.append(mk('span','dim','– '+ r.title));
if(r.detail)li.append(mk('p','dim',r.detail));
ul.append(li);
}
const go=button('Prepare the ticked ones','primary hprepgo');
go.addEventListener('click',()=>{
const keys=Array.from(ul.querySelectorAll('li')).filter((li)=>{const b=li.querySelector('input');return b&&b.checked;}).map((li)=>li.dataset.key);
if(!keys.length)return;
sact({prep:{apply:keys}},go);
});
go.disabled=!todo.some((r)=>(r.key in prepTicks?prepTicks[r.key]:r.on));
const row=mk('div','prow');
row.append(go,close);
prepBody.append(mk('p','','Untick anything you’d rather keep.'),ul,row);
}
const fb=card('hfeedback','Something wrong, or an idea?','You see everything that’s sent before it goes.','Report a bug…');
const idea=button('Request a feature…','hfidea');
fb.b.removeAttribute('aria-expanded');
fb.b.addEventListener('click',()=>ssReport('bug'));
idea.addEventListener('click',()=>ssReport('feature'));
const fbRow=mk('div','prow');
fb.body.replaceWith(fbRow);
fbRow.append(fb.b,idea);
side.append(con.c,prep.c,fb.c);
page.append(main,side);
const logPage=mk('section','sspage health hlogpage');
logPage.setAttribute('aria-label','Log');
const logBar=mk('div','prow');
const logCopy=button('Copy','hlogcopy'),logFiles=button('Log files','hlogfiles'),logClear=button('Clear','quiet hlogclear');
tip(logCopy,{does:'Copies the whole log, to paste into a message when something went wrong.'});
tip(logFiles,{does:'Opens the folder with a log file per day, every error and where it happened.'});
tip(logClear,{does:'Empties this list. The log files keep everything.'});
logCopy.addEventListener('click',()=>{const m=ssTabs.topics.log;copy(((m&&m.lines)||[]).join('\n'),logCopy);});
logFiles.addEventListener('click',()=>act({log:'files'},logFiles));
logClear.addEventListener('click',()=>act({log:'clear'},logClear));
logBar.append(logCopy,logFiles,logClear);
const logList=mk('pre','hlog'),logWait=mk('div');
Object.assign(logList.style,{whiteSpace:'pre-wrap',maxHeight:'65vh',overflow:'auto',fontSize:'12px'});
const logNote=mk('p','dim hfoot');
logPage.append(logBar,logWait,logList,logNote);
const upPage=mk('section','sspage health hupdates');
upPage.setAttribute('aria-label','Updates');
const upVers=mk('p','hvers'),upNews=mk('ul','hrows');
const upSS=button('Update StudioSync','btn hupdate'),upReaper=button('Update REAPER','hupreaper');
upReaper.title='Opens the REAPER Update Utility (free, by FeedTheCat), which finds the newest REAPER and installs it.';
const upSaid=mk('p','pnote psaid');
upSaid.setAttribute('role','status');
let upWait=null;
const upAct=(id,el)=>{upWait=(ssTabs.topics.health||{}).said_n||0;upSaid.textContent='';return act({act:id},el);};
upSS.addEventListener('click',()=>upAct('@update',upSS));
upReaper.addEventListener('click',()=>upAct('@update reaper',upReaper));
const upRow=mk('div','prow');
upRow.append(upSS,upReaper);
const upApp=mk('p','hnote'),upAutoBox=mk('input'),upAuto=mk('label','hauto'),upBack=button('Go back to an older version…','quiet hback');
upAutoBox.type='checkbox';
upAuto.append(upAutoBox,document.createTextNode(' Update by itself'));
upAuto.title='Brings a new version when nothing is playing, recording or asking. Off: only when you press Update.';
upAutoBox.addEventListener('change',()=>upAct(upAutoBox.checked?'@update by itself on':'@update by itself off'));
upBack.title='Opens ReaPack’s list of versions, where you can pick an older one.';
upBack.addEventListener('click',()=>{upBack.disabled=true;upAct('@go back').finally(()=>setTimeout(()=>{upBack.disabled=false;},3000));});
upApp.hidden=upAuto.hidden=upBack.hidden=true;
upRow.append(upBack);
const upCard=mk('div','card');
upCard.append(upVers,upApp,upNews,upRow,upAuto,upSaid);
upPage.append(mk('h2','','Updates'),upCard);
const shown={checks:false,log:false,updates:false};
const any=()=>Object.values(shown).some(Boolean);
const want=()=>{
if(document.hidden)return;
if(any())act({want:true});
if(shown.log)act({log:'want'});
if(shown.checks&&prepOpen)sact({want:true});
};
setInterval(want,10000);
document.addEventListener('visibilitychange',want);
const on=(k)=>(v)=>{shown[k]=v;if(v){want();last=lastLog={};draw();}};
ssTabs.sub('health','checks','Checks',page,on('checks'));
ssTabs.sub('health','updates','Updates',upPage,on('updates'));
ssTabs.sub('health','log','Log',logPage,on('log'));
const LEVEL={red:'needs fixing',yellow:'worth a look',grey:'just so you know'};
function rowButton(r){
const b=button(r.act,'hact'+ (r.ok?' quiet':''));
b.dataset.id=r.id;
if(r.here&&remote()){b.disabled=true;tip(b,{why:'Only on '+ computer()+ '’s own screen.'});b.textContent=r.act+ ' (on '+ computer()+ ')';}
else b.addEventListener('click',()=>{b.disabled=true;act({act:r.id},b).finally(()=>setTimeout(()=>{b.disabled=false;},3000));});
return b;
}
function drawRow(r){
const li=mk('li','hrow '+ (r.ok?'ok':r.level||'yellow')+ (r.hidden?' hhidden':'')+ (r.other?' hotherrow':''));
li.dataset.id=r.id;
const dot=mk('span','hdot');
dot.setAttribute('role','img');
dot.setAttribute('aria-label',r.ok?'fine':LEVEL[r.level]||'worth a look');
li.append(dot,mk('span','htext',r.text));
if(r.link){
const a=mk('a','hlink',r.link.label);
a.href=r.link.url;a.target='_blank';a.rel='noopener noreferrer';
li.append(a);
}
if(r.copy){
const c=button('Copy the line','hcopyb');
c.addEventListener('click',()=>copy(r.copy,c));
li.append(mk('code','hcopy',r.copy),c);
}
if(r.act)li.append(rowButton(r));
if(r.hidden){
const s=button('Show again','quiet hunhide');
s.addEventListener('click',()=>act({show:r.id},s));
li.append(s);
}else if(!r.ok&&r.level==='yellow'){
const s=button('Hide','quiet hhide');
tip(s,{does:'Stops this one lighting up Health. Show hidden brings it back.'});
s.addEventListener('click',()=>act({hide:r.id},s));
li.append(s);
}
return li;
}
function draw(){
if(shown.log)drawLog();
if(shown.checks){drawPrep();drawCon();}
const m=ssTabs.topics.health;
if(!any()||m===last)return;
last=m;
const far=remote(),none=!!(m&&m.noproject);
side.hidden=far||none;
list.replaceChildren();
if(!m){
list.append(mk('li','',''));
list.firstChild.append(waiting('the checks',(b)=>act({want:true},b)));
top.hidden=bar.hidden=true;
return;
}
top.hidden=bar.hidden=none;
const v='StudioSync '+ (m.ver||'?')+ ' · extension '+ (m.ext||'not loaded');
vers.textContent=v;
upVers.textContent=v;
said.textContent=m.said||'';
if(m.error)list.append(mk('li','hrow red','Health couldn’t be read here: '+ m.error));
const other=m.show_other!==false;
otherBox.checked=other;
otherCount.textContent=!other&&m.other?'('+ m.other+ ' hidden)':'';
hiddenBtn.hidden=!m.hidden&&!showHidden;
hiddenBtn.textContent=(showHidden?'Hide them again':'Show hidden')+ ' ('+ (m.hidden||0)+ ')';
hiddenBtn.setAttribute('aria-pressed',String(showHidden));
for(const r of m.rows||[])if(shows(r,other))list.append(drawRow(r));
if(none){
const li=mk('li','');
li.append(stateBox('offline','The checks need a studio project open in REAPER on '+ computer()+ '. Updates and Log work without one.',null,
'Open a project',()=>ssTabs.go('studio')));
list.append(li);
}
if(!list.children.length&&!m.error)list.append(mk('li','hrow ok','Nothing to show: every check passes.'));
setupAll.disabled=far;
tip(setupAll,far?{why:'Only on '+ computer()+ '’s own screen.'}:{does:'Starts Syncthing and Live sync. The rest needs you.'});
foot.textContent=far?'Buttons marked with a computer’s name run only there. Check my connection and Prepare are on its own screen.':'';
const u=m.update;
upNews.replaceChildren(...(m.rows||[]).filter((r)=>!r.ok&&(/^update /.test(r.id)||r.id==='reaper')&&!(u&&r.id==='update '+ u.newer)).map(drawRow));
upApp.hidden=upAuto.hidden=!u;
upBack.hidden=!(u&&u.back);
upApp.textContent=u?(u.note||''):'';
if(upWait!==null&&(m.said_n||0)!==upWait){upSaid.textContent=m.said||'';upWait=null;}
upAutoBox.checked=!!(u&&u.by_itself);
upSS.textContent=u&&u.newer?'Update to '+ u.newer:u&&u.mend?'Reinstall StudioSync':'Update StudioSync';
upSS.classList.toggle('primary',!!(u&&(u.newer||u.mend)&&!u.folder));
upSS.title=u&&u.folder?u.note:u&&u.mend?'Opens ReaPack’s list of packages.':'ReaPack brings StudioSync’s newest version from GitHub.';
upAutoBox.disabled=upBack.disabled=far;
upSS.disabled=far||!!(u&&u.folder);
}
function drawLog(){
const m=ssTabs.topics.log;
if(m===lastLog)return;
lastLog=m;
logWait.replaceChildren(...(m?[]:[waiting('the log',(b)=>act({log:'want'},b))]));
logList.hidden=!m;
logList.textContent=m?((m.lines||[]).join('\n')||'Nothing logged yet.'):'';
logNote.textContent=m&&m.days?'Newest first. The log files keep the last '+ m.days+ ' days, with every error and where it happened.':'';
}
addEventListener('ss-state',draw);
addEventListener('ss-tabs',draw);
})();
