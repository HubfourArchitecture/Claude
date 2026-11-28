// Minimal service worker for the capability probe: caches nothing personal,
// only answers a ping so the page can verify SW messaging works.
self.addEventListener('install', (e) => { self.skipWaiting(); });
self.addEventListener('activate', (e) => { e.waitUntil(self.clients.claim()); });
self.addEventListener('message', (e) => {
  if (e.data === 'ping' && e.source) { e.source.postMessage('pong'); }
});
self.addEventListener('fetch', () => { /* pass-through; presence of a fetch handler is a PWA install criterion */ });
