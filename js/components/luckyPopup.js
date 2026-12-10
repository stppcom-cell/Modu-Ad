// 출석체크 축하 팝업: 내 아바타가 기뻐하는 얼굴 + 직접 그린 선물상자·동전 그림 + 떨어지는 꽃가루.
// 모든 그림은 직접 만든 단순 도형이라 저작권 걱정이 없어요.
import { h, fmtNum, svgEl } from '../lib/dom.js';
import { avatarBadge } from './avatarView.js';
import { state } from '../state.js';

const BITS = ['🎉', '✨', '🎊', '⭐', '💚', '🪙'];

// 선물상자 + 동전 + 반짝이 (직접 그린 그림)
const GIFT_ART = `<svg viewBox="0 0 220 70" width="220" height="70" aria-hidden="true">
  <g transform="translate(88 8)">
    <rect x="2" y="24" width="40" height="34" rx="5" fill="#2bbf90"/><rect x="0" y="16" width="44" height="12" rx="4" fill="#12b886"/>
    <rect x="19" y="16" width="6" height="42" fill="#ffd34d"/>
    <path d="M22 16c-10-12-22-4-14 2 4 3 14 2 14-2zM22 16c10-12 22-4 14 2-4 3-14 2-14-2z" fill="#ffd34d"/>
  </g>
  <g><circle cx="38" cy="46" r="15" fill="#ffd34d"/><circle cx="38" cy="46" r="10.5" fill="none" stroke="#e0a21a" stroke-width="2.5"/><text x="38" y="51" text-anchor="middle" font-size="14" font-weight="900" fill="#e0a21a" font-family="sans-serif">P</text></g>
  <g><circle cx="186" cy="44" r="13" fill="#ffd34d"/><circle cx="186" cy="44" r="8.5" fill="none" stroke="#e0a21a" stroke-width="2.3"/><text x="186" y="49" text-anchor="middle" font-size="12" font-weight="900" fill="#e0a21a" font-family="sans-serif">P</text></g>
  <path d="M64 16l2.5 6 6 .6-4.6 4 1.4 6-5.3-3.3-5.3 3.3 1.4-6-4.6-4 6-.6z" fill="#ffc83d"/>
  <path d="M158 12l2 4.8 4.8.5-3.7 3.2 1.1 4.8-4.2-2.6-4.2 2.6 1.1-4.8-3.7-3.2 4.8-.5z" fill="#ff8fa3"/>
  <circle cx="20" cy="20" r="3" fill="#7fe0bd"/><circle cx="202" cy="22" r="3.5" fill="#ffc83d"/><circle cx="120" cy="6" r="2.5" fill="#ff8fa3"/>
</svg>`;

/** 축하 팝업. lines: 아래에 보여 줄 한 줄 설명들 */
export function showCelebratePopup({ title = '출석 완료! 🎉', amount, lines = [], lucky = false } = {}) {
  return new Promise((resolve) => {
    const confetti = h('div', { class: 'confetti', 'aria-hidden': 'true' },
      Array.from({ length: 16 }, (_, i) => h('i', { style: { left: `${(i * 37) % 100}%`, animationDelay: `${(i % 8) * 0.25}s`, animationDuration: `${2 + (i % 4) * 0.4}s` } }, BITS[i % BITS.length])));
    const close = () => { document.removeEventListener('keydown', onKey); overlay.remove(); resolve(); };
    const onKey = (e) => { if (e.key === 'Escape' || e.key === 'Enter') close(); };
    const overlay = h('div', { class: 'lucky-overlay', role: 'dialog', 'aria-modal': 'true', 'aria-label': '출석체크 축하', onclick: (e) => { if (e.target === overlay) close(); } },
      h('div', { class: `lucky-card ${lucky ? 'is-lucky' : ''}` },
        confetti,
        h('div', { class: 'lucky-face' }, avatarBadge(state.profile?.avatar, 150, '#d9f3e8', 'happy')),
        svgEl(GIFT_ART, 'lucky-art'),
        h('div', { class: 'lucky-title' }, title),
        h('div', { class: 'lucky-amount' }, `+${fmtNum(amount)}P`),
        h('div', { class: 'lucky-lines' }, lines.map((t) => h('p', { class: 'lucky-desc' }, t))),
        h('button', { class: 'btn primary block', onclick: close }, '신나요! 확인')));
    document.addEventListener('keydown', onKey);
    document.body.append(overlay);
    overlay.querySelector('button')?.focus();
  });
}
