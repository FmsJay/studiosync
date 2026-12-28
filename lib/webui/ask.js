'use strict';
window.ssAsk=(()=>{
let n=0;
const opts=(o)=>(o&&o.nodeType===9?{doc:o}:o||{});
function ask(kind,text,value,o){
const doc=o.doc||document;
const mk=(tag,cls,words)=>{const e=doc.createElement(tag);if(cls)e.className=cls;if(words!=null)e.textContent=words;return e;};
return new Promise((res)=>{
const d=mk('dialog','ssask'),form=mk('form'),p=mk('p','',String(text)),row=mk('div','ssaskbtns');
p.id='ssask'+ (++n);
if(o.title){
const h=mk('h2','',String(o.title));
h.id=p.id+ 't';
d.setAttribute('aria-labelledby',h.id);
d.setAttribute('aria-describedby',p.id);
form.append(h);
}else d.setAttribute('aria-labelledby',p.id);
if(o.danger)d.classList.add('danger');
form.append(p);
let input=null;
if(kind==='prompt'){
input=mk('input');
input.value=value!=null?value:'';
input.autocomplete='off';
input.setAttribute('aria-labelledby',o.title?p.id+ 't':p.id);
form.append(input);
}
const no=kind==='confirm'?false:kind==='prompt'?null:undefined;
let over=false;
const done=(v)=>{if(over)return;over=true;d.close();d.remove();res(v);};
const ok=mk('button','ssaskok'+ (o.danger?' danger':''),o.yes?String(o.yes):'OK');
ok.type='submit';
let cancel=null;
if(kind!=='alert'){
cancel=mk('button','ssaskno',o.no?String(o.no):'Cancel');
cancel.type='button';
cancel.addEventListener('click',()=>done(no));
row.append(cancel);
}
row.append(ok);
form.append(row);
d.append(form);
form.addEventListener('submit',(e)=>{e.preventDefault();done(kind==='confirm'?true:input?input.value:undefined);});
d.addEventListener('keydown',(e)=>{e.stopPropagation();if(e.key==='Escape'){e.preventDefault();done(no);}});
d.addEventListener('click',(e)=>e.stopPropagation());
d.addEventListener('pointerdown',(e)=>e.stopPropagation());
d.addEventListener('cancel',(e)=>{e.preventDefault();done(no);});
doc.body.append(d);
d.showModal();
(input||(o.danger&&cancel)||ok).focus();
if(input)input.select();
if(input&&!o.doc&&window.ssEnv&&ssEnv.reaper&&ssEnv.send)ssEnv.send('win:focus');
});
}
return{
project:()=>({showing:(window.ssTabs?(ssTabs.topics.presence||{}).showing:window.ssPhoneDaw&&ssPhoneDaw.showing())||''}),
confirm:(text,o)=>ask('confirm',text,null,opts(o)),
prompt:(text,value,o)=>ask('prompt',text,value,opts(o)),
alert:(text,o)=>ask('alert',text,null,opts(o)),
};
})();
