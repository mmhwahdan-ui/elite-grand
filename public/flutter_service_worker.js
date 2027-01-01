const APP_CACHE = 'elite-grand-app-v89';
const IMMUTABLE_CACHE = 'elite-grand-static-v3';

// Pre-cache ONLY tiny shell assets (~15 KB total) so SW install NEVER competes
// with the app's startup bandwidth. Heavy renderer WASM & fonts are cached
// on-demand into IMMUTABLE_CACHE and survive all future app updates!
const PRECACHE_SHELL = [
  './',
  'index.html',
  'manifest.json',
  'favicon.png',
];

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(
    caches.open(APP_CACHE).then(async (cache) => {
      await Promise.allSettled(
        PRECACHE_SHELL.map((asset) => cache.add(asset).catch(() => {}))
      );
    })
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((cacheNames) => {
      return Promise.all(
        cacheNames.map((name) => {
          // Keep current APP_CACHE and permanent IMMUTABLE_CACHE (WASM + fonts + icons)
          if (name !== APP_CACHE && name !== IMMUTABLE_CACHE) {
            console.log('[SW] Purging old app cache:', name);
            return caches.delete(name);
          }
        })
      );
    }).then(() => self.clients.claim())
      .then(() => self.clients.matchAll({ type: 'window', includeUncontrolled: true }))
      .then((clients) => {
        for (const client of clients) {
          try {
            client.postMessage({ type: 'EG_FORCE_UPDATE', cache: APP_CACHE });
          } catch (_) {}
        }
      })
  );
});

function isImmutableAsset(url) {
  const p = url.pathname;
  // NEVER freeze Flutter's tree-shaken icon fonts in IMMUTABLE_CACHE because they change on every build!
  if (p.includes('MaterialIcons') || p.includes('CupertinoIcons')) {
    return false;
  }
  return (
    url.hostname.includes('fonts.googleapis.com') ||
    url.hostname.includes('fonts.gstatic.com') ||
    p.includes('/canvaskit/') ||
    p.includes('/assets/fonts/') ||
    p.includes('/assets/images/') ||
    p.includes('/icons/') ||
    p.endsWith('.ttf') ||
    p.endsWith('.otf') ||
    p.endsWith('.woff2') ||
    p.endsWith('.png') ||
    p.endsWith('.jpg') ||
    p.endsWith('.svg')
  );
}

