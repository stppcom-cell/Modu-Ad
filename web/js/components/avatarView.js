import { h, add, fill, svgEl } from '../lib/dom.js';
import { avatarSvg } from '../lib/avatar.js';

/** 동그란 얼굴 아바타 (프로필, 댓글, 글 카드용) */
export function avatarBadge(av, size = 44, bg = '#d9f3e8', mood) {
  const wrap = h('span', { class: 'avatar-wrap', style: { width: `${size}px`, height: `${size}px`, background: bg } });
  add(wrap, svgEl(avatarSvg(av, { crop: 'head', mood })));
  const svg = wrap.querySelector('svg');
  if (svg) { svg.style.width = '100%'; svg.style.height = '100%'; }
  return wrap;
}

/** 전신 아바타 (꾸미기 화면, 마이 화면용) */
export function avatarFull(av, width = 150) {
  const el = svgEl(avatarSvg(av, { crop: 'full' }), 'stage-svg');
  el.style.width = `${width}px`;
  return el;
}
