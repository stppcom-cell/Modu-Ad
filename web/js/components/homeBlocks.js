// 홈 화면의 작은 블록들: 미니 광고 카드, 순위 목록, 내 주변, 인기 검색어, 오늘의 발견, 광고 등록 안내
import { h, icon, fmtNum, timeAgo, svgEl } from '../lib/dom.js';
import { go } from '../router.js';
import { categoryById } from '../state.js';
import { photoImg } from '../services/storage.js';
import { splitPost } from '../lib/content.js';
import { catEmoji, catBg } from '../lib/categoryUi.js';

const badgeOf = (p) => categoryById(p.category)?.name || '';
const titleOf = (p) => splitPost(p.content).title || '광고';

/** 사진이 위, 제목·지역·시간·조회·좋아요가 아래인 작은 카드 (가로 스크롤 줄에 사용) */
export function miniCard(p) {
  const photo = (p.image_paths || [])[0];
  return h('article', { class: 'mini', tabindex: 0, onclick: () => go(`/post/${p.id}`) },
    h('div', { class: 'ph' },
      photo ? photoImg(photo, { thumb: true }) : h('span', { class: 'ph-emoji' }, catEmoji(p.category)),
      h('span', { class: 'tag' }, badgeOf(p))),
    h('div', { class: 'mb' },
      h('div', { class: 't' }, titleOf(p)),
      h('div', { class: 'm' }, `${p.region_name || '전국'} · ${timeAgo(p.sort_at)}`),
      h('div', { class: 's' }, h('span', null, icon('eye', 13), fmtNum(p.view_count)), h('span', null, icon('heart', 13), fmtNum(p.like_count)))));
}

/** 섹션 제목 줄 (오른쪽 '더보기 ›' 선택) */
export function sectionHead(title, onMore) {
  return h('div', { class: 'hsec-head' }, h('h3', null, title), onMore ? h('button', { class: 'more', onclick: onMore }, '더보기 ›') : '');
}

/** 1~5위 목록 카드 (인기 광고 TOP 5, 할인 이벤트 TOP 5) */
export function topCard(title, rows, emptyText) {
  const list = rows.length
    ? rows.map((p, i) => {
      const photo = (p.image_paths || [])[0];
      return h('button', { class: 'toprow', onclick: () => go(`/post/${p.id}`) },
        h('b', { class: 'rk' }, String(i + 1)),
        h('span', { class: 'th' }, photo ? photoImg(photo, { thumb: true }) : catEmoji(p.category)),
        h('span', { class: 'tt' }, titleOf(p)),
        h('span', { class: 'tv' }, icon('eye', 13), fmtNum(p.view_count)));
    })
    : [h('p', { class: 'hempty' }, emptyText)];
  return h('section', { class: 'hcard' }, h('h4', null, title), ...list);
}

/** 인기 검색어: 누르면 그 말로 검색. 관리자에게만 줄마다 ✕ 삭제 버튼이 보여요 (onDelete 를 넘길 때) */
export function searchCard(terms, onPick, onDelete) {
  const section = h('section', { class: 'hcard' }, h('h4', null, '🏆 인기 검색어'));
  const empty = h('p', { class: 'hempty' }, '검색이 쌓이면 인기 검색어가 여기에 나와요.');
  if (!terms.length) { section.append(empty); return section; }
  terms.forEach((t, i) => {
    const pick = h('button', { class: 'srow', onclick: () => onPick(t) }, h('b', { class: 'rk' }, String(i + 1)), h('span', null, t));
    if (!onDelete) { section.append(pick); return; }
    const row = h('div', { class: 'srow-wrap' }, pick,
      h('button', { class: 'srow-del', 'aria-label': `${t} 삭제`, title: '인기 검색어에서 삭제', onclick: async (e) => {
        e.stopPropagation();
        if (await onDelete(t)) { row.remove(); if (!section.querySelector('.srow-wrap')) section.append(empty); }
      } }, '✕'));
    section.append(row);
  });
  return section;
}

// 직접 그린 간단한 동네 지도 그림 (외부 이미지 없이 → 저작권·데이터 걱정 없음)
function mapArt() {
  const s = svgEl('<svg viewBox="0 0 120 90" width="100%" height="100%" aria-hidden="true"><rect width="120" height="90" rx="12" fill="#e4edf5"/><path d="M-5 60 L50 40 L125 62" stroke="#fff" stroke-width="9" fill="none"/><path d="M40 -5 L52 95" stroke="#fff" stroke-width="7" fill="none"/><path d="M80 -5 L70 95" stroke="#cedceb" stroke-width="4" fill="none"/><circle cx="60" cy="38" r="13" fill="#0e57bc"/><circle cx="60" cy="38" r="5" fill="#fff"/><path d="M60 62 L50 46 L70 46 Z" fill="#0e57bc"/></svg>');
  return s;
}

/** 내 주변 광고: 내 지역(시/구) 글 수를 보여주고, 누르면 그 지역 글만 모아 보기 */
export function nearbyCard(near, { onShow, onLogin }) {
  const text = near
    ? h('p', { class: 'nb-txt' }, h('b', null, near.name || '내 지역'), ' 광고가 ', h('b', null, `${fmtNum(near.count)}개`), ' 있어요.')
    : h('p', { class: 'nb-txt' }, '로그인하고 지역을 정하면 우리 동네 광고를 모아볼 수 있어요.');
  return h('section', { class: 'hcard' }, h('h4', null, '📍 내 주변 광고'),
    h('div', { class: 'nb' }, h('div', { class: 'nb-map' }, mapArt()),
      h('div', null, text, h('button', { class: 'btn primary small', onclick: near ? () => onShow(near.code) : onLogin }, near ? '우리 동네 보기 ›' : '로그인 ›'))));
}

/** 오늘의 발견: 날짜마다 바뀌는 추천 1개 (서버가 정해줘요) */
export function discoverCard(p) {
  const photo = (p.image_paths || [])[0];
  return h('section', { class: 'hpanel disc' },
    h('div', { class: 'hsec-head' }, h('h3', null, '⭐ 오늘의 광고')),
    h('div', { class: 'disc-in', onclick: () => go(`/post/${p.id}`) },
      h('div', { class: 'disc-ph' }, photo ? photoImg(photo, { thumb: true }) : catEmoji(p.category), h('span', { class: 'tag' }, '오늘의 추천')),
      h('div', { class: 'disc-tx' }, h('b', null, titleOf(p)), h('small', null, p.region_name || '전국'),
        h('button', { class: 'btn outline small', onclick: (e) => { e.stopPropagation(); go(`/post/${p.id}`); } }, '자세히 보기 ›'))));
}

export function promoCard() {
  return h('section', { class: 'promo' },
    h('div', { class: 'promo-tx' }, h('small', null, '지금 바로'), h('b', null, '광고를 올려보세요!'), h('small', null, '단 1분이면 충분해요!'),
      h('button', { class: 'btn white small', onclick: () => go('/compose') }, '광고 등록하기 ›')),
    h('span', { class: 'promo-art', 'aria-hidden': 'true' }, '📣'));
}

export { catEmoji, catBg };
