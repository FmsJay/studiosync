'use strict';
(()=>{
const DOES='Installs it if it isn’t here (your computer asks first), then opens its sign-in.';
const mk=(tag,cls,text)=>{const e=document.createElement(tag);e.className=cls;e.textContent=text;return e;};
const btn=(cls,text,does,what)=>{
const b=mk('button',cls,text);
b.type='button';
ssTip(b,{does});
b.addEventListener('click',()=>ssTabs.act('home',{lobby:{ts:what}},b).catch(()=>{}));
return b;
};
function draw(el){
const e=ssTabs.topics.env||{},t=e.ts,needs=el.dataset.needs;
el.hidden=!t||(needs&&t.s==='on');
const key=JSON.stringify([t,e.computer]);
if(el.hidden||el.dataset.key===key)return;
el.dataset.key=key;
const words=needs?needs+ ' Tailscale. ':'',away=window.ssEnv&&ssEnv.where==='remote';
el.replaceChildren(mk('span','dim',words+ (away?'Set it up in StudioSync on '+ (e.computer||'the studio’s computer')+ '.':t.say||'')));
if(away)return;
if(t.label&&!t.busy)el.append(btn(el.dataset.cls||'',t.label,DOES,'go'));
if(t.again)el.append(btn('quiet','Open the invitation again','Opens your invitation to the studio’s network in the browser once more.','again'));
}
window.ssGetTs=(needs,cls)=>{
const el=mk('div','getts','');
el.setAttribute('role','status');
el.dataset.needs=needs||'';
el.dataset.cls=cls||'';
draw(el);
return el;
};
addEventListener('ss-state',()=>{for(const el of document.querySelectorAll('.getts'))draw(el);});
})();
