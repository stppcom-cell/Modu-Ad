// 가입 직후 "가입 축하 특별 이벤트" 팝업 (가입 뒤 1번)
//  ① 프로필(성별·나이·업종)을 입력하면 +100P → 그 포인트로 광고를 올릴 수 있어요
//  ② 프로필을 완성하고 첫 광고를 올리면 랜덤 아바타 아이템 선물 (서버 SQL 039 가 실제로 지급)
import { h, fmtNum } from '../lib/dom.js';
import { state } from '../state.js';
import { go } from '../router.js';
import { mysteryBox } from './mysteryBox.js';
import { markReferralShown } from './referralPopup.js';

export function showProfileBonusPopup() {
  const bonus = state.settings.profile_bonus ?? 100;
  markReferralShown();   // 이 팝업도 "마지막 노출"로 쳐요 → 친구 추천 팝업은 이때부터 7일 뒤
  const close = () => { document.removeEventListener('keydown', onKey); overlay.remove(); };
  const onKey = (e) => { if (e.key === 'Escape') close(); };
  const overlay = h('div', { class: 'lucky-overlay', role: 'dialog', 'aria-modal': 'true', 'aria-label': '가입 축하 특별 이벤트', onclick: (e) => { if (e.target === overlay) close(); } },
    h('div', { class: 'lucky-card welcome-card' },
      h('span', { class: 'evt-badge' }, '🎉 가입 축하 특별 이벤트'),
      h('div', { class: 'evt-headline' }, '프로필을 작성하면'),
      h('div', { class: 'evt-big' }, `+${fmtNum(bonus)}P 더!`),
      h('p', { class: 'evt-sub' }, '받은 포인트로 내 광고를 올릴 수 있어요'),
      mysteryBox(),
      h('p', { class: 'evt-box-text' }, '프로필을 완성하고 첫 광고를 올리면', h('br'), '✨ 랜덤 아바타 아이템 선물! ✨'),
      h('p', { class: 'hint', style: { margin: '0 0 14px' } }, '프로필 = 성별 · 나이 · 업종. 입력한 정보는 나만 볼 수 있고, 마이에서도 나중에 입력할 수 있어요.'),
      h('div', { class: 'row gap' },
        h('button', { class: 'btn ghost grow', onclick: close }, '나중에'),
        h('button', { class: 'btn primary grow', onclick: () => { close(); go('/me?edit=1'); } }, '지금 입력하기'))));
  document.addEventListener('keydown', onKey);
  document.body.append(overlay);
  overlay.querySelector('.btn.primary')?.focus();
}
