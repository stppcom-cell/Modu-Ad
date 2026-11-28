// 내 위치를 다른 지도앱(구글/네이버/카카오)에서 열어 보는 바로가기 (모두 무료, 주소만 만들어 새 창으로 열어요)
import { h } from './dom.js';

export function mapUrls(lat, lng, name = '') {
  const q = encodeURIComponent(name || `${lat},${lng}`);
  const n = encodeURIComponent((name || '위치').replace(/[,\/]/g, ' '));
  return {
    google: `https://www.google.com/maps/search/?api=1&query=${lat},${lng}`,
    naver: name ? `https://map.naver.com/p/search/${q}` : `https://map.naver.com/p?c=16.00,${lng},${lat},0,0,0,dh`,
    kakao: `https://map.kakao.com/link/map/${n},${lat},${lng}`,
  };
}

/** 🌏 구글지도 · 🟢 네이버지도 · 💛 카카오맵 버튼 줄 (update 로 좌표를 바꿀 수 있어요) */
export function mapLinks(lat, lng, name = '') {
  const items = [['google', '🌏', '구글지도'], ['naver', '🟢', '네이버지도'], ['kakao', '💛', '카카오맵']];
  const links = items.map(([k, emoji, label]) => h('a', { class: 'map-link', target: '_blank', rel: 'noopener noreferrer' },
    h('span', { class: 'emoji', 'aria-hidden': 'true' }, emoji), label));
  const el = h('div', { class: 'map-links' }, links);
  function update(la, ln, nm = '') {
    if (la == null) { el.classList.add('hidden'); return; }
    el.classList.remove('hidden');
    const u = mapUrls(la, ln, nm);
    links.forEach((a, i) => { a.href = u[items[i][0]]; });
  }
  update(lat, lng, name);
  return { el, update };
}
