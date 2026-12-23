// 서비스 워커: 앱 파일(코드/아이콘/지역목록)을 기기에 저장해서 두 번째 방문부터 빠르고 데이터를 거의 안 써요.
// 로그인/DB 통신(supabase.co)은 절대 저장하지 않아요 (개인정보 보호).
// 앱을 업데이트했는데 옛날 화면이 보이면 아래 VERSION 숫자만 올려 주세요.
const VERSION = 'v100';
const CACHE = `modu-ad-${VERSION}`;

self.addEventListener('install', (e) => { self.skipWaiting(); });

self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});

self.addEventListener('fetch', (e) => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== location.origin) return; // 다른 사이트(DB, 지도 등)는 건드리지 않음
  if (url.pathname.endsWith('config.js')) return;
  // 네트워크 우선, 실패(오프라인)하면 저장본 사용
  e.respondWith(
    fetch(req).then((res) => {
      if (res.ok) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put(req, copy)); }
      return res;
    }).catch(() => caches.match(req).then((r) => r || caches.match('index.html'))),
  );
});
