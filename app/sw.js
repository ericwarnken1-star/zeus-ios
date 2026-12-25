/* Offline-Betrieb: nur die eigenen Dateien der App. Server-Antworten, Karten und Fotos werden nie gespeichert. */
const V = 'digifit-1';
const FILES = ['./', 'css/app.css', '../fonts.css', 'manifest.webmanifest', 'icons/icon-192.png', 'data/uebungsbilder.json', ...['data', 'core', 'logic', 'cloud', 'watch', 'heart', 'map', 'uebungsbild', 'ui-home', 'ui-wheel', 'ui-training', 'ui-food', 'ui-coach', 'ui-wellness', 'ui-watch', 'ui-stats', 'ui-account', 'app', 'bp-reader'].map(x => `js/${x}.js`), ...['regular', 'medium', 'semibold', 'bold', 'extrabold'].map(x => `fonts/inter_${x}.ttf`)];
self.addEventListener('install', e => e.waitUntil(caches.open(V).then(c => c.addAll(FILES.map(f => new Request(f, { cache: 'reload' })))).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x.startsWith('digifit-') && x !== V).map(x => caches.delete(x)))).then(() => self.clients.claim())));
/* Zuerst das Netz, damit neue Versionen sofort ankommen; ohne Netz die gespeicherte Fassung */
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url), root = new URL('./', self.registration.scope), base = new URL('../', root).pathname; if (e.request.method !== 'GET' || u.origin !== location.origin || !u.pathname.startsWith(base) || u.pathname.endsWith('/alt.html')) return; const app = u.pathname.startsWith(root.pathname), shared = u.pathname === base + 'fonts.css' || u.pathname.startsWith(base + 'fonts/'); if (!app && !shared) return;
  const nav = e.request.mode === 'navigate', key = nav ? './' : e.request, big = /\.(ttf|woff2|bin|png)$/.test(u.pathname);
  e.respondWith((async () => { const c = await caches.open(V), hit = await c.match(key, { ignoreSearch: true }); if (big && hit) return hit; try { const r = await fetch(e.request, big || nav ? {} : { cache: 'no-cache' }); if (r.ok) c.put(key, r.clone()); return r; } catch (x) { if (hit) return hit; throw x; } })());
});
