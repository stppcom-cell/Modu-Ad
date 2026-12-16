// 하루 한 번 출석체크 보상 받기 + 축하 팝업. 계산과 추첨은 전부 서버가 해요.
import { toast } from '../lib/dom.js';
import { claimLoginBonus } from './api.js';
import { loadMyProfile } from './auth.js';
import { showCelebratePopup } from '../components/luckyPopup.js';

export async function claimAndShow() {
  const r = await claimLoginBonus();
  if (!r?.claimed) return r;
  await loadMyProfile();
  if (!(r.total > 0)) {   // 포인트 한도(1,500P)에 걸려 하나도 못 받은 날
    toast('출석체크 완료! 포인트가 가득 차서(최대 1,500P) 더 받지 못했어요. 광고를 올려 포인트를 써 보세요 🎯');
    return r;
  }
  const lines = [];
  if (r.base > 0) lines.push(`출석체크 +${r.base}P`);
  if (r.streak_bonus > 0) lines.push(`🔥 ${r.streak}일 연속 출석 +${r.streak_bonus}P`);
  if (r.lucky > 0) lines.push(`🎲 행운 보너스 +${r.lucky}P`);
  else if (r.streak > 1 && !r.streak_bonus) lines.push(`${r.streak}일 연속 출석 중!`);
  if (r.capped) lines.push('포인트가 가득 찼어요. 광고를 올려 써 보세요!');
  await showCelebratePopup({ title: r.lucky > 0 ? '당첨됐어요! 🎉' : '출석 완료! 🎉', amount: r.total, lines, lucky: r.lucky > 0 });
  return r;
}
