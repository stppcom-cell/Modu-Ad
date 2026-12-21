// 홈(위→아래): 등록 버튼 → 출석체크 → 카테고리 칩 → "새로 올라온 광고" 5개마다 섹션 1개씩 끼워 넣기
//   [광고 5개] 할인이벤트 TOP5 → [5개] 인기 검색어 → [5개] 지금 가장 핫한 광고 → [5개] 내 주변 광고 → [5개] 오늘의 광고 → [5개] 인기 광고 TOP5
//   (광고가 모자라면 남은 섹션은 맨 끝에 이어서 나와요)
// 블록 모양은 components/homeBlocks.js, 서버 호출은 services/api.js
import { h, add, fill, icon, debounce, clear, svgEl, fmtNum, toast, confirmDialog } from '../lib/dom.js';
import { state, on } from '../state.js';
import { getFeed, getHomeSections, logSearch, getNotifications, adminDeleteSearchTerm } from '../services/api.js';
import { adminButton } from '../components/adminButton.js';
import { showProfileBonusPopup } from '../components/profileBonusPopup.js';
import { postCard } from '../components/postCard.js';
import { tabbar } from '../components/tabbar.js';
import { pickRegion } from '../components/regionPicker.js';
import { loadRegions, regionLabel } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';
import { attendanceCard } from '../components/attendance.js';
import { appLogo } from '../lib/brand.js';
import { miniCard, sectionHead, topCard, searchCard, nearbyCard, discoverCard, catEmoji } from '../components/homeBlocks.js';
import { avatarFull } from '../components/avatarView.js';
import { hillsDecor } from '../components/meDecor.js';
import { referralNudge } from '../components/referralNudge.js';
import { maybeShowReferralPopup, showGiftPopup, recordAppVisit } from '../components/referralPopup.js';

// 새로 올라온 광고 몇 개마다 섹션을 하나씩 끼워 넣을지
const ADS_PER_SECTION = 5;

