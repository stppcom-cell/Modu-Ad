// 홈: 지역 선택 + 탭(전체/개인/소상공인/기업/소식) + 관심분야 칩 + 검색 + 피드
// 내 지역의 글이 가장 먼저 (같은 동 → 같은 구 → 같은 시/도 → 그 외), 20개씩 "더보기"로 불러와 데이터를 아껴요.
import { h, add, fill, icon, debounce, clear, svgEl, fmtNum } from '../lib/dom.js';
import { state, TABS, on } from '../state.js';
import { getFeed } from '../services/api.js';
import { postCard } from '../components/postCard.js';
import { tabbar } from '../components/tabbar.js';
import { pickRegion } from '../components/regionPicker.js';
import { loadRegions, regionLabel } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';
import { attendanceCard } from '../components/attendance.js';
import { appLogo } from '../lib/brand.js';

// 카테고리 아이콘(이모지). 새 카테고리는 기본 아이콘(🏷️)을 써요.
const CAT_EMOJI = { biz: '🏪', event: '🎁', town: '📍', etc: '✨', service: '🛠️' };
const CAT_BG = ['#fff1cf', '#ffe3e3', '#dff1ff', '#e6e3ff', '#ffe9d6', '#dcf6e8', '#fdeaf5', '#eceff3'];

const ALL_TABS = [{ id: null, label: '전체' }, ...TABS];

