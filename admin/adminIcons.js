// 관리자 페이지에서 쓰는 작은 그림들(직접 그린 아이콘). 안전한 고정 그림이라 innerHTML 로 넣어요.
const P = {
  users: '<circle cx="9" cy="8" r="3.4" fill="currentColor"/><path d="M2.5 19c0-3.6 2.9-6 6.5-6s6.5 2.4 6.5 6z" fill="currentColor"/><circle cx="17" cy="9" r="2.7" fill="currentColor" opacity=".6"/><path d="M16.5 13.2c3 0 5 1.9 5 4.8h-4.2c0-1.9-.6-3.5-1.7-4.6z" fill="currentColor" opacity=".6"/>',
  mega: '<path d="M3 10v4a1 1 0 0 0 1 1h2l5 4V5L6 9H4a1 1 0 0 0-1 1z" fill="currentColor"/><path d="M14 8.5a5 5 0 0 1 0 7M16.5 6a8.5 8.5 0 0 1 0 12" stroke="currentColor" stroke-width="2" stroke-linecap="round" fill="none"/>',
  eyeoff: '<path d="M2 12s3.6-6.5 10-6.5S22 12 22 12s-3.6 6.5-10 6.5S2 12 2 12z" fill="currentColor" opacity=".85"/><circle cx="12" cy="12" r="3" fill="#fff"/><path d="M4 4l16 16" stroke="#fff" stroke-width="3" stroke-linecap="round"/><path d="M4 4l16 16" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>',
  warn: '<path d="M12 3 2 20h20z" fill="currentColor" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/><path d="M12 9v5" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/><circle cx="12" cy="17" r="1.4" fill="#fff"/>',
  search: '<circle cx="10.5" cy="10.5" r="6" fill="none" stroke="currentColor" stroke-width="2.6"/><path d="M15 15l5.5 5.5" stroke="currentColor" stroke-width="2.8" stroke-linecap="round"/>',
  filter: '<path d="M3 4h18l-7 8.5V19l-4 2v-8.5z" fill="currentColor"/>',
  mail: '<rect x="3" y="5" width="18" height="14" rx="2.5" fill="currentColor" opacity=".35"/><path d="M4 7l8 6 8-6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  cal: '<rect x="3.5" y="5" width="17" height="15" rx="3" fill="currentColor"/><path d="M8 3v4M16 3v4" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/><rect x="7" y="11" width="3" height="3" rx=".8" fill="#fff"/><rect x="12" y="11" width="3" height="3" rx=".8" fill="#fff"/><rect x="7" y="15.5" width="3" height="2.5" rx=".8" fill="#fff"/>',
  clock: '<circle cx="12" cy="12" r="9" fill="currentColor"/><path d="M12 7v5.5l3.5 2" stroke="#fff" stroke-width="2.2" stroke-linecap="round" fill="none"/>',
  doc: '<path d="M6 3h8l5 5v12a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z" fill="currentColor"/><path d="M8.5 12h7M8.5 15.5h7" stroke="#fff" stroke-width="1.8" stroke-linecap="round"/>',
  chat: '<path d="M4 5h16a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-8l-5 4v-4H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z" fill="currentColor"/><circle cx="8.5" cy="11" r="1.3" fill="#fff"/><circle cx="12" cy="11" r="1.3" fill="#fff"/><circle cx="15.5" cy="11" r="1.3" fill="#fff"/>',
  heart: '<path d="M12 21s-8-5.2-8-11a4.6 4.6 0 0 1 8-3 4.6 4.6 0 0 1 8 3c0 5.8-8 11-8 11z" fill="currentColor"/>',
  check: '<circle cx="12" cy="12" r="9.5" fill="currentColor"/><path d="M7.5 12.3l3 3 6-6.3" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
  coin: '<ellipse cx="12" cy="17" rx="8" ry="3.6" fill="currentColor"/><ellipse cx="12" cy="13" rx="8" ry="3.6" fill="currentColor" opacity=".8"/><ellipse cx="12" cy="9" rx="8" ry="3.6" fill="currentColor" opacity=".6"/>',
  coinbig: '<circle cx="12" cy="12" r="10" fill="currentColor"/><circle cx="12" cy="12" r="6.5" fill="none" stroke="#fff" stroke-width="1.6" opacity=".8"/><path d="M12 8v8M9.8 10c0-1 1-1.6 2.2-1.6s2.2.6 2.2 1.5c0 2-4.4 1-4.4 3 0 1 1 1.6 2.2 1.6s2.2-.6 2.2-1.6" stroke="#fff" stroke-width="1.5" fill="none" stroke-linecap="round"/>',
  gift: '<rect x="3.5" y="9" width="17" height="11" rx="2" fill="currentColor"/><rect x="2.5" y="6.5" width="19" height="4.5" rx="1.5" fill="currentColor" opacity=".8"/><path d="M12 6.5V20" stroke="#fff" stroke-width="2"/><path d="M12 6.5C9 6.5 7 5 8 3.8c1.2-1.4 4 .6 4 2.7zM12 6.5c3 0 5-1.5 4-2.7-1.2-1.4-4 .6-4 2.7z" fill="currentColor"/>',
  home: '<path d="M3 11.5 12 4l9 7.5V20a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z" fill="currentColor"/>',
  crown: '<path d="M3 8l4.5 4L12 5l4.5 7L21 8l-2 11H5z" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"/>',
  chev: '<path d="M7 10l5 5 5-5" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
  go: '<path d="M9 6l6 6-6 6" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
};
export function ico(name, cls = '') {
  const s = document.createElement('span');
  s.className = `ai ${cls}`.trim();
  s.setAttribute('aria-hidden', 'true');
  s.innerHTML = `<svg viewBox="0 0 24 24" width="100%" height="100%">${P[name] || ''}</svg>`;
  return s;
}

