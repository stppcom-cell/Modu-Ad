// "지금 접속 중" 신호: 앱 화면이 켜져 있는 동안 5분마다 서버에 가볍게 알려요 (관리자 회원관리의 "활동중" 표시용)
// 화면이 꺼져 있거나 다른 탭이면 보내지 않아요 → 서버 비용 최소
import { state } from '../state.js';
import { touchSeen } from './api.js';

const EVERY = 5 * 60 * 1000;

export function startPresence() {
  const beat = () => { if (state.session && !document.hidden) touchSeen().catch(() => {}); };
  setInterval(beat, EVERY);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) beat(); });   // 다시 앱으로 돌아오면 바로 (서버가 4분 안 중복은 무시)
}
