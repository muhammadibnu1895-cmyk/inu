/* Inu Chicken POS V10 PWA + Web Push */
const CACHE = 'inu-pos-v11.5.6.8';
const SHELL = ['./', './index.html', './manifest.webmanifest', './icon-192.png', './icon-512.png'];
const CDN_HOSTS = new Set(['cdn.jsdelivr.net']);
self.addEventListener('install', event => {
  event.waitUntil(caches.open(CACHE).then(cache => Promise.allSettled(SHELL.map(async path => {const r=await fetch(path,{cache:'reload'});if(r.ok)await cache.put(path,r)}))).then(() => self.skipWaiting()));
});
self.addEventListener('activate', event => {
  event.waitUntil(Promise.all([
    caches.keys().then(keys => Promise.all(keys.filter(k => k.startsWith('inu-pos-') && k !== CACHE).map(k => caches.delete(k)))),
    self.clients.claim()
  ]));
});
self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  if (url.origin === self.location.origin) {
    if (url.pathname.endsWith('/version.json')) { event.respondWith(fetch(event.request,{cache:'no-store'})); return; }
    if (event.request.mode === 'navigate' || url.pathname.endsWith('/index.html')) {
      event.respondWith(fetch(event.request,{cache:'no-store'}).then(async response => {
        const release = url.searchParams.get('release');
        if (release !== null) {
          if (!response.ok || !/^\d+\.\d+\.\d+(?:\.\d+)?$/.test(release)) return new Response('Update belum tersedia',{status:503});
          const html = await response.clone().text();
          if (!html.includes("INU_APP_VERSION='"+release+"'")) return new Response('Update belum tersedia',{status:503});
        }
        if (response.ok) { const copy = response.clone(); try { await (await caches.open(CACHE)).put('./index.html', copy); } catch {} }
        return response;
      }).catch(async () => {if(url.searchParams.has('release'))return new Response('Update belum tersedia',{status:503});return await caches.match('./index.html') || new Response('Offline',{status:503});}));
    } else {
      event.respondWith(caches.match(event.request).then(cached => cached || fetch(event.request)));
    }
  } else if (CDN_HOSTS.has(url.hostname) && url.pathname.includes('/npm/')) {
    event.respondWith(caches.match(event.request).then(cached => cached || fetch(event.request).then(async response => {
      if (response.ok || response.type === 'opaque') {
        const copy = response.clone(); try { await (await caches.open(CACHE)).put(event.request, copy); } catch {}
      }
      return response;
    })));
  }
});
self.addEventListener('push', event => {
  let d = {};
  try { d = event.data?.json() || {}; } catch {}
  event.waitUntil(self.registration.showNotification('Inu Chicken POS', {
    body: d.body || 'Ada pesan baru. Buka POS untuk melihat.',
    icon: './icon-192.png',
    tag: d.tag || 'inu-chat',
    data: {url: new URL('./index.html?open=chat', self.registration.scope).href}
  }));
});
self.addEventListener('notificationclick', event => {
  event.notification.close();
  event.waitUntil(self.clients.openWindow(new URL('./index.html?open=chat', self.registration.scope).href));
});
