// 홈: 배너 → 출석체크 → 카테고리 → 새로 올라온 광고 → 지금 가장 핫한 광고 → 전체 광고(필터·더보기)
//     → 오늘의 발견 + 광고등록 안내 → 내 주변 / 인기 검색어 / 인기 광고 TOP5 / 할인이벤트 TOP5
// 블록 모양은 components/homeBlocks.js, 서버 호출은 services/api.js
import { h, add, fill, icon, debounce, clear, svgEl, fmtNum } from '../lib/dom.js';
import { state, TABS, on } from '../state.js';
import { getFeed, getHomeSections, logSearch } from '../services/api.js';
import { postCard } from '../components/postCard.js';
import { tabbar } from '../components/tabbar.js';
import { pickRegion } from '../components/regionPicker.js';
import { loadRegions, regionLabel } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';
import { attendanceCard } from '../components/attendance.js';
import { appLogo } from '../lib/brand.js';
import { miniCard, sectionHead, topCard, searchCard, nearbyCard, discoverCard, promoCard, catEmoji, catBg } from '../components/homeBlocks.js';

const ALL_TABS = [{ id: null, label: '전체' }, ...TABS];

export async function render({ query } = {}) {
  await loadRegions();
  const f = state.homeFilter || (state.homeFilter = { tab: null, category: null, region: null, query: '' });

  const attend = state.profile ? attendanceCard(() => drawHead()) : null;
  const feed = h('div', { class: 'feed' });
  const moreWrap = h('div', { class: 'more-wrap' });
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
  const catCard = h('nav', { class: 'cat-card', 'aria-label': '카테고리' });
  const sideEl = h('div');
  const feedTitle = h('div', { class: 'hsec-head' });
  const feedAnchor = h('section', { class: 'hsec feed-sec' }, feedTitle);

  const toFeed = () => feedAnchor.scrollIntoView({ behavior: 'smooth', block: 'start' });
  const pickCat = (id) => { f.category = f.category === id ? null : id; drawHead(); reload(); if (f.category) toFeed(); };
  const search = h('input', { class: 'input', type: 'search', placeholder: '찾고 싶은 광고를 검색해 보세요', value: f.query, maxlength: 30, 'aria-label': '검색' });
  search.addEventListener('input', debounce(() => { f.query = search.value.trim(); reload(); }, 450));
  // 엔터를 눌러 검색을 "확정"했을 때만 인기 검색어에 기록 (글자 하나하나 기록하지 않아요)
  search.addEventListener('change', () => { f.query = search.value.trim(); if (f.query.length >= 2) logSearch(f.query).catch(() => {}); toFeed(); });
  const pickTerm = (t) => { search.value = t; f.query = t; logSearch(t).catch(() => {}); reload(); toFeed(); };

  function drawHead() {
    fill(regionBtn, icon('pin', 16), (f.region === '' ? '전국 전체' : (f.region || state.profile?.region_code ? regionLabel(f.region || state.profile.region_code) : '전국 전체')), icon('chevronDown', 16));
    fill(head,
      h('span', { class: 'brand' }, svgEl(appLogo(36)), h('span', null, h('b', { class: 'brand-name' }, '참말로유'), h('small', { class: 'brand-sub' }, '누구나 무료광고!'))),
      state.profile
        ? h('button', { class: 'point-pill', 'aria-label': '내 포인트', onclick: () => go('/rewards') }, h('span', { class: 'coin' }, 'P'), state.profile.is_admin ? '무제한' : fmtNum(state.profile.points))
        : h('button', { class: 'btn primary small', onclick: () => go('/login') }, '로그인'));
    fill(tabsEl, ...ALL_TABS.map((t) => h('button', { role: 'tab', class: f.tab === t.id ? 'on' : '', onclick: () => { f.tab = t.id; drawHead(); reload(); } }, t.label)));
    const cats = state.categories;
    fill(catCard, ...cats.map((c) => h('button', { class: `cat-item ${f.category === c.id ? 'sel' : ''}`, onclick: () => pickCat(c.id) },
      h('span', { class: 'ico', style: { background: catBg(c.id) } }, catEmoji(c.id)), h('span', { class: 'nm' }, c.name))));
    // 웹 왼쪽 메뉴: 카테고리 목록 + 광고하기 안내 카드
    fill(sideEl,
      h('div', { class: 'side-title' }, '카테고리'),
      h('button', { class: `side-cat ${!f.category ? 'sel' : ''}`, onclick: () => { f.category = null; drawHead(); reload(); } }, h('span', null, '⭐'), '전체보기'),
      ...cats.map((c) => h('button', { class: `side-cat ${f.category === c.id ? 'sel' : ''}`, onclick: () => pickCat(c.id) }, h('span', null, catEmoji(c.id)), c.name)),
      h('div', { class: 'side-promo' }, h('b', null, '지금 바로\n무료로 광고하세요!'), h('button', { class: 'btn primary', onclick: () => go('/compose') }, '광고하기 ›')));
    // 전체 광고 제목 (카테고리를 골랐으면 그 이름 + '전체보기' 버튼)
    const cat = state.categories.find((c) => c.id === f.category);
    fill(feedTitle, h('h3', null, cat ? `${catEmoji(cat.id)} ${cat.name} 광고` : '전체 광고'),
      h('span', { class: 'hs-r' }, cat ? h('button', { class: 'more', onclick: () => { f.category = null; drawHead(); reload(); } }, '전체보기 ›') : '', ));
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
      if (myGen === gen) { loading = false; drawMore(); }
    }
  }

  // 아래쪽 블록(오늘의 발견·내 주변 등)을 볼 수 있도록 자동 무한 스크롤 대신 "더 보기" 버튼을 써요
  function drawMore() {
    clear(moreWrap);
    if (!done && items.length) add(moreWrap, h('button', { class: 'btn ghost loadmore', onclick: () => loadMore() }, '더 보기'));
    else if (items.length) add(moreWrap, h('p', { class: 'end-note' }, '모든 광고를 다 봤어요.'));
  }

  function reload() {
    gen += 1; items = []; cursor = null; done = false; loading = false;
    fill(feed, ...skeleton());
    clear(moreWrap);
    loadMore(true);
  }

  // ----- 홈 섹션 (서버 1번 호출) -----
  const freshSec = h('section', { class: 'hsec hidden' });
  const hotSec = h('section', { class: 'hsec hidden' });
  const duoSec = h('section', { class: 'hsec hduo hidden' });
  const gridSec = h('section', { class: 'hsec hgrid hidden' });

  function pickNearby(code) { f.region = code; drawHead(); reload(); toFeed(); }

  async function loadSections() {
    let d;
    try { d = await getHomeSections(); } catch { return; }   // 실패해도 아래 전체 광고는 정상 동작
    if (!d) return;
    if (d.fresh?.length) {
      fill(freshSec, sectionHead('새로 올라온 광고'), h('div', { class: 'hrow' }, ...d.fresh.map(miniCard)));
      freshSec.classList.remove('hidden');
    }
    if (d.hot?.length) {
      fill(hotSec, h('div', { class: 'hpanel' }, sectionHead('🔥 지금 가장 핫한 광고', toFeed), h('div', { class: 'hrow' }, ...d.hot.map(miniCard))));
      hotSec.classList.remove('hidden');
    }
    fill(duoSec, d.discover ? discoverCard(d.discover) : '', promoCard());
    duoSec.classList.remove('hidden');
    fill(gridSec,
      nearbyCard(d.nearby, { onShow: pickNearby, onLogin: () => go('/login') }),
      searchCard(d.searches || [], pickTerm),
      topCard('📊 인기 광고 TOP 5', d.top_views || [], '아직 광고가 없어요.'),
      topCard('🏷️ 할인이벤트 TOP 5', d.top_event || [], '할인이벤트 광고를 올려 보세요!'));
    gridSec.classList.remove('hidden');
  }

  drawHead();
  reload();
  loadSections();

  const focusSearch = () => { window.scrollTo(0, 0); search.focus(); };
  const offFocus = on('focus-search', focusSearch);
  if (query?.search) setTimeout(focusSearch, 120);

  const banner = h('section', { class: 'hero-banner' },
    h('div', { class: 'hb-text' }, h('h2', null, '우리 가게를', h('br'), h('em', null, '무료'), '로 알려보세요!'),
      h('small', null, '광고비 걱정 없이,\n누구나 쉽게 시작하는 무료광고'),
      h('div', { class: 'hb-btns' },
        h('button', { class: 'btn primary', onclick: () => go('/compose') }, icon('edit', 16), '무료 광고 등록하기'))),
    h('img', { class: 'hb-art', src: 'icons/hero-banner.webp', alt: '', width: 459, height: 225, loading: 'eager' }));

  add(feedAnchor, h('div', { class: 'tabs-wrap' }, tabsEl, regionBtn), feed, moreWrap);

  const el = h('main', { class: 'page home' },
    h('div', { class: 'topbar' }, head,
      h('div', { class: 'searchbar' }, h('span', { class: 's-icon' }, icon('search', 18)), search),
      h('button', { class: 'btn primary top-cta', onclick: () => go('/compose') }, icon('plus', 18), '광고 등록하기')),
    banner,
    attend ? h('div', { class: 'mid-attend' }, attend.el) : '',
    h('div', { class: 'hsec' }, catCard),
    freshSec, hotSec, feedAnchor, duoSec, gridSec,
    tabbar('home', sideEl));
  return { el, cleanup: () => { offFocus(); } };
}
