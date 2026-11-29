// 포인트 안내에 쓰는 작은 계산/문구 도우미
import { state } from '../state.js';

const kstDay = (offset = 0) => new Date(Date.now() + 9 * 3600 * 1000 + offset * 86400000).toISOString().slice(0, 10);
export const kstToday = () => kstDay(0);

/** 지금 이어지고 있는 연속 출석 일수 (어제나 오늘 받았으면 이어지는 중) */
export function currentStreak(p = state.profile) {
  const last = p.last_login_bonus;
  return last === kstDay(0) || last === kstDay(-1) ? (p.login_streak || 0) : 0;
}

/** 포인트 아래에 보여 주는 랜덤 보너스 안내 문구 */
export function luckyText() {
  return '출석체크하면 포인트를 받아요! 작은 확률로 30P, 아주 드물게 100P! 를 얻을 수 있어요 🎲';
}
