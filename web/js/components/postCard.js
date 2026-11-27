import { h, icon, timeAgo, fmtNum, toast } from '../lib/dom.js';
import { avatarBadge } from './avatarView.js';
import { thumbUrl } from '../services/storage.js';
import { go } from '../router.js';
import { state } from '../state.js';
import { toggleLike } from '../services/api.js';
import { friendlyError } from '../lib/errors.js';

const AV_BG = ['#e6dcff', '#d6f3ee', '#ffe4d9', '#dbe7ff', '#fff0c9'];
export const avBg = (id = '') => AV_BG[(id.charCodeAt(0) + id.charCodeAt(id.length - 1)) % AV_BG.length];

function photos(paths) {
  if (!paths?.length) return null;
  const show = paths.slice(0, 4);
  const extra = paths.length - 4;
  return h('div', { class: 'photo-grid', style: { gridTemplateColumns: `repeat(${show.length}, 1fr)` } },
    show.map((p, i) => h('div', { class: 'ph' },
      h('img', { src: thumbUrl(p), alt: '', loading: 'lazy', decoding: 'async' }),
      i === 3 && extra > 0 ? h('div', { class: 'more' }, `+${extra}`) : null)));
}

export function postCard(p, { onChanged } = {}) {
  const likeBtn = h('button', { class: p.liked ? 'liked' : '', 'aria-label': '좋아요' }, icon('thumb', 20), h('span', null, `좋아요 ${fmtNum(p.like_count)}`));
  let busy = false;
  likeBtn.addEventListener('click', async (e) => {
    e.stopPropagation();
    if (busy) return;
    busy = true;
    try {
      const nowLiked = await toggleLike(p.id);
      p.like_count += nowLiked ? 1 : -1;
      p.liked = nowLiked;
      likeBtn.classList.toggle('liked', nowLiked);
      likeBtn.lastChild.textContent = `좋아요 ${fmtNum(p.like_count)}`;
      onChanged?.(p);
    } catch (err) {
      toast(friendlyError(err));
    } finally {
      busy = false;
    }
  });

  const shareBtn = h('button', { 'aria-label': '공유' }, icon('share', 20), h('span', null, '공유'));
  shareBtn.addEventListener('click', async (e) => {
    e.stopPropagation();
    const url = `${state.config.APP_URL || location.origin + location.pathname}#/post/${p.id}`;
    try {
      if (navigator.share) await navigator.share({ title: '모두의 광고', text: p.preview.slice(0, 60), url });
      else { await navigator.clipboard.writeText(url); toast('링크를 복사했어요'); }
    } catch { /* 취소 */ }
  });

  const reward = p.reward_level > 0 ? h('span', { class: 'badge reward', title: '이 글을 열람하면 받는 포인트' }, `+${p.reward_level * (state.settings.view_reward_unit || 10)}P`) : null;

  return h('article', { class: 'card post-card', onclick: () => go(`/post/${p.id}`), tabindex: 0 },
    h('div', { class: 'who' },
      avatarBadge(p.avatar, 46, avBg(p.author_id)),
      h('div', { class: 'grow' },
        h('div', { class: 'name' }, p.nickname || '이웃'),
        h('div', { class: 'meta' },
          h('span', { class: 'region-tag' }, icon('pin', 12), p.region_name || ''),
          h('span', null, timeAgo(p.created_at)))),
      reward),
    h('p', { class: 'body' }, p.preview),
    photos(p.image_paths),
    h('div', { class: 'post-actions' },
      likeBtn,
      h('button', { 'aria-label': '댓글' }, icon('comment', 20), h('span', null, `댓글 ${fmtNum(p.comment_count)}`)),
      shareBtn));
}
