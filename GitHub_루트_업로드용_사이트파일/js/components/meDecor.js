// 마이 화면 배경 장식: 하늘색 배경의 구름·반짝이, 아래쪽 언덕과 새싹 (직접 그린 SVG)
import { h } from '../lib/dom.js';

const cloud = (w, cls, style) => h('span', {
  class: `me-deco cloud ${cls}`, style, 'aria-hidden': 'true',
  html: `<svg viewBox="0 0 200 90" width="${w}" preserveAspectRatio="xMidYMid meet"><path d="M30 80a26 26 0 0 1-2-52 36 36 0 0 1 68-8 30 30 0 0 1 50 14 24 24 0 0 1 36 22 24 24 0 0 1-8 24z" fill="#fff" opacity=".85"/></svg>`,
});
const spark = (size, color, style) => h('span', {
  class: 'me-deco spark', style, 'aria-hidden': 'true',
  html: `<svg viewBox="0 0 40 40" width="${size}" height="${size}"><path d="M20 2c2 10 8 16 18 18-10 2-16 8-18 18-2-10-8-16-18-18C12 18 18 12 20 2z" fill="${color}"/></svg>`,
});

/** 화면 맨 위(하늘) 장식 */
export function skyDecor() {
  return h('div', { class: 'me-sky', 'aria-hidden': 'true' },
    cloud(190, 'c1', { left: '-30px', top: '70px' }),
    cloud(170, 'c2', { right: '-26px', top: '26px' }),
    cloud(120, 'c3', { right: '-14px', top: '150px' }),
    spark(34, '#ffe45e', { left: '24%', top: '40px' }),
    spark(22, '#fff', { left: '30%', top: '118px' }),
    spark(22, '#fff', { right: '27%', top: '34px' }),
    spark(34, '#ffe45e', { right: '20%', top: '84px' }),
    spark(20, '#fff', { left: '14%', top: '200px' }));
}

/** 화면 맨 아래 언덕 + 새싹 */
export function hillsDecor() {
  const sprout = (style) => h('span', { class: 'me-deco sprout', style, 'aria-hidden': 'true',
    html: '<svg viewBox="0 0 40 40" width="30" height="30"><path d="M20 38V22" stroke="#2fb986" stroke-width="4" stroke-linecap="round"/><path d="M20 24C8 24 6 14 8 10c10 0 13 6 12 14z" fill="#43d6a1"/><path d="M20 22c0-8 5-12 14-12 1 9-4 13-14 12z" fill="#2fc48f"/></svg>' });
  return h('div', { class: 'me-hills', 'aria-hidden': 'true',
    html: '<svg viewBox="0 0 400 90" preserveAspectRatio="none" width="100%" height="100%"><path d="M0 90V40c30-24 70-22 100-4 30-22 70-26 110-6 36-18 80-12 110 8 30-6 56-2 80 12v40z" fill="#c4f0df"/><path d="M0 90V62c40-20 90-16 130 4 40-16 90-14 130 2 50-10 90-4 140 10v12z" fill="#aee8d1"/></svg>' },
    sprout({ left: '8%', bottom: '38px' }), sprout({ right: '8%', bottom: '42px' }));
}
