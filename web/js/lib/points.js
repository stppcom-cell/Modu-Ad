// 포인트 안내에 쓰는 작은 계산/문구 도우미
import { state } from '../state.js';

const kstDay = (offset = 0) => new Date(Date.now() + 9 * 3600 * 1000 + offset * 86400000).toISOString().slice(0, 10);
export const kstToday = () => kstDay(0);

/** 지금 이어지고 있는 연속 로그인 일수 (어제나 오늘 받았으면 이어지는 중) */
export function currentStreak(p = state.profile) {
  const last = p.last_login_bonus;
  return last === kstDay(0) || last === kstDay(-1) ? (p.login_streak || 0) : 0;
}

/** 포인트 아래에 보여 주는 랜덤 보너스 안내 문구 */
export function luckyText(s = state.settings) {
  return `매일 로그인하면 랜덤으로 포인트가 추가 지급돼요! 🎲 1/${s.lucky_small_odds || 55} 확률로 ${s.lucky_small_bonus || 30}P, 1/${s.lucky_big_odds || 500} 확률로 ${s.lucky_big_bonus || 100}P`;
}

