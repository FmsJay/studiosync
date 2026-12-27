'use strict';
const $=(id)=>document.getElementById(id);
const el=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;};
const CONN_ICON={ok:'check',wait:'going',bad:'warning',off:'away'};
function conn(text,cls,why,icon){
const c=$('conn'),key=[text,cls,icon].join('\n');
c.ssWhy=why||'';
if(c.ssKey===key)return;
c.ssKey=key;
icon=icon||CONN_ICON[cls];
c.replaceChildren(...(icon?[ssIcon(icon)]:[]),el('span','',text));
c.className='conn '+ (cls||'');
c.title=text+ '. '+ (why?why.replace(/\.$/,'')+ '. ':'')+ 'Press: who has what, and is it safe to close.';
}
function mmss(s){const m=Math.floor(s/ 60),r=Math.floor(s%60);return m+ ':'+ String(r).padStart(2,'0');}
let frontLive=null,who=null;
function pillOf(engine,live,sync){
if(!engine)return['Live sync isn’t running','bad','Start it in REAPER: until then nothing you change goes out.'];
if(live===false)return['Sync off','','Live sync isn’t running for the project in front in REAPER: open a studio project there.'];
return(sync&&window.ssShell&&ssShell.light(sync))||['live','ok','This computer is syncing. Its StudioSync doesn’t say who has everything yet.'];
}
const sentAs={};
let early=document.readyState==='complete'?null:[];
document.addEventListener('DOMContentLoaded',()=>{const l=early||[];early=null;l.forEach(show);});
function show(s){
if(!s)return;
if(early){early.push(s);return;}
if(lostT){clearTimeout(lostT);lostT=null;link(true);}
const t={};
for(const k in s.topics||{}){const j=JSON.stringify(s.topics[k]);if(sentAs[k]!==j){sentAs[k]=j;t[k]=s.topics[k];}}
s=Object.assign({},s,{topics:t});
if('env'in t)frontLive=!!(t.env&&t.env.front&&t.env.front.live);
if('presence'in t)who=t.presence&&t.presence.sync;
const p=pillOf(s.engine,frontLive,who);
conn(...p);
try{dispatchEvent(new CustomEvent('ss-state',{detail:s}));}finally{document.documentElement.classList.remove('ssboot');}
}
let lostT=null;
const link=(ok)=>dispatchEvent(new CustomEvent('ss-link',{detail:ok}));
function lost(out){
ssStream.out=!!out;
conn('reconnecting','bad');
for(const k in sentAs)delete sentAs[k];
if(out)link(false);
if(!lostT)lostT=setTimeout(link,2000,false);
}
const host=(window.chrome&&window.chrome.webview)||(window.webkit&&window.webkit.messageHandlers&&window.webkit.messageHandlers.studiosync);
const viewQuery=host||/[?&]host=(docked|floating)(&|$)/.test(location.search)?'?view=1':'';
const ssStream=window.ssStream={shared:false,leader:false,own:false,n:0};
if(window.EventSource&&window.BroadcastChannel&&navigator.locks&&typeof navigator.locks.request==='function'){
ssStream.shared=true;
const SOLO_AFTER=25000,PING_EVERY=8000;
const ch=new BroadcastChannel('studiosync-events'),pid=Math.random().toString(36).slice(2);
let es=false,all=null,heard=Date.now();
const merge=(s)=>{
if(!all||!s.delta)all={engine:!!s.engine,topics:{}};
if('engine'in s)all.engine=!!s.engine;
Object.assign(all.topics,s.topics||{});
};
const open=()=>{
if(es)return;
ssStream.own=true;
es=true;
phonelink.events('api/events'+ viewQuery,(e)=>{
let s;
try{s=JSON.parse(e.data);}catch(err){return;}
if(!s||typeof s!=='object')return;
ssStream.n++;
merge(s);
if(ssStream.leader)ch.postMessage({t:'s',s});
show(s);
},(out)=>{lost(out);if(ssStream.leader)ch.postMessage({t:'c',out});});
};
ch.onmessage=(e)=>{
const m=e.data;
if(!m||typeof m!=='object')return;
if(m.t==='hi'||m.t==='ping'){
if(ssStream.leader&&typeof m.pid==='string')ch.postMessage(m.t==='hi'&&all?{t:'s',s:all,to:m.pid}:{t:'pong',to:m.pid});
return;
}
if(m.to!=null&&m.to!==pid)return;
heard=Date.now();
if(es)return;
if(m.t==='s'&&m.s&&typeof m.s==='object'){ssStream.n++;show(m.s);}else if(m.t==='c')lost(m.out);
};
navigator.locks.request('studiosync-events',()=>new Promise(()=>{ssStream.leader=true;open();})).catch(()=>{ssStream.shared=false;open();});
ch.postMessage({t:'hi',pid});
setInterval(()=>{
if(es)return;
if(Date.now()- heard>SOLO_AFTER){open();return;}
ch.postMessage({t:'ping',pid});
},PING_EVERY);
}else if(window.EventSource){
ssStream.own=true;
phonelink.events('api/events'+ viewQuery,(e)=>{try{ssStream.n++;show(JSON.parse(e.data));}catch(err){}},lost);
}else{
const poll=()=>fetch('api/state'+ viewQuery).then((r)=>r.json()).then(show).catch(()=>lost()).finally(()=>setTimeout(poll,2000));
poll();
}
if(host){
const send=(m)=>{try{host.postMessage(m);}catch(e){}};
const EDIT=new Set(['a','c','v','x','z','y','arrowleft','arrowright','arrowup','arrowdown','home','end','backspace','delete']);
const TEXT=/^(text|search|url|email|password|number|tel|date|time|datetime-local|month|week)$/;
const OWN=new Set([' ','ArrowLeft','ArrowRight','ArrowUp','ArrowDown','Home','End','PageUp','PageDown','Escape']);
let tabbed=false;
addEventListener('keydown',(e)=>{if(e.key==='Tab')tabbed=true;},true);
addEventListener('pointerdown',()=>{tabbed=false;},true);
addEventListener('keydown',(e)=>{
if(e.defaultPrevented||e.isComposing||!e.keyCode||['Shift','Control','Alt','Meta'].includes(e.key))return;
const t=e.target,typing=t&&(t.isContentEditable||t.tagName==='TEXTAREA'||(t.tagName==='INPUT'&&TEXT.test(t.type)));
const mod=e.ctrlKey||e.metaKey||e.altKey,fkey=/^F\d+$/.test(e.key);
if(typing){
if(e.key==='Escape'){t.blur();e.preventDefault();return;}
if(!fkey&&(!mod||EDIT.has(e.key.toLowerCase())))return;
}else if(e.key==='Tab'||(e.key==='Enter'&&t&&t.closest&&t.closest('button, a[href], summary, input[type=button], input[type=submit]')))return;
else if(tabbed&&!mod&&OWN.has(e.key)&&t&&t.matches&&t.matches('button, a[href], summary, input, select, [tabindex]:not(canvas)'))return;
e.preventDefault();
send('key:'+ e.keyCode+ ':'+ ((e.shiftKey?1:0)|(e.ctrlKey?2:0)|(e.altKey?4:0)|(e.metaKey?8:0)));
});
}
