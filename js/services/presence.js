// "지금 접속 중" 신호 (관리자 회원관리의 "활동중" 표시용). 서버 비용을 아끼려고 아주 드물게만 보내요:
//  - 10분마다 1번, 그것도 "화면이 켜져 있고 + 최근 10분 안에 손으로 만진(터치·클릭·스크롤·키) 사람"만
//  - 폰을 켜 둔 채 내려놓았거나 오프라인이면 보내지 않아요
//  - 서버도 9분 안에 또 오면 무시해요 (SQL 041)
import { state } from '../state.js';
import { touchSeen } from './api.js';

const EVERY = 10 * 60 * 1000;
const IDLE_LIMIT = 10 * 60 * 1000;

export function startPresence() {
  let lastTouch = Date.now();
  const mark = () => { lastTouch = Date.now(); };
  for (const ev of ['pointerdown', 'keydown', 'scroll', 'touchstart']) window.addEventListener(ev, mark, { passive: true, capture: true });
  const beat = () => {
    if (!state.session || document.hidden || navigator.onLine === false) return;
    if (Date.now() - lastTouch > IDLE_LIMIT) return;
    touchSeen().catch(() => {});
  };
  setInterval(beat, EVERY);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) { mark(); beat(); } });   // 앱으로 돌아오면 바로 (서버가 중복은 무시)
}
