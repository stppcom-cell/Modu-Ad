import { go } from '../router.js';
import { h, svgEl, toast } from '../lib/dom.js';
import { signInWith } from '../services/auth.js';
import { friendlyError } from '../lib/errors.js';
import { appLogo } from '../lib/brand.js';

const GOOGLE_G = `<svg width="20" height="20" viewBox="0 0 48 48" aria-hidden="true"><path fill="#EA4335" d="M24 9.5c3.5 0 6.6 1.2 9.1 3.6l6.8-6.8C35.9 2.4 30.4 0 24 0 14.6 0 6.5 5.4 2.6 13.2l7.9 6.1C12.4 13.6 17.7 9.5 24 9.5z"/><path fill="#4285F4" d="M46.5 24.5c0-1.6-.1-3.1-.4-4.5H24v9h12.7c-.6 3-2.3 5.5-4.8 7.2l7.6 5.9c4.5-4.2 7-10.3 7-17.6z"/><path fill="#FBBC05" d="M10.5 28.7a14.5 14.5 0 0 1 0-9.4l-7.9-6.1a24 24 0 0 0 0 21.6z"/><path fill="#3177ab" d="M24 48c6.5 0 11.9-2.1 15.9-5.8l-7.6-5.9c-2.1 1.4-4.9 2.3-8.3 2.3-6.3 0-11.6-4.1-13.5-9.8l-7.9 6.1C6.5 42.6 14.6 48 24 48z"/></svg>`;

// 카카오 말풍선 모양 (직접 그린 단순 도형). 정식 출시 전에 카카오 개발자센터의 공식 버튼 이미지로 바꾸면 가이드라인에 가장 잘 맞아요.
const KAKAO_BUBBLE = `<svg width="20" height="20" viewBox="0 0 24 24" aria-hidden="true"><path fill="#191919" d="M12 3C6.5 3 2 6.5 2 10.9c0 2.8 1.8 5.3 4.6 6.7l-1 3.6c-.1.3.3.6.6.4l4.3-2.8c.5.1 1 .1 1.5.1 5.5 0 10-3.5 10-7.9S17.5 3 12 3z"/></svg>`;

function providerButton(cls, iconSvg, label, provider) {
  const btn = h('button', { class: cls }, svgEl(iconSvg), label);
  btn.addEventListener('click', async () => {
    document.querySelectorAll('.login button').forEach((b) => { b.disabled = true; });
    try { await signInWith(provider); } catch (e) {
      toast(friendlyError(e));
      document.querySelectorAll('.login button').forEach((b) => { b.disabled = false; });
    }
  });
  return btn;
}

export async function render() {
  const kakaoBtn = providerButton('btn-kakao', KAKAO_BUBBLE, '카카오로 시작하기', 'kakao');
  const googleBtn = providerButton('btn-google', GOOGLE_G, 'Google로 시작하기', 'google');

  const el = h('main', { class: 'login' },
    h('div', { class: 'logo' }, h('img', { class: 'brand-img', src: 'icons/brand-256.png', alt: '참말로유 앱 아이콘', width: 132, height: 132 })),
    h('div', null, h('h1', { class: 'brand-name' }, '참말로유'),
      h('p', { class: 'tag' }, '누구나 ', h('b', null, '무료광고'), '! 우리 동네를 알려보세요')),
    h('div', { class: 'perks' },
      h('div', null, '🎁 가입하면 200P 선물'),
      h('div', null, '📍 우리 동네 맞춤 노출'),
      h('div', null, '🧸 나만의 아바타'),
      h('div', null, '📅 출석체크 포인트')),
    h('div', { class: 'col', style: { gap: '10px' } }, kakaoBtn, googleBtn,
      h('button', { class: 'btn ghost', onclick: () => go('/home') }, '로그인 없이 둘러보기')),
    h('p', { class: 'legal' }, '만 18세 이상이며, 시작하면 ',
      h('a', { href: 'terms.html', target: '_blank', rel: 'noopener' }, '이용약관'), '과 ',
      h('a', { href: 'privacy.html', target: '_blank', rel: 'noopener' }, '개인정보처리방침'),
      '에 동의하는 것으로 봅니다.'));
  return { el };
}