// 머리 위 마술모자 아이콘 마스코트(직접 그린 그림)
export function mascot() {
  const s = document.createElement('span');
  s.className = 'adm-mascot';
  s.setAttribute('aria-hidden', 'true');
  s.innerHTML = '<svg viewBox="0 0 120 120" width="100%" height="100%">'
    + '<path d="M22 46c-8 12-8 34 4 48 4 5 10 4 8-3-4-12-3-30 6-42z" fill="#f2b84b" stroke="#a8671f" stroke-width="2.5" stroke-linejoin="round"/>'
    + '<circle cx="62" cy="68" r="34" fill="#ffe3cf" stroke="#a8671f" stroke-width="2.5"/>'
    + '<path d="M30 58c8-16 28-22 44-16 12 4 20 12 22 22-14-6-30-8-44-4-8 2-16 2-22-2z" fill="#f2b84b" stroke="#a8671f" stroke-width="2.5" stroke-linejoin="round"/>'
    + '<ellipse cx="50" cy="72" rx="3.6" ry="5" fill="#4a2d2d"/><ellipse cx="74" cy="72" rx="3.6" ry="5" fill="#4a2d2d"/>'
    + '<circle cx="51.2" cy="70" r="1.3" fill="#fff"/><circle cx="75.2" cy="70" r="1.3" fill="#fff"/>'
    + '<ellipse cx="42" cy="82" rx="6" ry="3.6" fill="#ff8fa6" opacity=".55"/><ellipse cx="82" cy="82" rx="6" ry="3.6" fill="#ff8fa6" opacity=".55"/>'
    + '<path d="M54 86q8 8 16 0z" fill="#e0516b" stroke="#a8431f" stroke-width="1.6" stroke-linejoin="round"/>'
    + '<path d="M26 44q36 8 72 0l-4-8q-32 8-64 0z" fill="#5b3b9a" stroke="#3a2470" stroke-width="2.5" stroke-linejoin="round"/>'
    + '<path d="M36 38q6-24 30-30 2 14 0 30z" fill="#6c4bb5" stroke="#3a2470" stroke-width="2.5" stroke-linejoin="round"/>'
    + '<rect x="35" y="33" width="32" height="6" fill="#f6c453"/>'
    + '<path d="M84 22l2.4 5.2 5.6.8-4 4 1 5.6-5-2.7-5 2.7 1-5.6-4-4 5.6-.8z" fill="#ffd84d" stroke="#e0a520" stroke-width="1.5" stroke-linejoin="round"/>'
    + '</svg>';
  return s;
}
