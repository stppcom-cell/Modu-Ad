import { h, icon } from '../lib/dom.js';
import { go, currentPath } from '../router.js';
import { emit } from '../state.js';

// 아래 메뉴: 홈 · 검색 · 등록(+) · 포인트 · 마이
function onSearch() {
  if (currentPath().startsWith('/home')) emit('focus-search');
  else go('/home?search=1');
}

const ITEMS = [
  { id: 'home', label: '홈', icon: 'home', onclick: () => go('/home') },
  { id: 'search', label: '검색', icon: 'search', onclick: onSearch },
  { id: 'compose', label: '등록', icon: 'plus', cls: 'write', onclick: () => go('/compose') },
  { id: 'rewards', label: '포인트', icon: 'gift', onclick: () => go('/rewards') },
  { id: 'me', label: '마이', icon: 'user', onclick: () => go('/me') },
];

export function tabbar(active) {
  return h('nav', { class: 'tabbar', 'aria-label': '메인 메뉴' },
    ITEMS.map((it) => h('button', { class: `${it.id === active ? 'active' : ''} ${it.cls || ''}`, onclick: it.onclick, 'aria-label': it.label },
      it.cls ? h('span', { class: 'plus-circle' }, icon(it.icon, 28)) : icon(it.icon, 25),
      h('span', null, it.label))));
}

export function subbar(title, { onBack, right } = {}) {
  return h('header', { class: 'subbar' },
    h('div', { class: 'side' }, h('button', { class: 'icon-btn', 'aria-label': '뒤로가기', onclick: onBack || (() => history.back()) }, icon('back', 24))),
    h('div', { class: 'title' }, title),
    h('div', { class: 'side right' }, right || ''));
}
