import { h, icon, svgEl } from '../lib/dom.js';
import { appLogo } from '../lib/brand.js';
import { go, currentPath } from '../router.js';
import { emit } from '../state.js';

// 아래 메뉴: 홈 · 검색 · 등록(+) · 포인트 · 마이
function onSearch() {
  if (currentPath().startsWith('/home')) emit('focus-search');
  else go('/home?search=1');
}

const ITEMS = [
  { id: 'home', label: '홈', icon: 'home', onclick: () => go('/home') },
  { id: 'search', label: '검색', icon: 'search', cls: 'nav-search', onclick: onSearch },
  { id: 'compose', label: '광고하기', icon: 'plus', cls: 'write', onclick: () => go('/compose') },
  { id: 'rewards', label: '포인트', icon: 'gift', onclick: () => go('/rewards') },
  { id: 'me', label: '마이', icon: 'user', onclick: () => go('/me') },
];

/** active: 지금 화면 id / extra: (PC 왼쪽 메뉴에만 보이는) 추가 요소 */
export function tabbar(active, extra) {
  return h('nav', { class: 'tabbar', 'aria-label': '메인 메뉴' },
    h('div', { class: 'side-brand' }, svgEl(appLogo(36)), h('b', { class: 'brand-name' }, '참말로유')),
    ITEMS.map((it) => h('button', { class: `${it.id === active ? 'active' : ''} ${it.cls || ''}`, onclick: it.onclick, 'aria-label': it.label },
      it.id === 'compose' ? h('span', { class: 'plus-circle' }, icon(it.icon, 28)) : icon(it.icon, 25),
      h('span', null, it.label))),
    extra ? h('div', { class: 'side-extra' }, extra) : null);
}

export function subbar(title, { onBack, right } = {}) {
  return h('header', { class: 'subbar' },
    h('div', { class: 'side' }, h('button', { class: 'icon-btn', 'aria-label': '뒤로가기', onclick: onBack || (() => history.back()) }, icon('back', 24))),
    h('div', { class: 'title' }, title),
    h('div', { class: 'side right' }, right || ''));
}
