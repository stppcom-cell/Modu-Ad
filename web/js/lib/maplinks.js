// 지명/주소 글자로 네이버지도 · 카카오맵 · 구글지도를 "팝업 창"으로 열어 줘요 (모두 무료, 지도를 글 안에 넣지 않아요)
//  - 폰(안드로이드 앱): 앱 안의 팝업 브라우저로 열려요 (닫으면 글로 돌아옴)
//  - 웹: 화면 가운데 작은 팝업 창으로 열려요 (팝업이 막혀 있으면 새 탭으로 열어요)
import { h, icon } from './dom.js';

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

// 지도 선택 창의 하늘·구름·언덕 장식 (직접 그린 SVG라 저작권 문제 없어요)
const CLOUD = '<svg viewBox="0 0 200 90" preserveAspectRatio="xMidYMid meet"><path d="M30 80a26 26 0 0 1-2-52 36 36 0 0 1 68-8 30 30 0 0 1 50 14 24 24 0 0 1 36 22 24 24 0 0 1-8 24z" fill="#fff"/></svg>';
const HILLS = '<svg viewBox="0 0 400 90" preserveAspectRatio="none"><path d="M0 90V44c30-22 70-22 100-6 30-20 66-24 104-6 40-16 84-10 114 8 30-8 56-4 82 10v40z" fill="#c4f0df"/><path d="M0 90V62c40-14 84-12 120 2 40-14 90-16 130-2 40-12 100-10 150 4v24z" fill="#a8e9cf"/></svg>';
const FLOWER = '<svg viewBox="0 0 40 40"><g fill="#fff"><circle cx="20" cy="9" r="6.5"/><circle cx="31" cy="18" r="6.5"/><circle cx="27" cy="31" r="6.5"/><circle cx="13" cy="31" r="6.5"/><circle cx="9" cy="18" r="6.5"/></g><circle cx="20" cy="21" r="5.5" fill="#ffe27a"/></svg>';
const SPROUT = '<svg viewBox="0 0 40 40"><path d="M20 38V22" stroke="#2fb986" stroke-width="4" stroke-linecap="round"/><path d="M20 24C8 24 6 14 8 10c10 0 13 6 12 14zM20 24c10 0 14-8 12-14-10 0-14 6-12 14z" fill="#43d6a1"/></svg>';
const deco = (cls, svg, style) => h('span', { class: `mp-deco ${cls}`, style, 'aria-hidden': 'true', html: svg });

/** 지도 앱 고르기 창: 네이버 → 카카오 → 구글 순서. 누르면 그 지도가 팝업으로 열려요 */
export function openMapChooser(place) {
  const u = mapUrls(place);
  const close = () => { document.removeEventListener('keydown', onKey); overlay.remove(); };
  const onKey = (e) => { if (e.key === 'Escape') close(); };
  const items = [['naver', 'Naver Map'], ['kakao', 'Kakao Map'], ['google', 'Google Maps']];
  const card = h('div', { class: 'map-pop' },
    deco('cloud c1', CLOUD), deco('cloud c2', CLOUD), deco('cloud c3', CLOUD),
    deco('hills', HILLS),
    deco('fl', FLOWER, { left: '12%', bottom: '14px' }), deco('fl s', FLOWER, { right: '10%', bottom: '10px' }),
    deco('sp', SPROUT, { left: '4%', bottom: '38px' }), deco('sp', SPROUT, { left: '28%', bottom: '6px' }), deco('sp', SPROUT, { right: '4%', bottom: '40px' }),
    h('button', { type: 'button', class: 'mp-x', 'aria-label': '닫기', onclick: close }, icon('close', 26)),
    h('div', { class: 'mp-body' },
      h('h3', { class: 'mp-title' }, '지도 앱으로 열기'),
      h('div', { class: 'mp-place' }, icon('pin', 24), h('span', null, place)),
      h('div', { class: 'mp-list' }, items.map(([k, label]) =>
        h('button', { type: 'button', class: 'mp-item', onclick: () => openPopup(u[k]) }, h('span', null, label), icon('external', 24)))),
      h('button', { type: 'button', class: 'mp-cancel', onclick: close }, '취소')));
  const overlay = h('div', { class: 'lucky-overlay', role: 'dialog', 'aria-modal': 'true', 'aria-label': '지도 앱으로 열기', onclick: (e) => { if (e.target === overlay) close(); } }, card);
  document.addEventListener('keydown', onKey);
  document.body.append(overlay);
}