function isAppBundleAsset(event, url) {
  const p = url.pathname;
  return (
    event.request.mode === 'navigate' ||
    p.endsWith('/') ||
    p.endsWith('index.html') ||
    p.endsWith('flutter_bootstrap.js') ||
    p.endsWith('flutter.js') ||
    p.endsWith('main.dart.js') ||
    p.endsWith('main.dart.wasm') ||
    p.endsWith('main.dart.mjs') ||
    p.endsWith('version.json') ||
    p.endsWith('manifest.json')
  );
}

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);

  // 1. NEVER cache Firebase RTDB, local APIs, app_version.json, or non-GET requests
  if (
    url.hostname.includes('firebaseio.com') ||
    url.pathname.includes('/api/') ||
    url.pathname.endsWith('app_version.json') ||
    url.pathname.endsWith('sw.js') ||
    event.request.method !== 'GET'
  ) {
    return;
  }

  // 2. Intercept external CanvasKit CDN requests and serve local cached version
  if (url.hostname.includes('gstatic.com') && url.pathname.includes('canvaskit')) {
    const filename = url.pathname.split('/').pop();
    event.respondWith(
      caches.open(IMMUTABLE_CACHE).then(async (cache) => {
        const cached =
          (await cache.match(`canvaskit/${filename}`, { ignoreSearch: true })) ||
          (await cache.match(event.request, { ignoreSearch: true }));
        if (cached) return cached;
        const res = await fetch(event.request);
        if (res && res.status === 200) {
          cache.put(event.request, res.clone());
        }
        return res;
      })
    );
    return;
  }

  // 3. Immutable static assets (CanvasKit/Skwasm WASM, Google Fonts, Icons, Images):
  //    Strict Cache-First in IMMUTABLE_CACHE (0 ms on repeat visits, survives app updates!)
  if (isImmutableAsset(url)) {
    event.respondWith(
      caches.open(IMMUTABLE_CACHE).then(async (cache) => {
        const cached = await cache.match(event.request, { ignoreSearch: true });
        if (cached) return cached;
        try {
          const res = await fetch(event.request);
          if (res && res.status === 200) {
            cache.put(event.request, res.clone());
          }
          return res;
        } catch (err) {
          if (url.hostname.includes('fonts.googleapis.com')) {
            return new Response('', { status: 200, headers: { 'Content-Type': 'text/css' } });
          }
          throw err;
        }
      })
    );
    return;
  }

  // 4. App shell & compiled bundle (index.html, flutter_bootstrap.js, main.dart.js / .wasm / .mjs):
  //    - If URL has explicit ?v= cache-buster on navigation, use Network-First so update links load fresh immediately.
  //    - Otherwise: Instant Cache-First + Silent Background Revalidation (Stale-While-Revalidate)
  //      so repeat opens boot in < 1 second without waiting to re-download 5+ MB!
  if (isAppBundleAsset(event, url)) {
    const forceNetwork = event.request.mode === 'navigate' && url.searchParams.has('v');
    const bustUrl = new URL(event.request.url);
    bustUrl.searchParams.set('_swv', APP_CACHE);
    const freshFetch = () => fetch(bustUrl.toString(), { cache: 'no-store' });

    if (forceNetwork) {
      event.respondWith(
        caches.open(APP_CACHE).then(async (cache) => {
          try {
            const netRes = await freshFetch();
            if (netRes && netRes.status === 200) {
              cache.put('index.html', netRes.clone());
              cache.put('./', netRes.clone());
            }
            return netRes;
          } catch (_) {
            return (
              (await cache.match('index.html', { ignoreSearch: true })) ||
              (await cache.match('./', { ignoreSearch: true })) ||
              fetch(event.request)
            );
          }
        })
      );
      return;
    }

    event.respondWith(
      caches.open(APP_CACHE).then(async (cache) => {
        const cached = await cache.match(event.request, { ignoreSearch: true });
        const networkPromise = freshFetch()
          .then((netRes) => {
            if (netRes && netRes.status === 200) {
              cache.put(event.request, netRes.clone());
            }
            return netRes;
          })
          .catch(() => null);

        if (cached) {
          // Serve instantaneously from local disk while updating cache silently in background
          event.waitUntil(networkPromise);
          return cached;
        }

        const netRes = await networkPromise;
        if (netRes) return netRes;

        if (event.request.mode === 'navigate') {
          const fallback =
            (await cache.match('index.html', { ignoreSearch: true })) ||
            (await cache.match('./', { ignoreSearch: true }));
          if (fallback) return fallback;
        }
        return fetch(event.request);
      })
    );
    return;
  }

  // 5. Any other GET asset: Cache-First with network fallback
  event.respondWith(
    caches.open(APP_CACHE).then(async (cache) => {
      const cached = await cache.match(event.request, { ignoreSearch: true });
      if (cached) return cached;
      const res = await fetch(event.request);
      if (res && res.status === 200) {
        cache.put(event.request, res.clone());
      }
      return res;
    })
  );
});

// ==========================================
// Background Notifications & Lock-Screen Alerts Engine
// ==========================================
const FIREBASE_DB_URL = 'https://elite-grand-nursing-default-rtdb.firebaseio.com/elite_grand.json';
const FIREBASE_TS_URL = 'https://elite-grand-nursing-default-rtdb.firebaseio.com/elite_grand/lastUpdated.json';
const FIREBASE_API_KEY = 'AIzaSyDY45ivuH8KAnsozvdJhjkGqVYqDMJTTXU';

let swFirebaseToken = null;
let swFirebaseTokenExp = 0;

async function getSwFirebaseToken() {
  if (swFirebaseToken && Date.now() < swFirebaseTokenExp) return swFirebaseToken;
  try {
    const res = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${FIREBASE_API_KEY}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ returnSecureToken: true }),
    });
    if (!res.ok) return null;
    const data = await res.json();
    if (data && data.idToken) {
      swFirebaseToken = data.idToken;
      const expSec = parseInt(data.expiresIn || '3600', 10);
      swFirebaseTokenExp = Date.now() + Math.max(60, expSec - 300) * 1000;
      return swFirebaseToken;
    }
  } catch (_) {}
  return null;
}

let swUserRole = 'unknown'; // 'nurse' | 'admin'
let swLastCheckedTs = null;
let swOffersBlocked = false;

self.addEventListener('message', (event) => {
  const data = event.data;
  if (!data || typeof data !== 'object') return;
  if (data.type === 'SYNC_SW_STATE') {
    if (data.role) swUserRole = data.role;
    if (data.lastUpdated) swLastCheckedTs = data.lastUpdated;
    if (typeof data.offersBlocked === 'boolean') swOffersBlocked = data.offersBlocked;
  }
});

// Clicking any OS notification opens or focuses Elite Grand immediately
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      for (const client of clientList) {
        if ('focus' in client) {
          return client.focus();
        }
      }
      if (self.clients.openWindow) {
        return self.clients.openWindow('./');
      }
    })
  );
});

