// 외부 라이브러리(Supabase, 지도)를 "필요할 때만" 불러와요 → 첫 화면이 빠르고 데이터도 절약.
// 1순위: 내 서버의 web/vendor/ (scripts/vendor.mjs 로 내려받음, 오프라인/안드로이드에서도 동작)
// 2순위: 공개 CDN
const jobs = new Map();

function loadOne(el, url) {
  return new Promise((resolve, reject) => {
    el.onload = () => resolve(url);
    el.onerror = () => reject(new Error(`load_failed:${url}`));
    el.src = url;
    el.href = url;
    document.head.append(el);
  });
}

async function tryUrls(make, urls) {
  let lastErr;
  for (const u of urls) {
    try {
      return await loadOne(make(), u);
    } catch (e) {
      lastErr = e;
    }
  }
  throw lastErr;
}

export function loadScript(key, urls) {
  if (!jobs.has(key)) jobs.set(key, tryUrls(() => Object.assign(document.createElement('script'), { async: true }), urls));
  return jobs.get(key);
}

export function loadStyle(key, urls) {
  if (!jobs.has(key)) jobs.set(key, tryUrls(() => Object.assign(document.createElement('link'), { rel: 'stylesheet' }), urls));
  return jobs.get(key);
}

export async function loadLeaflet() {
  await Promise.all([
    loadStyle('leaflet-css', ['vendor/leaflet.css', 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.css']),
    loadScript('leaflet-js', ['vendor/leaflet.js', 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.js']),
  ]);
  return window.L;
}
