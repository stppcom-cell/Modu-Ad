// 마이 화면에 쓰는 알록달록 그림 아이콘 (모두 직접 그린 SVG라 저작권 문제 없어요)
// 사용법: menuIcon('shirt', 44)  → 그림 칸(span)을 돌려줘요. 안에는 우리가 만든 SVG만 들어가요.
import { h } from './dom.js';

const S = '#1b2a4a';   // 외곽선 색 (짙은 남색)
const W = 'stroke-linejoin="round" stroke-linecap="round"';

const ART = {
  // 티셔츠 (청록 + 별)
  shirt: `<path d="M20 10 8 17l5 11 6-3v25h26V25l6 3 5-11-12-7c-1 5-5 8-12 8s-11-3-12-8z" fill="#3fd9c2" stroke="${S}" stroke-width="3" ${W}/>
    <path d="m32 27 2.2 4.5 4.9.7-3.6 3.4.9 4.9-4.4-2.3-4.4 2.3.9-4.9-3.6-3.4 4.9-.7z" fill="#fff" stroke="${S}" stroke-width="2" ${W}/>`,
  // 동전 더미
  coins: `<ellipse cx="26" cy="44" rx="19" ry="8" fill="#e59a12" stroke="${S}" stroke-width="3"/>
    <path d="M7 36v8c0 4 8.5 8 19 8s19-4 19-8v-8" fill="#f6b21a" stroke="${S}" stroke-width="3" ${W}/>
    <ellipse cx="26" cy="36" rx="19" ry="8" fill="#ffd45a" stroke="${S}" stroke-width="3"/>
    <path d="M7 28v8c0 4 8.5 8 19 8s19-4 19-8v-8" fill="#f6b21a" stroke="${S}" stroke-width="3" ${W}/>
    <ellipse cx="26" cy="28" rx="19" ry="8" fill="#ffd45a" stroke="${S}" stroke-width="3"/>
    <ellipse cx="26" cy="28" rx="10" ry="3.6" fill="#f6b21a"/>
    <circle cx="46" cy="44" r="9" fill="#ffc83d" stroke="${S}" stroke-width="3"/><circle cx="46" cy="44" r="4" fill="#e59a12"/>`,
  // 사람 + 연필
  userEdit: `<circle cx="26" cy="19" r="10" fill="#4aa8ff" stroke="${S}" stroke-width="3"/>
    <path d="M6 54c0-12 9-18 20-18s20 6 20 18z" fill="#4aa8ff" stroke="${S}" stroke-width="3" ${W}/>
    <path d="m40 50 17-17 7 7-17 17-9 2z" fill="#ffc83d" stroke="${S}" stroke-width="3" ${W}/>
    <path d="m50 40 7 7" stroke="${S}" stroke-width="3" ${W}/><path d="m40 50 2 7 7-2z" fill="#ffe2b8" stroke="${S}" stroke-width="2.5" ${W}/>`,
  // 방패 + 별 (관리자)
  shield: `<path d="M32 5 10 13v17c0 14 9 24 22 29 13-5 22-15 22-29V13z" fill="#2fb86f" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M32 11 16 17v13c0 10 6 18 16 22z" fill="#58d68d" opacity=".55"/>
    <path d="m32 22 4 8.2 9 1.3-6.5 6.3 1.5 9L32 42.5 24 46.8l1.5-9-6.5-6.3 9-1.3z" fill="#fff" stroke="${S}" stroke-width="2.5" ${W}/>`,
  // 자물쇠 (개인정보처리방침)
  lock: `<path d="M18 28v-7a14 14 0 0 1 28 0v7" fill="none" stroke="${S}" stroke-width="4" ${W}/>
    <rect x="9" y="27" width="46" height="31" rx="9" fill="#4a9bff" stroke="${S}" stroke-width="3"/>
    <circle cx="32" cy="41" r="5" fill="#fff"/><path d="M32 43v8" stroke="#fff" stroke-width="4" ${W}/>`,
  // 정보 (이용약관)
  info: `<circle cx="32" cy="32" r="26" fill="#2fc88a" stroke="${S}" stroke-width="3"/>
    <circle cx="32" cy="20" r="3.6" fill="#fff"/><path d="M32 29v17" stroke="#fff" stroke-width="6" ${W}/>`,
  // 문서 (계정 삭제 안내)
  doc: `<path d="M14 6h26l12 12v38a3 3 0 0 1-3 3H14a3 3 0 0 1-3-3V9a3 3 0 0 1 3-3z" fill="#a98bf2" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M40 6v12h12" fill="#d4c6fb" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M20 30h24M20 39h24M20 48h14" stroke="#fff" stroke-width="3.6" ${W}/>`,
  // 휴지통 (계정 삭제)
  trash: `<path d="M12 18h40M25 18v-6h14v6" fill="none" stroke="${S}" stroke-width="3.5" ${W}/>
    <path d="M16 18h32l-2.5 38a3 3 0 0 1-3 2.8h-21a3 3 0 0 1-3-2.8z" fill="#ff7a45" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M26 27v22M32 27v22M38 27v22" stroke="#fff" stroke-width="3.4" ${W}/>`,
  // 나가기 (회원 탈퇴)
  exit: `<path d="M26 8H12a4 4 0 0 0-4 4v40a4 4 0 0 0 4 4h14" fill="none" stroke="#f25c6a" stroke-width="4.5" ${W}/>
    <path d="M24 32h34M46 20l12 12-12 12M24 32l8-8M24 32l8 8" fill="none" stroke="#f25c6a" stroke-width="4.5" ${W}/>`,
  // 문 + 나가는 화살표 (로그아웃)
  logout: `<rect x="9" y="8" width="29" height="48" rx="5" fill="#8ec5ff" stroke="${S}" stroke-width="3"/>
    <circle cx="30" cy="33" r="2.8" fill="${S}"/>
    <path d="M36 32h21M48 22l10 10-10 10" fill="none" stroke="#ff7a45" stroke-width="5" ${W}/>`,
  // 종 (알림 설정)
  bell: `<path d="M32 6c-10 0-16 7-16 17v10l-6 9h44l-6-9V23c0-10-6-17-16-17z" fill="#ffd45a" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M25 50a7 7 0 0 0 14 0z" fill="#ff9f3d" stroke="${S}" stroke-width="3" ${W}/><circle cx="32" cy="6" r="3" fill="${S}"/>`,
  // 광고 모음 (내 광고)
  megaphone: `<path d="M10 25h10l24-12v38L20 39H10z" fill="#ffb347" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M20 39l4 14h8l-3-12" fill="#ff8a3d" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M50 24c4 3 4 13 0 16" fill="none" stroke="${S}" stroke-width="3.2" ${W}/>`,
  // 가게 (오늘도 좋은 가게)
  store: `<path d="M8 28h48v26a3 3 0 0 1-3 3H11a3 3 0 0 1-3-3z" fill="#ffd9a0" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M6 14h52l4 12a8 8 0 0 1-15 2 8 8 0 0 1-15 0 8 8 0 0 1-15 0 8 8 0 0 1-15-2z" fill="#ff7aa2" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M18 14l-2 14M32 14v14M46 14l2 14" stroke="#fff" stroke-width="3.500" ${W}/>
    <rect x="14" y="36" width="14" height="12" rx="2" fill="#7fd0ff" stroke="${S}" stroke-width="2.500"/><rect x="36" y="36" width="14" height="21" rx="2" fill="#7fd0ff" stroke="${S}" stroke-width="2.500"/>`,
  // 선물 (이벤트 참여하기)
  gift: `<rect x="8" y="26" width="48" height="12" rx="3" fill="#ffe08a" stroke="${S}" stroke-width="3"/>
    <path d="M12 38h40v18a3 3 0 0 1-3 3H15a3 3 0 0 1-3-3z" fill="#ffd36b" stroke="${S}" stroke-width="3" ${W}/>
    <path d="M32 26v33" stroke="#ff5f86" stroke-width="7"/><path d="M32 26c-4-12-16-10-14-4s12 4 14 4zM32 26c4-12 16-10 14-4s-12 4-14 4z" fill="#ff7aa2" stroke="${S}" stroke-width="3" ${W}/>`,
  // 별 / 동전 / 하트 (내 광고 · 보유 포인트 · 연속 출석 숫자 옆 그림)
  star: `<path d="m32 5 8.6 17.6 19.4 2.8-14 13.7 3.3 19.3L32 49.300 14.700 58.400 18 39.100 4 25.400l19.400-2.800z" fill="#ffc83d" stroke="#e59a12" stroke-width="3" ${W}/>`,
  coin: `<ellipse cx="32" cy="44" rx="22" ry="9" fill="#e59a12"/><path d="M10 28v16c0 5 10 9 22 9s22-4 22-9V28z" fill="#f6b21a"/><ellipse cx="32" cy="28" rx="22" ry="9" fill="#ffd45a" stroke="#e59a12" stroke-width="2.500"/><ellipse cx="32" cy="28" rx="12" ry="4.500" fill="#f6b21a"/>`,
  heart: `<path d="M32 56S6 40 6 22a14 14 0 0 1 26-7 14 14 0 0 1 26 7c0 18-26 34-26 34z" fill="#ff6f91" stroke="#f2476a" stroke-width="3" ${W}/><path d="M17 20a7 7 0 0 1 8-5" fill="none" stroke="#fff" stroke-width="3.500" ${W} opacity=".7"/>`,
  // 톱니바퀴 (설정)
  gear: `<path d="M26 4h12l2 7 6 3 7-3 6 10-5 5v6l5 5-6 10-7-3-6 3-2 7H26l-2-7-6-3-7 3-6-10 5-5v-6l-5-5 6-10 7 3 6-3z" transform="translate(0 0) scale(.92) translate(3 2)" fill="#1b2a4a"/>
    <circle cx="32" cy="32" r="9" fill="#fff"/>`,
};

export function menuIcon(name, size = 40) {
  const svg = `<svg viewBox="0 0 64 64" width="${size}" height="${size}" aria-hidden="true" focusable="false">${ART[name] || ''}</svg>`;
  return h('span', { class: 'mi', style: { width: `${size}px`, height: `${size}px` }, html: svg });
}