// Periodic Background Sync for installed PWAs (checks Firebase even when app window is closed)
self.addEventListener('periodicsync', (event) => {
  if (event.tag === 'elite-grand-bg-check') {
    event.waitUntil(checkFirebaseInBackground());
  }
});

async function checkFirebaseInBackground() {
  try {
    const tok = await getSwFirebaseToken();
    const authSuffix = tok ? `?auth=${encodeURIComponent(tok)}` : '';
    const tsRes = await fetch(`${FIREBASE_TS_URL}${authSuffix}`, { cache: 'no-store' });
    if (!tsRes.ok) return;
    const rawTs = (await tsRes.text()).trim().replace(/"/g, '');
    if (!rawTs || rawTs === 'null') return;
    if (swLastCheckedTs && swLastCheckedTs === rawTs) return;
    swLastCheckedTs = rawTs;

    // Only notify if no visible app tab is already active on screen
    const clients = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    const hasVisibleClient = clients.some((c) => c.visibilityState === 'visible');
    if (hasVisibleClient) return;

    const dbRes = await fetch(`${FIREBASE_DB_URL}${authSuffix}`, { cache: 'no-store' });
    if (!dbRes.ok) return;
    const data = await dbRes.json();
    if (!data) return;

    if (swUserRole === 'nurse') {
      // Do NOT notify active-case or blocked nurses about new case opportunities!
      if (!swOffersBlocked) {
        const openOffers = (Array.isArray(data.caseOffers) ? data.caseOffers : []).filter((o) => o && o.status === 'open');
        if (openOffers.length > 0) {
          const latest = openOffers[0];
          await self.registration.showNotification('📢 فرصة حالة تمريض جديدة - إيليت جراند', {
            body: `${latest.title || 'حالة جديدة'} • ${latest.city || ''} ${latest.area || ''} (${latest.nurseDailyPrice || 0} ج/يوم)`,
            icon: 'icons/Icon-192.png',
            badge: 'icons/Icon-192.png',
            vibrate: [300, 120, 300, 120, 400],
            renotify: true,
            requireInteraction: true,
            silent: false,
            tag: 'eg-bg-offer-' + (latest.id || 'latest'),
          });
        }
      }
    } else if (swUserRole === 'admin') {
      // Priority 1: Fresh Active Leakage Radar Alerts ONLY (within last 30 mins, not dismissed, not deleted!)
      const delSet = new Set(Array.isArray(data.deletedIds) ? data.deletedIds : []);
      const nowMs = Date.now();
      const activeLeakage = (Array.isArray(data.leakageAlerts) ? data.leakageAlerts : []).filter((a) => {
        if (!a || a.isDismissed || delSet.has(a.id)) return false;
        const detMs = a.detectedAt ? Date.parse(a.detectedAt) : 0;
        return detMs > 0 && Math.abs(nowMs - detMs) <= 30 * 60 * 1000;
      });
      if (activeLeakage.length > 0) {
        const topLeak = activeLeakage[0];
        const isSim = (topLeak.id || '').startsWith('sim_');
        const distPart = topLeak.distanceMeters > 0 ? ` | المسافة: ${Math.round(topLeak.distanceMeters)} متر` : '';
        await self.registration.showNotification(
          isSim ? '🧪 اختبار رادار التسريب — إيليت جراند' : '🚨 إنذار رادار تسريب حالة — إيليت جراند',
          {
            body: `الممرض: ${topLeak.nurseName || 'مقدم خدمة'} | الحالة: ${topLeak.clientName || ''}${distPart}${topLeak.notes ? ' | ' + topLeak.notes : ''}`,
            icon: 'icons/Icon-192.png',
            badge: 'icons/Icon-192.png',
            vibrate: [500, 150, 500, 150, 700],
            renotify: true,
            requireInteraction: true,
            silent: false,
            tag: 'eg-bg-leakage-' + (topLeak.id || 'latest'),
          }
        );
      }
      const notifs = Array.isArray(data.notifications) ? data.notifications : [];
      if (notifs.length > 0) {
        const latest = notifs[0];
        const isLeakNotif = latest.actionType === 'leakage_alert';
        await self.registration.showNotification(
          isLeakNotif ? '🚨 رادار تسريب الحالات - إيليت جراند' : '🔔 إشعار جديد - إيليت جراند',
          {
            body: `${latest.title || 'تحديث جديد'}: ${latest.description || ''}`,
            icon: 'icons/Icon-192.png',
            badge: 'icons/Icon-192.png',
            vibrate: isLeakNotif ? [500, 150, 500, 150, 700] : [250, 120, 250, 120, 350],
            renotify: true,
            requireInteraction: true,
            silent: false,
            tag: 'eg-bg-admin-' + (latest.id || 'latest'),
          }
        );
      }
    }
  } catch (_) {}
}
