import { h, icon, svgEl } from '../lib/dom.js';
import { appLogo } from '../lib/brand.js';
import { go } from '../router.js';

// 아래 메뉴: 홈 · 포인트 · 마이 (검색·광고하기 메뉴는 삭제. 광고하기는 홈의 버튼으로)

const ITEMS = [
  { id: 'home', label: '홈', icon: 'home', onclick: () => go('/home') },
  { id: 'rewards', label: '포인트', icon: 'gift', onclick: () => go('/rewards') },
  { id: 'me', label: '마이', icon: 'user', onclick: () => go('/me') },
];

/** active: 지금 화면 id / extra: (PC 왼쪽 메뉴에만 보이는) 추가 요소 */
export function tabbar(active, extra, { hideOnPhone = false } = {}) {
  return h('nav', { class: `tabbar ${hideOnPhone ? 'hide-phone' : ''}`, 'aria-label': '메인 메뉴' },
    h('div', { class: 'side-brand', role: 'link', tabindex: 0, onclick: () => go('/home') }, svgEl(appLogo(36)), h('b', { class: 'brand-name' }, '참말로유')),
    ITEMS.map((it) => h('button', { class: `${it.id === active ? 'active' : ''} ${it.cls || ''}`, onclick: it.onclick, 'aria-label': it.label },
      icon(it.icon, 25),
      h('span', null, it.label))),
    extra ? h('div', { class: 'side-extra' }, extra) : null);
}

export function subbar(title, { onBack, right } = {}) {
  return h('header', { class: 'subbar' },
    h('div', { class: 'side' }, h('button', { class: 'icon-btn', 'aria-label': '뒤로가기', onclick: onBack || (() => history.back()) }, icon('back', 24))),
    h('div', { class: 'title' }, title),
    h('div', { class: 'side right' }, right || ''));
}
