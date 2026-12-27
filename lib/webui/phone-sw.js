'use strict';
const CACHE='ss-phone-7';
const SHELL=['record.html','record.js','record.css','recworklet.js','phonefile.js','style.css','phone.webmanifest','phone-icon-192.png','phone-icon-512.png',
'phonedaw.js','phonedaw.css','sheet.css',
'vkeys.js','vkeys.css',
'video.js',
'voice.js','voice.css','icons.js',
'bars.js',
'ask.js','tip.js'];
self.addEventListener('install',(e)=>{e.waitUntil(caches.open(CACHE).then((c)=>c.addAll(SHELL)).then(()=>self.skipWaiting()));});
self.addEventListener('activate',(e)=>{
e.waitUntil(caches.keys().then((ks)=>Promise.all(ks.filter((k)=>k!==CACHE).map((k)=>caches.delete(k)))).then(()=>self.clients.claim()));
});
self.addEventListener('fetch',(e)=>{
const u=new URL(e.request.url);
const name=u.pathname.replace(/^\//,'');
if(e.request.method==='GET'&&u.origin===location.origin&&SHELL.includes(name))e.respondWith(fresh(e.request,name));
});
async function fresh(req,name){
const cache=await caches.open(CACHE);
const kept=await cache.match(name);
try{
const r=await Promise.race([fetch(req),new Promise((res,rej)=>setTimeout(()=>rej(new Error('slow')),kept?3000:15000))]);
if(r.type==='opaqueredirect')return r;
if(r.ok){await cache.put(name,r.clone());return r;}
return kept||r;
}catch(err){
if(kept)return kept;
throw err;
}
}
