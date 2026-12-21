import { h, icon, fmtNum, toast, timeAgo } from '../lib/dom.js';
import { avatarFull } from './avatarView.js';
import { photoImg } from '../services/storage.js';
import { go } from '../router.js';
import { state, categoryById } from '../state.js';
import { toggleLike } from '../services/api.js';
import { friendlyError } from '../lib/errors.js';
import { splitPost } from '../lib/content.js';

const AV_BG = ['#d8e5f4', '#d5e1f4', '#ffe9dc', '#ccdcef', '#fff3cf'];
export const avBg = (id = '') => AV_BG[(id.charCodeAt(0) + id.charCodeAt(id.length - 1)) % AV_BG.length];

/** 카드 왼쪽 위 배지: 카테고리 이름 */
export const badgeText = (p) => categoryById(p.category)?.name || '';

export function postCard(p, { onChanged } = {}) {
  const { title, body } = splitPost(p.preview);
  const photos = p.image_paths || [];

  const likeBtn = h('button', { class: `stat ${p.liked ? 'liked' : ''}`, 'aria-label': '좋아요' }, icon('heart', 17), h('span', null, fmtNum(p.like_count)));
  let busy = false;
  likeBtn.addEventListener('click', async (e) => {
    e.stopPropagation();
    if (busy) return;
    if (!state.session) { toast('로그인이 필요해요'); go('/login'); return; }
    busy = true;
    try {
      const nowLiked = await toggleLike(p.id);
      p.like_count += nowLiked ? 1 : -1;
      p.liked = nowLiked;
      likeBtn.classList.toggle('liked', nowLiked);
      likeBtn.lastChild.textContent = fmtNum(p.like_count);
      onChanged?.(p);
    } catch (err) {
      toast(friendlyError(err));
    } finally {
      busy = false;
    }
  });

  const badge = h('span', { class: 'tag-badge' }, badgeText(p));
  return h('article', { class: `card post-card ${photos.length ? '' : 'nophoto'}`, onclick: () => go(`/post/${p.id}`), tabindex: 0 },
    photos.length
      ? h('div', { class: 'cover' },
        photoImg(photos[0], { thumb: true }),
        badge,
        photos.length > 1 ? h('span', { class: 'count' }, `1/${photos.length}`) : null)
      : null,
    h('div', { class: 'info' },
      photos.length ? null : badge,
      h('div', { class: 'title' }, title),
      h('div', { class: 'foot' },
        h('div', { class: 'by' },
          avatarFull(p.avatar, 44, avBg(p.author_id)),
          h('span', { class: 't' }, h('b', null, p.nickname || '이웃'), ` · ${p.region_name || '전국'}${p.created_at ? ` · ${timeAgo(p.created_at)}` : ''}`)),
        likeBtn,
        h('span', { class: 'stat' }, icon('comment', 16), fmtNum(p.comment_count)))));
}
