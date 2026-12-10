// 가입 직후 안내 팝업: 프로필에 성별·연령대·업종을 입력하면 +100P
import { h, fmtNum } from '../lib/dom.js';
import { state } from '../state.js';
import { go } from '../router.js';

export function showProfileBonusPopup() {
  const bonus = state.settings.profile_bonus ?? 100;
  const close = () => { document.removeEventListener('keydown', onKey); overlay.remove(); };
  const onKey = (e) => { if (e.key === 'Escape') close(); };
  const overlay = h('div', { class: 'lucky-overlay', role: 'dialog', 'aria-modal': 'true', 'aria-label': '프로필 보너스 안내', onclick: (e) => { if (e.target === overlay) close(); } },
    h('div', { class: 'lucky-card' },
      h('div', { class: 'lucky-title' }, '가입을 축하해요! 🎉'),
      h('div', { class: 'lucky-amount' }, `+${fmtNum(bonus)}P`),
      h('p', { class: 'lucky-desc' }, '프로필에 성별 · 나이 · 업종을 모두 입력하면'),
      h('p', { class: 'lucky-desc' }, `${fmtNum(bonus)}포인트를 한 번 더 드려요!`),
      h('p', { class: 'hint', style: { margin: '0 0 14px' } }, '입력한 정보는 나만 볼 수 있고, 광고 서비스 개선에만 쓰여요. 나중에 마이에서도 입력할 수 있어요.'),
      h('div', { class: 'row gap' },
        h('button', { class: 'btn ghost grow', onclick: close }, '나중에'),
        h('button', { class: 'btn primary grow', onclick: () => { close(); go('/me?edit=1'); } }, '지금 입력하기'))));
  document.addEventListener('keydown', onKey);
  document.body.append(overlay);
  overlay.querySelector('.btn.primary')?.focus();
}
