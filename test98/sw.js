/* Gridiron Legends test98 service worker: instant repeat loads, no quality change.
   Shell precached; same-origin assets cache-first with background revalidate;
   navigations stale-while-revalidate so a new publish lands next visit. */
const CACHE='gl-test98-v1';
const SHELL=['./','index.html','manifest.webmanifest','favicon.png','apple-touch-icon.png','icon-192.png','icon-512.png',
 'vendor/three.module.js','vendor/three.core.js','vendor/addons/loaders/GLTFLoader.js',
 'vendor/addons/utils/BufferGeometryUtils.js','vendor/addons/utils/SkeletonUtils.js'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(CACHE).then(c=>c.addAll(SHELL)).then(()=>self.skipWaiting()));});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k.startsWith('gl-test98-')&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()));});
self.addEventListener('fetch',e=>{
  const req=e.request;
  if(req.method!=='GET')return;
  const url=new URL(req.url);
  if(url.origin!==self.location.origin)return;
  e.respondWith(caches.open(CACHE).then(async cache=>{
    const hit=await cache.match(req,{ignoreSearch:req.mode==='navigate'});
    const net=fetch(req).then(res=>{
      if(res&&res.ok&&res.type==='basic')cache.put(req,res.clone()).catch(()=>{});
      return res;
    }).catch(()=>hit);
    if(hit){/* immutable per-build assets: pure cache-first. Navigation + shared ../models revalidate in background. */if(req.mode==='navigate'||!url.pathname.includes('/test98/'))e.waitUntil(net.catch(()=>{}));return hit;}
    return net;
  }));
});
