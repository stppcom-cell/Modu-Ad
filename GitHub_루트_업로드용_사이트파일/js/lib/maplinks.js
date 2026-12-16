// 지명/주소 글자로 구글지도 · 네이버지도 · 카카오맵을 "팝업 창"으로 열어 줘요 (모두 무료, 지도를 글 안에 넣지 않아요)
//  - 폰(안드로이드 앱): 앱 안의 팝업 브라우저로 열려요 (닫으면 글로 돌아옴)
//  - 웹: 화면 가운데 작은 팝업 창으로 열려요 (팝업이 막혀 있으면 새 탭으로 열어요)
import { h, toast, icon } from './dom.js';

export function mapUrls(place) {
  const q = encodeURIComponent(String(place || '').trim());
  return {
    google: `https://www.google.com/maps/search/?api=1&query=${q}`,
    naver: `https://map.naver.com/p/search/${q}`,
    kakao: `https://map.kakao.com/?q=${q}`,
  };
}

const isNative = () => !!(window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform());

/** 주소 하나를 팝업으로 열기 */
export async function openPopup(url) {
  if (isNative() && window.Capacitor.Plugins?.Browser) {
    try { await window.Capacitor.Plugins.Browser.open({ url, presentationStyle: 'popover' }); return; } catch { /* 아래 방법으로 */ }
  }
  const w = Math.min(520, screen.availWidth - 40), hh = Math.min(760, screen.availHeight - 80);
  const left = Math.max(0, Math.round((screen.availWidth - w) / 2)), top = Math.max(0, Math.round((screen.availHeight - hh) / 2));
  const win = window.open(url, 'modu_map', `popup=yes,width=${w},height=${hh},left=${left},top=${top},noopener,noreferrer`);
  if (!win) window.open(url, '_blank', 'noopener,noreferrer');
}

/** 깔끔한 지도 선택 카드: 위치 글자 + (복사) + 지도 3개 */
export function mapLinks(place) {
  const u = mapUrls(place);
  const items = [
    ['google', '구', '구글지도', 'Google Maps', '#4285f4'],
    ['naver', '네', '네이버지도', 'Naver Map', '#03c75a'],
    ['kakao', '카', '카카오맵', 'Kakao Map', '#f7c600'],
  ];
  const copy = async () => { try { await navigator.clipboard.writeText(place); toast('주소를 복사했어요'); } catch { toast('복사하지 못했어요'); } };
  return h('div', { class: 'map-sheet' },
    h('div', { class: 'ms-place' }, h('span', { class: 'ms-pin' }, icon('pin', 18)), h('span', { class: 'ms-name' }, place),
      h('button', { type: 'button', class: 'ms-copy', onclick: copy }, '복사')),
    h('div', { class: 'ms-list' }, items.map(([k, ch, label, sub, color]) =>
      h('button', { type: 'button', class: 'ms-item', onclick: () => openPopup(u[k]) },
        h('span', { class: 'ms-dot', style: { background: color, color: k === 'kakao' ? '#3b2b00' : '#fff' } }, ch),
        h('span', { class: 'ms-txt' }, h('b', null, label), h('small', null, sub)),
        h('span', { class: 'ms-go' }, icon('chevronRight', 18))))),
    h('p', { class: 'ms-note' }, '누르면 지도가 팝업으로 열려요'));
}