export async function render({ query } = {}) {
  await loadRegions();
  const f = state.homeFilter || (state.homeFilter = { tab: null, category: null, region: null, query: '' });

  const attend = state.profile ? attendanceCard(() => drawHead()) : null;
  const feed = h('div', { class: 'feed' });
  const moreWrap = h('div');
  let items = [];
  let cursor = null;
  let loading = false;
  let done = false;
  let gen = 0;

  const regionBtn = h('button', { class: 'region-btn', onclick: async () => {
    const r = await pickRegion({ value: f.region || state.profile?.region_code, minLevel: 1, title: '지역 선택', allowAll: true });
    if (r === undefined) return;
    f.region = r;
    reload();
    drawHead();
  } });
  const head = h('div', { class: 'home-head' });
  const tabsEl = h('div', { class: 'main-tabs', role: 'tablist' });
  const tilesEl = h('div', { class: 'cat-tiles' });
  const sideEl = h('div');
  const pickCat = (id) => { f.category = id; drawHead(); reload(); };
  const search = h('input', { class: 'input', type: 'search', placeholder: '찾고 싶은 광고를 검색해 보세요', value: f.query, maxlength: 30, 'aria-label': '검색' });
  search.addEventListener('input', debounce(() => { f.query = search.value.trim(); reload(); }, 450));

  function drawHead() {
    fill(regionBtn, icon('pin', 16), (f.region === '' ? '전국 전체' : (f.region || state.profile?.region_code ? regionLabel(f.region || state.profile.region_code) : '전국 전체')), icon('chevronDown', 16));
    fill(head,
      h('span', { class: 'brand' }, svgEl(appLogo(36)), h('span', null, h('b', { class: 'brand-name' }, '참말로유'), h('small', { class: 'brand-sub' }, '누구나 무료광고!'))),
      state.profile
        ? h('button', { class: 'point-pill', 'aria-label': '내 포인트', onclick: () => go('/rewards') }, h('span', { class: 'coin' }, 'P'), state.profile.is_admin ? '무제한' : fmtNum(state.profile.points))
        : h('button', { class: 'btn primary small', onclick: () => go('/login') }, '로그인'));
    fill(tabsEl, ...ALL_TABS.map((t) => h('button', { role: 'tab', class: f.tab === t.id ? 'on' : '', onclick: () => { f.tab = t.id; drawHead(); reload(); } }, t.label)));
    const cats = [{ id: null, name: '전체보기' }, ...state.categories];
    fill(tilesEl, ...cats.map((c, i) => h('button', { class: `cat-tile ${(f.category || null) === c.id ? 'sel' : ''}`, onclick: () => pickCat(f.category === c.id ? null : c.id) },
      h('span', { class: 'ico', style: { background: CAT_BG[i % CAT_BG.length] } }, c.id ? (CAT_EMOJI[c.id] || '🏷️') : '⭐'), h('span', { class: 'nm' }, c.name))));
    // PC 왼쪽 메뉴: 카테고리 목록 + 광고하기 안내 카드
    fill(sideEl,
      h('div', { class: 'side-title' }, '카테고리'),
      ...cats.map((c) => h('button', { class: `side-cat ${(f.category || null) === c.id ? 'sel' : ''}`, onclick: () => pickCat(f.category === c.id ? null : c.id) },
        h('span', null, c.id ? (CAT_EMOJI[c.id] || '🏷️') : '⭐'), c.name)),
      h('div', { class: 'side-promo' }, h('b', null, '지금 바로\n무료로 광고하세요!'), h('button', { class: 'btn primary', onclick: () => go('/compose') }, '광고하기 ›')));
  }

  function skeleton() {
    return Array.from({ length: 4 }, () => h('div', { class: 'card skeleton post-skel' }));
  }

  async function loadMore(reset = false) {
    if (loading || (done && !reset)) return;
    loading = true;
    const myGen = gen;
    try {
      const rows = await getFeed({ tab: f.tab, category: f.category, region: f.region || null, query: f.query, cursorRank: cursor?.rank, cursorAt: cursor?.at });
      if (myGen !== gen) return;
      if (reset) clear(feed);
      rows.forEach((p) => add(feed, postCard(p)));
      items = items.concat(rows);
      if (rows.length) { const last = rows[rows.length - 1]; cursor = { rank: last.region_rank, at: last.created_at }; }
      done = rows.length < 20;
      if (!items.length) add(feed, h('div', { class: 'empty-state' }, h('div', { style: { fontSize: '40px' } }, '📭'), h('p', null, '아직 글이 없어요.'), h('p', null, '첫 홍보 글을 올려 보세요!')));
    } catch (e) {
      if (myGen === gen) { clear(feed); add(feed, h('div', { class: 'empty-state' }, friendlyError(e))); }
    } finally {
      if (myGen === gen) { loading = false; placeMid(); drawMore(); }
    }
  }

  // 광고 5개 뒤에 배너+출석체크 넣기 (5개가 안 되면 맨 끝)
  // 웹(넓은 화면): 맨 위(상단바 바로 아래)에 배너 → 출석체크. 폰: 광고 5개 뒤.
  const wide = window.matchMedia('(min-width: 768px)');
  function placeMid() {
    if (wide.matches) { el.querySelector('.topbar')?.after(mid); return; }
    const cards = [...feed.children].filter((c) => c.classList.contains('post-card'));
    if (cards.length >= 5) cards[4].after(mid); else feed.append(mid);
  }
  wide.addEventListener?.('change', placeMid);

  function drawMore() {
    clear(moreWrap);
    if (!done && items.length) add(moreWrap, h('button', { class: 'btn ghost loadmore', onclick: () => loadMore() }, '더 보기'));
  }

  function reload() {
    gen += 1; items = []; cursor = null; done = false; loading = false;
    fill(feed, ...skeleton());
    clear(moreWrap);
    loadMore(true);
  }

  // 무한 스크롤 (맨 아래 근처에서 자동 로딩)
  const onScroll = () => {
    if (loading || done || !items.length) return;
    if (window.innerHeight + window.scrollY > document.body.scrollHeight - 600) loadMore();
  };
  window.addEventListener('scroll', onScroll, { passive: true });

  drawHead();
  reload();

  const focusSearch = () => { window.scrollTo(0, 0); search.focus(); };
  const offFocus = on('focus-search', focusSearch);
  if (query?.search) setTimeout(focusSearch, 120);

  // 광고 5개 뒤에 나오는 묶음: 메인 배너 + 출석체크
  const mid = h('div', { class: 'mid-block' },
    h('section', { class: 'hero-banner' },
      h('div', { class: 'hb-text' }, h('h2', null, '우리 가게를', h('br'), h('em', null, '무료'), '로 알려보세요!'),
        h('small', null, '광고비 걱정 없이,\n누구나 쉽게 시작하는 무료광고'),
        h('div', { class: 'hb-btns' },
          h('button', { class: 'btn primary', onclick: () => go('/compose') }, icon('edit', 16), '무료 광고 등록하기'),
          h('button', { class: 'btn outline hb-browse', onclick: () => window.scrollTo({ top: 0, behavior: 'smooth' }) }, icon('search', 16), '광고 둘러보기'))),
      h('img', { class: 'hb-art', src: 'icons/hero-banner.webp', alt: '', width: 459, height: 225, loading: 'eager' })),
    attend ? h('div', { class: 'mid-attend' }, attend.el) : '');

  const el = h('main', { class: 'page home' },
    h('div', { class: 'topbar' }, head,
      h('div', { class: 'searchbar' }, h('span', { class: 's-icon' }, icon('search', 18)), search),
      h('button', { class: 'btn primary top-cta', onclick: () => go('/compose') }, icon('plus', 18), '광고 등록하기')),
    tilesEl,
    h('div', { class: 'tabs-wrap' }, tabsEl, regionBtn),
    feed, moreWrap,
    h('section', { class: 'feat-strip' },
      ...[['🎁', '누구나 무료로', '광고 가능!'], ['⚡', '간편한 등록으로', '빠르게 홍보!'], ['🏪', '다양한 카테고리로', '원하는 광고를!'], ['🤝', '모두가 함께하는', '광고 플랫폼!']]
        .map(([e, a, b]) => h('div', null, h('i', null, e), h('span', null, a, h('br'), b)))),
    tabbar('home', sideEl));
  return { el, cleanup: () => { wide.removeEventListener?.('change', placeMid); window.removeEventListener('scroll', onScroll); offFocus(); } };
}
