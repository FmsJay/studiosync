'use strict';
window.ssBars=(()=>{
const NAMED=/(?<![\p{L}\p{N}_\/\\.@#:=&?%+-])(bars?)[ \u00a0]+(\d{1,4})(?:\.(\d))?(?:[ \u00a0]?[-\u2013][ \u00a0]?\d{1,4}(?:\.\d)?)?(?![\p{L}\p{N}_\/\\@%#=&+-]|[.,:]\p{N}|\.\p{L})/giu;
const AMOUNT=/^ ?(?:times|beats(?! ?\d)|bars)(?![\p{L}\p{N}])/iu;
function find(text,has){
const out=[];
for(const m of String(text||'').matchAll(NAMED)){
const before=text.slice(0,m.index),to=m.index+ m[0].length,bar=+m[2],beat=m[3]?+m[3]:null;
if(AMOUNT.test(text.slice(to))||beat===0)continue;
if(/^Bar/.test(m[1])&&/[\p{L}\p{N},] +$/u.test(before))continue;
if(/s$/i.test(m[1])&&/\d +$/.test(before)&&!/[-\u2013]/.test(m[0]))continue;
if(has(bar,beat))out.push({from:m.index,to,bar,beat});
}
return out;
}
function put(el,text,found,go){
let at=0;
for(const f of found||[]){
const b=document.createElement('button'),words=text.slice(f.from,f.to),to='go to bar '+ f.bar+ (f.beat?', beat '+ f.beat:'');
b.type='button';b.className='barlink';b.textContent=words;
b.setAttribute('aria-label',words+ ': '+ to);
b.title=to[0].toUpperCase()+ to.slice(1);
b.addEventListener('click',(e)=>{e.stopPropagation();go(f,b);});
el.append(text.slice(at,f.from),b);
at=f.to;
}
el.append(text.slice(at));
return el;
}
return{find,put};
})();
