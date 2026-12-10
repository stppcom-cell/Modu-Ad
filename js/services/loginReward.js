// 하루 한 번 로그인 보상 받기 + 결과 안내(알림, 랜덤 당첨 팝업). 계산과 추첨은 전부 서버가 해요.
import { toast } from '../lib/dom.js';
import { claimLoginBonus } from './api.js';
import { loadMyProfile } from './auth.js';
import { showLuckyPopup } from '../components/luckyPopup.js';

export async function claimAndShow() {
  const r = await claimLoginBonus();
  if (!r?.claimed) return r;
  await loadMyProfile();
  const parts = r.base > 0 ? [`출석체크 +${r.base}P`] : ['출석체크 완료'];
  if (r.streak_bonus > 0) parts.push(`${r.streak}일 연속 출석 +${r.streak_bonus}P`);
  toast(r.capped && r.total === 0
    ? '출석체크 완료! 포인트가 가득 차서(최대 1,500P) 더 받지 못했어요. 광고를 올려 포인트를 써 보세요 🎯'
    : `${parts.join(' · ')} 🎁`);
  if (r.lucky > 0) await showLuckyPopup(r.lucky);
  return r;
}
