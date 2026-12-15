'use strict';
const VERSION='teyvat-shell-1.0.1';
const base=self.registration.scope;
const shell=['./','index.html','styles.css?v=101','app.js?v=100','catalog.js?v=101','builds.js?v=07','enka.js?v=100','planner.js?v=101','export.js?v=100','navigation.js?v=072','diary.js?v=101','archive-data.js?v=101','archive.js?v=101','manifest.webmanifest','icon-192.png','icon-512.png','icon-maskable.png'];
const sdk='https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.89.0';
const urls=new Set(shell.map(x=>new URL(x,base).href));
self.addEventListener('install',e=>e.waitUntil((async()=>{const c=await caches.open(VERSION);await c.addAll(shell.map(x=>new Request(new URL(x,base),{cache:'reload'})));const ctl=new AbortController(),timer=setTimeout(()=>ctl.abort(),12000);try{const r=await fetch(new Request(sdk,{mode:'no-cors',cache:'reload',signal:ctl.signal}));if(r.ok||r.type==='opaque')await c.put(sdk,r)}catch{}finally{clearTimeout(timer)} })()));
self.addEventListener('activate',e=>e.waitUntil((async()=>{for(const key of await caches.keys())if(key.startsWith('teyvat-shell-')&&key!==VERSION)await caches.delete(key);await self.clients.claim()})()));
self.addEventListener('message',e=>{if(e.data==='ACTIVATE_UPDATE')self.skipWaiting()});
self.addEventListener('fetch',e=>{const req=e.request;if(req.method!=='GET')return;const url=new URL(req.url);if(req.mode==='navigate'&&url.origin===new URL(base).origin&&(url.pathname===new URL(base).pathname||url.pathname===new URL('index.html',base).pathname)){e.respondWith((async()=>{const c=await caches.open(VERSION);return (await c.match(new URL('index.html',base)))||fetch(req)})());return}if(urls.has(req.url)||req.url===sdk){e.respondWith((async()=>{const c=await caches.open(VERSION),cached=await c.match(req.url);if(cached)return cached;const r=await fetch(req);if(r.ok||r.type==='opaque')await c.put(req.url,r.clone());return r})());}});
// Never intercept Supabase, Enka, authentication, or private API responses.
