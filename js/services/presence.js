// "지금 접속 중" 신호 (관리자 회원관리의 "활동중" 표시용). 서버 비용(요청·쓰기)을 아끼려고 이렇게 해요:
//  - 10분에 최대 1번. 화면이 켜져 있고 + 최근 10분 안에 손으로 만진(터치·클릭·스크롤·키) 사람만
//  - 화면이 꺼지거나 다른 탭으로 가면 타이머 자체를 멈춰요 (돌아오면 다시 시작)
//  - 앱을 켤 때 이미 서버에 내 정보를 요청하므로(그때 방문 시각도 같이 기록) 따로 또 보내지 않아요
//  - 서버도 9분 안에 또 오면 무시해요 (SQL 041)
import { state } from '../state.js';
import { touchSeen } from './api.js';

const EVERY = 10 * 60 * 1000;
const IDLE_LIMIT = 10 * 60 * 1000;
const MIN_GAP = 9 * 60 * 1000;   // 서버가 무시할 요청은 아예 안 보내요

export function startPresence() {
  let lastTouch = Date.now();
  let lastSent = Date.now();   // 앱 시작 때 get_my_profile 이 이미 기록했어요
  let timer = null;
  const mark = () => { lastTouch = Date.now(); };
  for (const ev of ['pointerdown', 'keydown', 'scroll', 'touchstart']) window.addEventListener(ev, mark, { passive: true, capture: true });
  const beat = () => {
    const now = Date.now();
    if (!state.session || document.hidden || navigator.onLine === false) return;
    if (now - lastTouch > IDLE_LIMIT || now - lastSent < MIN_GAP) return;
    lastSent = now;
    touchSeen().catch(() => {});
  };
  const start = () => { if (!timer) timer = setInterval(beat, EVERY); };
  const stop = () => { clearInterval(timer); timer = null; };
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) stop();
    else { mark(); beat(); start(); }
  });
  if (!document.hidden) start();
}
