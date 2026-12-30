const CACHE='wish-shell-v4';
const ASSETS=['./','./index.html','./styles.css?v=4','./app.js?v=4','./config.js?v=4','./qr.js','./manifest.webmanifest','./assets/logo.png','./assets/icon-192.png','./assets/icon-512.png'];
self.addEventListener('install',event=>event.waitUntil(
  caches.open(CACHE).then(c=>c.addAll(ASSETS.map(p=>new Request(new URL(p,self.registration.scope),{cache:'reload'})))).then(()=>self.skipWaiting())
));
self.addEventListener('activate',event=>event.waitUntil(
  caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('wish-shell-')&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())
));
self.addEventListener('fetch',event=>{
  const r=event.request,u=new URL(r.url);
  // Solo se cachea la interfaz estática, nunca los datos ni las sesiones de Supabase.
  if(r.method!=='GET'||u.origin!==self.location.origin)return;
  if(r.mode==='navigate'){
    event.respondWith(fetch(r,{cache:'no-cache'}).catch(()=>caches.match('./index.html')));
    return;
  }
  if(!ASSETS.some(p=>new URL(p,self.registration.scope).href===u.href))return;
  event.respondWith(fetch(r,{cache:'no-cache'}).then(res=>{
    if(res.ok){const copy=res.clone();event.waitUntil(caches.open(CACHE).then(c=>c.put(r,copy)))}
    return res;
  }).catch(()=>caches.match(r)));
});
