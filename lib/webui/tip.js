'use strict';
window.ssTip=(()=>{
const DELAY=500,WARM=400,PRESS=500,SAY=5000;
const tips=new WeakMap();
let box=null,live=null;
let cur=null,how='',shown=false,lastHide=0;
let taken=null;
let timer=0,hideTimer=0,checkTimer=0,pressTimer=0,sayTimer=0,noClickUntil=0,press=null;
const watch=new MutationObserver(()=>{
if(!taken||!taken.el.hasAttribute('title'))return;
taken.text=taken.el.getAttribute('title');
taken.el.removeAttribute('title');
if(shown&&how!=='say')render();
});
function make(){
if(box)return;
box=document.createElement('div');
box.className='sstip';
box.id='sstip';
box.setAttribute('role','tooltip');
box.hidden=true;
box.addEventListener('pointerenter',()=>{clearTimeout(hideTimer);clearTimeout(sayTimer);});
box.addEventListener('pointerleave',()=>hideSoon());
box.addEventListener('click',(e)=>{
if(e.target.closest('button'))return;
e.stopPropagation();
release();
const under=document.elementFromPoint(e.clientX,e.clientY);
if(under)under.dispatchEvent(new MouseEvent('click',{bubbles:true,cancelable:true,view:window,clientX:e.clientX,clientY:e.clientY}));
});
live=document.createElement('div');
live.className='ssvh';
live.setAttribute('aria-live','assertive');
document.body.append(box,live);
}
const off=(el)=>el.disabled===true||el.getAttribute('aria-disabled')==='true';
function find(t){
if(document.body.dataset.win==='slim')return null;
for(let n=t&&t.nodeType===1?t:t&&t.parentElement;n&&n!==document.body&&n!==document.documentElement;n=n.parentElement){
if(n===box)return null;
if(tips.has(n)||(taken&&n===taken.el)||(n.hasAttribute('title')&&n.getAttribute('title').trim()))return n.closest('[data-notip]')?null:n;
}
return null;
}
const nameless=(el)=>!el.hasAttribute('aria-label')&&!el.hasAttribute('aria-labelledby')&&!el.textContent.trim()&&!el.querySelector('img[alt]:not([alt=""])');
function take(el){
if(!el.hasAttribute('title'))return;
const text=el.getAttribute('title');
let named=false;
if(nameless(el)){el.setAttribute('aria-label',text);named=true;}
el.removeAttribute('title');
taken={el,text,named};
watch.observe(el,{attributes:true,attributeFilter:['title']});
}
function giveBack(){
if(!taken)return;
watch.disconnect();
if(!taken.el.hasAttribute('title'))taken.el.setAttribute('title',taken.text);
taken=null;
}
function render(){
box.className='sstip';
box.replaceChildren();
const t=tips.get(cur);
if(!t){box.textContent=taken&&taken.el===cur?taken.text:cur.getAttribute('title')||'';return;}
const add=(tag,cls,words)=>{const e=document.createElement(tag);if(cls)e.className=cls;e.textContent=words;box.append(e);return e;};
if(t.name)add('b','',t.name);
if(t.key)add('kbd','',t.key);
const why=off(cur)&&t.why;
if(t.does&&!why){if(box.firstChild)box.append(document.createElement('br'));box.append(t.does);}
if(why)add('span','why',t.why);
}
function place(){
const r=cur.getBoundingClientRect(),W=document.documentElement.clientWidth,H=window.innerHeight,gap=6;
box.style.left='0px';
box.style.top='0px';
const b=box.getBoundingClientRect();
const gone=!r.width&&!r.height;
let x=gone?(W- b.width)/ 2:r.left+ r.width/ 2- b.width/ 2;
x=Math.max(8,Math.min(x,W- b.width- 8));
const above=r.top- gap- b.height,below=r.bottom+ gap;
let y=gone?H- b.height- 16:how==='press'?(above>=8?above:below):(below+ b.height<=H- 8||above<8?below:above);
y=Math.max(8,Math.min(y,H- b.height- 8));
box.style.left=Math.round(x)+ 'px';
box.style.top=Math.round(y)+ 'px';
}
function describe(on){
if(!cur||(taken&&taken.named&&taken.el===cur))return;
const ids=(cur.getAttribute('aria-describedby')||'').split(/\s+/).filter((x)=>x&&x!=='sstip');
if(on)ids.push('sstip');
if(ids.length)cur.setAttribute('aria-describedby',ids.join(' '));else cur.removeAttribute('aria-describedby');
}
function show(){
clearTimeout(timer);
if(!cur||!cur.isConnected)return release();
make();
render();
if(!box.textContent.trim())return;
box.hidden=false;
shown=true;
place();
describe(true);
clearTimeout(checkTimer);
const check=()=>{if(!shown)return;if(!cur||!cur.isConnected)return release();place();checkTimer=setTimeout(check,250);};
checkTimer=setTimeout(check,250);
}
function hide(){
clearTimeout(timer);
clearTimeout(checkTimer);
if(!shown)return;
shown=false;
lastHide=performance.now();
box.hidden=true;
describe(false);
}
function release(){
clearTimeout(hideTimer);
clearTimeout(sayTimer);
hide();
giveBack();
cur=null;
how='';
}
function hideSoon(){clearTimeout(hideTimer);hideTimer=setTimeout(release,120);}
function arm(el,why){
if(how==='say'&&why==='hover')return;
clearTimeout(hideTimer);
if(el===cur&&how!=='say')return;
const warm=shown||performance.now()- lastHide<WARM;
release();
cur=el;
how=why;
take(el);
if(why==='hover'&&!warm)timer=setTimeout(show,DELAY);else show();
}
document.addEventListener('pointerover',(e)=>{
if(e.pointerType==='touch')return;
const el=find(e.target);
if(el)arm(el,'hover');
else if(cur&&how==='hover'&&!(box&&box.contains(e.target)))hideSoon();
},true);
document.addEventListener('pointerout',(e)=>{
if(!cur||how!=='hover')return;
const to=e.relatedTarget;
if(!to||(!cur.contains(to)&&!(box&&box.contains(to))))hideSoon();
},true);
document.addEventListener('focusin',(e)=>{
const el=find(e.target);
let kb=false;
try{kb=e.target.matches(':focus-visible');}catch(x){}
if(el&&kb)arm(el,'focus');
else if(cur&&how==='focus')release();
},true);
document.addEventListener('focusout',(e)=>{if(cur&&how==='focus'&&find(e.target)===cur)release();},true);
document.addEventListener('pointerdown',(e)=>{
if(cur&&!(box&&box.contains(e.target))){if(how==='hover'||how==='focus')hide();else if(how==='press')release();}
if(e.pointerType!=='touch'||!e.isPrimary)return;
const el=find(e.target);
if(!el||getComputedStyle(el).touchAction==='none'||getComputedStyle(e.target).touchAction==='none')return;
press={el,x:e.clientX,y:e.clientY,at:0};
clearTimeout(pressTimer);
pressTimer=setTimeout(()=>{if(press){press.at=performance.now();arm(press.el,'press');}},PRESS);
},true);
document.addEventListener('pointermove',(e)=>{
if(press&&!press.at&&Math.hypot(e.clientX- press.x,e.clientY- press.y)>10){clearTimeout(pressTimer);press=null;}
},true);
const lift=(e)=>{
clearTimeout(pressTimer);
if(press&&press.at){noClickUntil=performance.now()+ 700;hideTimer=setTimeout(release,4000);}
press=null;
};
document.addEventListener('pointerup',lift,true);
document.addEventListener('pointercancel',(e)=>{const p=press;lift(e);if(p&&!p.at)release();},true);
document.addEventListener('contextmenu',(e)=>{if((press||(cur&&how==='press'))&&find(e.target))e.preventDefault();},true);
document.addEventListener('click',(e)=>{if(performance.now()<noClickUntil){noClickUntil=0;e.preventDefault();e.stopPropagation();}},true);
window.addEventListener('keydown',(e)=>{
if(e.key==='Escape'&&shown){e.preventDefault();e.stopPropagation();hide();}
},true);
window.addEventListener('scroll',()=>{if(shown&&how!=='say')hide();},true);
window.addEventListener('blur',()=>{if(how!=='say')release();});
function ssTip(el,o){
if(!o){tips.delete(el);if(el===cur)release();return el;}
tips.set(el,{name:o.name||'',does:o.does||'',key:o.key||'',why:o.why||''});
if(el.hasAttribute('title')&&!(taken&&taken.el===el))el.removeAttribute('title');
if(o.name&&nameless(el))el.setAttribute('aria-label',o.name);
if(el===cur&&shown&&how!=='say'){render();place();}
return el;
}
const offered=new Set();
ssTip.say=(el,words,fine,noReport)=>{
release();
make();
cur=el;
how='say';
if(!fine)window.ssShell?.showError?.();
take(el);
box.className=fine?'sstip':'sstip bad';
box.textContent=String(words);
const report=!fine&&!noReport&&window.ssReport&&!offered.has(box.textContent);
if(report){
offered.add(box.textContent);
const b=document.createElement('button');
b.type='button';
b.className='sstipreport';
b.textContent='Report this';
b.addEventListener('click',(e)=>{e.stopPropagation();release();ssReport('bug',{error:words});});
box.append(b);
}
box.hidden=false;
shown=true;
place();
live.textContent='';
setTimeout(()=>{live.textContent=String(words);},50);
sayTimer=setTimeout(release,Math.max(report?2*SAY:SAY,box.textContent.length*90));
};
window.addEventListener('ss-shrunk',()=>{
if(how==='say')place();
else if(cur)release();
});
ssTip.hide=release;
return ssTip;
})();
