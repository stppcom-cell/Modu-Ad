// PC(넓은 화면) 전용 위쪽 메뉴: 로고 · 지역 · 검색 · 홈/포인트/알림 · 내 얼굴 · 광고하기
// 폰/태블릿에서는 CSS 로 숨겨지고(아래 메뉴 사용), 로그인·가입 화면에서도 숨겨져요.
// 모든 화면에서 하나를 계속 쓰고, 화면이 바뀔 때('route' 신호)마다 모양만 새로 그려요.
import { h, fill, icon, svgEl } from '../lib/dom.js';
import { appLogo } from '../lib/brand.js';
import { state, on } from '../state.js';
import { go, currentPath, render as rerender } from '../router.js';
import { pickRegion } from './regionPicker.js';
import { loadRegions, regionLabel } from '../lib/regions.js';
import { adminButton } from './adminButton.js';
import { avatarFull } from './avatarView.js';
import { getNotifications, logSearch } from '../services/api.js';

const HIDE_ON = ['/login', '/onboarding'];
const NAV = [
  { id: 'home', label: '홈', icon: 'home', path: '/home' },
  { id: 'rewards', label: '포인트', icon: 'gift', path: '/rewards' },
  { id: 'notifications', label: '알림', icon: 'bell', path: '/notifications' },
];

export function mountWebHeader(el) {
  const filter = () => state.homeFilter || (state.homeFilter = { category: null, region: null, query: '' });
  const here = () => currentPath().split('?')[0];

  // 홈이면 그 자리에서 다시 불러오고, 다른 화면이면 홈으로 이동
  const applyToHome = () => { if (here() === '/home') rerender(); else go('/home'); };

  const search = h('input', { class: 'input', type: 'search', placeholder: '어떤 광고를 찾으세요?', maxlength: 30, 'aria-label': '검색' });
  const submitSearch = () => {
    const q = search.value.trim();
    filter().query = q;
    if (q.length >= 2) logSearch(q).catch(() => {});   // 엔터로 확정한 검색어만 인기 검색어에 기록
    applyToHome();
  };
  search.addEventListener('keydown', (e) => { if (e.key === 'Enter') submitSearch(); });
  search.addEventListener('search', () => { if (!search.value && filter().query) submitSearch(); });   // 입력창의 X 버튼

  const regionBtn = h('button', { class: 'wh-region', 'aria-label': '지역 선택', onclick: async () => {
    const f = filter();
    const r = await pickRegion({ value: f.region || state.profile?.region_code, minLevel: 1, title: '지역 선택', allowAll: true });
    if (r === undefined) return;
    f.region = r;
    applyToHome();
  } });

  const navBox = h('nav', { class: 'wh-nav', 'aria-label': '메인 메뉴' });
  const right = h('div', { class: 'wh-right' });
  const brand = h('button', { class: 'wh-brand', 'aria-label': '참말로유 홈으로', onclick: () => go('/home') },
    svgEl(appLogo(40)), h('span', null, h('b', { class: 'brand-name' }, '참말로유'), h('small', null, '누구나 무료광고')));
  el.append(brand, regionBtn, h('div', { class: 'wh-search' }, h('span', { class: 's-icon' }, icon('search', 18)), search), navBox, right);

  let fetchedUnread = false;
  async function draw() {
    const path = here();
    el.classList.toggle('hidden', HIDE_ON.includes(path));
    await loadRegions().catch(() => {});
    const f = filter();
    const rid = f.region || state.profile?.region_code;
    fill(regionBtn, icon('pin', 16), f.region === '' || !rid ? '전국 전체' : regionLabel(rid), icon('chevronDown', 16));
    if (document.activeElement !== search) search.value = f.query || '';

    fill(navBox, ...NAV.map((it) => {
      const badge = it.id === 'notifications' && state.unread > 0 ? h('i', { class: 'bell-dot' }, state.unread > 9 ? '9+' : String(state.unread)) : '';
      return h('button', { class: `wh-item ${path === it.path ? 'on' : ''}`, 'aria-label': it.label, onclick: () => go(it.path) }, icon(it.icon, 24), badge, h('span', null, it.label));
    }));
    fill(right,
      adminButton(),
      state.profile
        ? h('button', { class: 'avatar-btn', 'aria-label': '마이 페이지', onclick: () => go('/me') }, avatarFull(state.profile.avatar, 46, '#d8e5f4'))
        : h('button', { class: 'btn ghost small', onclick: () => go('/login') }, '로그인'),
      h('button', { class: 'btn primary wh-cta', onclick: () => go('/compose') }, icon('edit', 18), '무료 광고하기'));

    // 알림 개수는 한 번만 가져와요 (이후에는 알림 화면/홈에서 갱신되는 값을 사용)
    if (state.profile && !fetchedUnread && state.unread == null) {
      fetchedUnread = true;
      getNotifications().then((d) => { state.unread = d?.unread || 0; draw(); }).catch(() => {});
    }
  }

  on('route', draw);
  on('unread', draw);
  on('profile', draw);   // 로그인 직후 내 정보가 늦게 도착해도 관리자 버튼·내 얼굴이 바로 나타나게
  draw();
}
