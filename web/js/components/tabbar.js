import { h, icon } from '../lib/dom.js';
import { state } from '../state.js';
import { go } from '../router.js';
import { avatarBadge } from './avatarView.js';

const ITEMS = [
  { id: 'home', label: '홈', path: '/home', icon: 'home' },
  { id: 'rewards', label: '혜택/포인트', path: '/rewards', icon: 'gift' },
  { id: 'compose', label: '글쓰기', path: '/compose', icon: 'plusCircle', cls: 'write' },
  { id: 'avatar', label: '아바타', path: '/avatar', icon: null },
  { id: 'me', label: '마이', path: '/me', icon: 'user' },
];

export function tabbar(active) {
  return h('nav', { class: 'tabbar', 'aria-label': '메인 메뉴' },
    ITEMS.map((it) => h('button', { class: `${it.id === active ? 'active' : ''} ${it.cls || ''}`, onclick: () => go(it.path) },
      it.icon ? icon(it.icon, 26) : h('span', { class: 'av' }, avatarBadge(state.profile?.avatar, 28)),
      h('span', null, it.label))));
}

export function subbar(title, { onBack, right } = {}) {
  return h('header', { class: 'subbar' },
    h('div', { class: 'side' }, h('button', { class: 'icon-btn', 'aria-label': '뒤로가기', onclick: onBack || (() => history.back()) }, icon('back', 24))),
    h('div', { class: 'title' }, title),
    h('div', { class: 'side right' }, right || ''));
}
