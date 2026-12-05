/* UNISON LAB: only public offline fallback assets are cached. */
const CACHE='unison-lab-pwa-086';
const BASE=new URL('./',self.location.href);
const OFFLINE=new URL('offline.html',BASE).href;
self.addEventListener('install',event=>{event.waitUntil(caches.open(CACHE).then(c=>c.addAll([OFFLINE,new URL('app-icon.svg',BASE).href])))});
self.addEventListener('activate',event=>{event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('unison-lab-pwa-')&&k!==CACHE).map(k=>caches.delete(k)))))});
self.addEventListener('fetch',event=>{const req=event.request,url=new URL(req.url);if(req.method!=='GET'||url.origin!==BASE.origin||!url.pathname.startsWith(BASE.pathname))return;if(req.mode==='navigate'){event.respondWith(fetch(req).catch(()=>caches.open(CACHE).then(c=>c.match(OFFLINE)).then(r=>r||Response.error())))}else if(url.href===new URL('app-icon.svg',BASE).href){event.respondWith(fetch(req).catch(()=>caches.open(CACHE).then(c=>c.match(req)).then(r=>r||Response.error())))}});