export async function render({ query } = {}) {
  await loadRegions();
  const f = state.homeFilter || (state.homeFilter = { category: null, region: null, query: '' });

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
  const catChips = h('nav', { class: 'cat-chips', 'aria-label': '카테고리' });   // 휴대폰용 얇은 카테고리 줄(PC는 왼쪽 메뉴)
  const sec = {};   // 광고 사이에 끼울 섹션들 (서버에서 받은 뒤 채워짐)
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
      h('span', { class: 'brand' }, svgEl(appLogo(36)), h('span', null, h('b', { class: 'brand-name' }, '참말로유'), h('small', { class: 'brand-sub' }, '누구나 무료광고'))),
      state.profile ? h('button', { class: 'icon-btn bell', 'aria-label': '알림', onclick: () => go('/notifications') }, icon('bell', 24), state.unread > 0 ? h('i', { class: 'bell-dot' }, state.unread > 9 ? '9+' : String(state.unread)) : '') : '',
      adminButton(),
      state.profile
        ? h('button', { class: 'avatar-btn', 'aria-label': '마이 페이지', onclick: () => go('/me') }, avatarFull(state.profile.avatar, 46, '#d8e5f4'))
        : h('button', { class: 'btn primary small', onclick: () => go('/login') }, '로그인'));
    const cats = state.categories;
    fill(catChips, ...cats.map((c) => h('button', { class: `cchip ${f.category === c.id ? 'sel' : ''}`, onclick: () => pickCat(c.id) }, `${catEmoji(c.id)} ${c.name}`)));
    // 웹 왼쪽 메뉴: 카테고리 목록 + 광고하기 안내 카드
    fill(sideEl,
      h('div', { class: 'side-title' }, '카테고리'),
      h('button', { class: `side-cat ${!f.category ? 'sel' : ''}`, onclick: () => { f.category = null; drawHead(); reload(); } }, h('span', null, '⭐'), '전체보기'),
      ...cats.map((c) => h('button', { class: `side-cat ${f.category === c.id ? 'sel' : ''}`, onclick: () => pickCat(c.id) }, h('span', null, catEmoji(c.id)), c.name)),
      h('div', { class: 'side-promo' }, h('b', null, '지금 바로\n무료로 광고하세요!'), h('button', { class: 'btn primary', onclick: () => go('/compose') }, '광고하기 ›')));
    // 전체 광고 제목 (카테고리를 골랐으면 그 이름 + '전체보기' 버튼)
    const cat = state.categories.find((c) => c.id === f.category);
    fill(feedTitle, h('h3', null, cat ? `${catEmoji(cat.id)} ${cat.name} 광고` : '새로 올라온 광고'),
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
      const rows = await getFeed({ category: f.category, region: f.region || null, query: f.query, cursorRank: cursor?.rank, cursorAt: cursor?.at });
      if (myGen !== gen) return;
      if (reset) clear(feed);
      items = items.concat(rows);
      if (rows.length) { const last = rows[rows.length - 1]; cursor = { rank: last.region_rank, at: last.created_at }; }
      done = rows.length < 20;
      drawFeed();
    } catch (e) {
      if (myGen === gen) { clear(feed); add(feed, h('div', { class: 'empty-state' }, friendlyError(e))); }
    } finally {
      if (myGen === gen) { loading = false; drawMore(); }
    }
  }

  // 광고 5개마다 섹션을 하나씩 끼워 넣어요 (순서: 할인이벤트 → 인기검색어 → 핫한 광고 → 내 주변 → 오늘의 광고 → 인기 광고 TOP5)
  function drawFeed() {
    clear(feed);
    if (!items.length) {
      add(feed, h('div', { class: 'empty-state' }, h('div', { style: { fontSize: '40px' } }, '📭'), h('p', null, '아직 글이 없어요.'), h('p', null, '첫 홍보 글을 올려 보세요!')));
      return;
    }
    const secs = ['event', 'search', 'hot', 'near', 'discover', 'views'].map((k) => sec[k]).filter(Boolean);
    const wrap = (el) => h('div', { class: 'feed-ins' }, el);
    let si = 0;
    items.forEach((p, i) => {
      add(feed, postCard(p));
      if ((i + 1) % ADS_PER_SECTION === 0 && si < secs.length) add(feed, wrap(secs[si++]));
    });
    if (done) while (si < secs.length) add(feed, wrap(secs[si++]));   // 광고가 모자라면 남은 섹션은 맨 끝에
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
  function pickNearby(code) { f.region = code; drawHead(); reload(); toFeed(); }

  // 관리자: 인기 검색어 삭제 (지우면 같은 검색어가 다시 올라오지 않게 서버가 막아 둬요)
  async function deleteTerm(t) {
    if (!(await confirmDialog(`인기 검색어 "${t}" 를 삭제할까요?\n(같은 검색어는 앞으로도 인기 검색어에 나오지 않아요)`, { okText: '삭제', danger: true }))) return false;
    try { await adminDeleteSearchTerm(t); toast('삭제했어요'); return true; }
    catch (e) { toast(friendlyError(e)); return false; }
  }

  async function loadSections() {
    let d;
    try { d = await getHomeSections(); } catch { drawFeed(); return; }   // 실패해도 광고 목록은 정상 동작
    if (!d) return;
    sec.event = topCard('🏷️ 할인이벤트 TOP 5', d.top_event || [], '할인이벤트 광고를 올려 보세요!');
    sec.search = searchCard(d.searches || [], pickTerm, state.profile?.is_admin ? deleteTerm : null);   // ✕ 버튼은 관리자에게만 (실제 권한은 서버가 확인)
    if (d.hot?.length) sec.hot = h('section', { class: 'hpanel' }, sectionHead('🔥 지금 가장 핫한 광고'), h('div', { class: 'hrow' }, ...d.hot.map(miniCard)));
    sec.near = nearbyCard(d.nearby, { onShow: pickNearby, onLogin: () => go('/login') });
    if (d.discover) sec.discover = discoverCard(d.discover);
    sec.views = topCard('📊 인기 광고 TOP 5', d.top_views || [], '아직 광고가 없어요.');
    drawFeed();
  }

  drawHead();
  reload();
  loadSections();
  recordAppVisit();   // 앱 방문 날짜 기록 (하루 1번만 셈)
  // 팝업은 한 번에 하나만: ① 도착한 추천 선물 → ② 가입 직후 프로필 보너스 → ③ 가끔 친구 추천 안내
  const gifts = state.profile?.pending_gifts;
  if (gifts?.length) setTimeout(() => showGiftPopup(gifts), 500);
  else if (state.showProfileBonus) { state.showProfileBonus = false; setTimeout(showProfileBonusPopup, 400); }   // 가입 직후 1번
  else setTimeout(maybeShowReferralPopup, 1200);
  if (state.profile) {   // 알림 개수 + 곧 사라지는 포인트/한도 안내 (서버 1번씩)
    getNotifications().then((d) => { state.unread = d?.unread || 0; drawHead(); }).catch(() => {});
  }
  const offUnread = on('unread', () => drawHead());

  const focusSearch = () => { window.scrollTo(0, 0); search.focus(); };
  const offFocus = on('focus-search', focusSearch);
  if (query?.search) setTimeout(focusSearch, 120);

  const banner = h('section', { class: 'hero-banner' },
    h('div', { class: 'hb-text' }, h('h2', null, '우리 가게를', h('br'), h('em', null, '무료'), '로 알려보세요!'),
      h('small', null, '광고비 걱정 없이,\n누구나 쉽게 시작하는 무료광고'),
      h('div', { class: 'hb-btns' },
        h('button', { class: 'btn primary', onclick: () => go('/compose') }, icon('edit', 16), '무료 광고 등록하기'))),
    h('img', { class: 'hb-art', src: 'icons/hero-banner.webp', alt: '', width: 459, height: 225, loading: 'eager' }));

  // 휴대폰: 큰 배너 대신 얇은 주황 버튼 → 광고가 화면 맨 위쪽에 바로 보여요 (PC는 큰 배너)
  const ctaBar = h('button', { class: 'home-cta', onclick: () => go('/compose') },
    h('span', { class: 'cta-plus' }, icon('plus', 22)), h('b', null, '무료 광고 등록하기'), icon('chevronRight', 20));

  const homeFoot = h('div', { class: 'me2-foot' },
    h('div', { class: 'brand-line' }, h('i'), h('b', null, '참말로유'), h('em', null, '|'), h('span', null, '누구나 무료광고'), h('i')));

  add(feedAnchor, h('div', { class: 'tabs-wrap' }, regionBtn), feed, moreWrap);

  const el = h('main', { class: 'page home' },
    h('div', { class: 'topbar' }, head,
      h('div', { class: 'searchbar' }, h('span', { class: 's-icon' }, icon('search', 18)), search),
      h('button', { class: 'btn primary top-cta', onclick: () => go('/compose') }, icon('plus', 18), '광고 등록하기')),
    banner, ctaBar,
    referralNudge(),   // 등록 버튼 바로 아래: 친구 추천 혜택 (가끔만 나와요)
    attend ? h('div', { class: 'mid-attend' }, attend.el) : '',
    catChips,
    feedAnchor,
    homeFoot,
    hillsDecor(),   // 맨 아래 연한 초록 언덕
    tabbar('home', sideEl, { hideOnPhone: true }));   // 휴대폰 홈은 아래 메뉴 없이 시원하게 (마이는 오른쪽 위 내 얼굴)
  return { el, cleanup: () => { offFocus(); offUnread(); } };
}
