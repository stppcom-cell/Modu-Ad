// 랜덤 로그인 보너스에 당첨되면 뜨는 팝업: 내 아바타가 기뻐하는 얼굴로 나와요.
import { h, fmtNum } from '../lib/dom.js';
import { avatarBadge } from './avatarView.js';
import { state } from '../state.js';

const BITS = ['🎉', '✨', '🎊', '⭐', '💙', '🪙'];

export function showLuckyPopup(amount) {
  return new Promise((resolve) => {
    const confetti = h('div', { class: 'confetti', 'aria-hidden': 'true' },
      Array.from({ length: 16 }, (_, i) => h('i', { style: { left: `${(i * 37) % 100}%`, animationDelay: `${(i % 8) * 0.25}s`, animationDuration: `${2 + (i % 4) * 0.4}s` } }, BITS[i % BITS.length])));
    const close = () => { document.removeEventListener('keydown', onKey); overlay.remove(); resolve(); };
    const onKey = (e) => { if (e.key === 'Escape' || e.key === 'Enter') close(); };
    const overlay = h('div', { class: 'lucky-overlay', role: 'dialog', 'aria-modal': 'true', 'aria-label': '포인트 당첨', onclick: (e) => { if (e.target === overlay) close(); } },
      h('div', { class: 'lucky-card' },
        confetti,
        h('div', { class: 'lucky-face' }, avatarBadge(state.profile?.avatar, 150, '#e3ebff', 'happy')),
        h('div', { class: 'lucky-title' }, '당첨됐어요! 🎉'),
        h('div', { class: 'lucky-amount' }, `+${fmtNum(amount)}P`),
        h('p', { class: 'lucky-desc' }, '오늘의 랜덤 로그인 보너스에 뽑혔어요.'),
        h('button', { class: 'btn primary block', onclick: close }, '신나요! 확인')));
    document.addEventListener('keydown', onKey);
    document.body.append(overlay);
    overlay.querySelector('button')?.focus();
  });
}
