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
import { megaphoneSvg } from '../lib/brand.js';

const ALL_TABS = [{ id: null, label: '전체' }, ...TABS];

export async function render({ query } = {}) {
  await loadRegions();
  const f = state.homeFilter || (state.homeFilter = { tab: null, category: null, region: null, query: '' });

  const attend = attendanceCard(() => drawHead());
  const feed = h('div', { class: 'feed' });
  const moreWrap = h('div');
  let items = [];
  let cursor = null;
  let loading = false;
  let done = false;
  let gen = 0;

  const regionBtn = h('button', { class: 'region-btn', onclick: async () => {
    const r = await pickRegion({ value: f.region || state.profile.region_code, minLevel: 1, title: '지역 선택', allowAll: true });
    if (r === undefined) return;
    f.region = r;
    reload();
    drawHead();
  } });
  const head = h('div', { class: 'home-head' });
  const tabsEl = h('div', { class: 'main-tabs', role: 'tablist' });
  const chipsEl = h('div', { class: 'chips cats' });
  const search = h('input', { class: 'input', type: 'search', placeholder: '찾고 싶은 광고를 검색해 보세요', value: f.query, maxlength: 30, 'aria-label': '검색' });
  search.addEventListener('input', debounce(() => { f.query = search.value.trim(); reload(); }, 450));

  function drawHead() {
    fill(regionBtn, icon('pin', 16), (f.region === '' ? '전국 전체' : regionLabel(f.region || state.profile.region_code)), icon('chevronDown', 16));
    fill(head,
      h('span', { class: 'brand' }, svgEl(`<span class="app-logo" style="width:34px;height:34px;border-radius:10px">${megaphoneSvg(22)}</span>`), '모두의 광고'),
      h('button', { class: 'point-pill', 'aria-label': '내 포인트', onclick: () => go('/rewards') }, h('span', { class: 'coin' }, 'P'), fmtNum(state.profile.points)));
    fill(tabsEl, ...ALL_TABS.map((t) => h('button', { role: 'tab', class: f.tab === t.id ? 'on' : '', onclick: () => { f.tab = t.id; drawHead(); reload(); } }, t.label)));
    fill(chipsEl,
      h('button', { class: `chip cat ${f.category ? '' : 'sel'}`, onclick: () => { f.category = null; drawHead(); reload(); } }, '전체'),
      ...state.categories.map((c) => h('button', {
        class: `chip cat ${f.category === c.id ? 'sel' : ''}`,
        onclick: () => { f.category = f.category === c.id ? null : c.id; drawHead(); reload(); },
      }, c.name)));
  }

  function skeleton() {
    return Array.from({ length: 3 }, () => h('div', { class: 'card skeleton', style: { height: '220px' } }));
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
      if (myGen === gen) { loading = false; drawMore(); }
    }
  }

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

  const el = h('main', { class: 'page' },
    h('div', { class: 'topbar' }, head,
      h('div', { class: 'searchbar' }, h('span', { class: 's-icon' }, icon('search', 18)), search)),
    h('div', { style: { padding: '0 16px', background: '#fff' } }, regionBtn, tabsEl),
    chipsEl,
    // 큰 화면(PC)에서만 보이는 브랜드 배너 (시안의 웹 화면 배너)
    h('div', { class: 'hero-banner' },
      h('div', null, h('b', null, '모두의 광고와 함께'), h('strong', null, '더 넓은 세상을 만나보세요!'), h('span', null, '지금 바로, 무료로 광고를 시작해보세요!'),
        h('button', { class: 'btn white', onclick: () => go('/compose') }, '무료로 광고 등록하기')),
      h('img', { src: 'icons/brand-256.png', alt: '', width: 150, height: 150 })),
    h('div', { style: { padding: '12px 14px 0' } }, attend.el),
    feed, moreWrap, tabbar('home'));
  return { el, cleanup: () => { window.removeEventListener('scroll', onScroll); offFocus(); } };
}
