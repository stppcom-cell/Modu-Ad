// 댓글 목록: 좋아요 · 답글(한 단계) · 삭제. 글 상세 화면(views/post.js)에서 써요.
import { h, add, clear, icon, toast, timeAgo, fmtNum, confirmDialog } from '../lib/dom.js';
import * as api from '../services/api.js';
import { avatarFull } from './avatarView.js';
import { avBg } from './postCard.js';
import { friendlyError } from '../lib/errors.js';
import { linkify } from '../lib/linkify.js';

export function commentList({ postId, isAdmin, needLogin, showProfile, onCount }) {
  const el = h('div');
  let openReplyId = null;   // 답글 입력칸은 한 번에 하나만

  async function load() {
    try {
      const rows = await api.getComments(postId);
      clear(el);
      if (!rows.length) return add(el, h('p', { class: 'muted small cmt-empty' }, '첫 댓글을 남겨 보세요.'));
      const tops = new Set(rows.filter((c) => !c.parent_id).map((c) => c.id));
      const replies = new Map();
      rows.filter((c) => c.parent_id && tops.has(c.parent_id)).forEach((c) => replies.set(c.parent_id, [...(replies.get(c.parent_id) || []), c]));
      // 원댓글 아래에 답글. 원댓글이 지워졌거나 안 보이는 답글은 따로 보여 줘요
      rows.filter((c) => !c.parent_id || !tops.has(c.parent_id)).forEach((c) => {
        add(el, item(c, c.is_reply));
        (replies.get(c.id) || []).forEach((r) => add(el, item(r, true)));
      });
    } catch (e) { toast(friendlyError(e)); }
  }

  function item(c, isReply) {
    let liked = !!c.liked, count = c.like_count || 0;
    const num = h('span', null, count ? fmtNum(count) : '좋아요');
    const likeBtn = h('button', { class: `c-act${liked ? ' on' : ''}`, 'aria-label': '댓글 좋아요', 'aria-pressed': String(liked) }, icon('heart', 15), num);
    likeBtn.addEventListener('click', async () => {
      if (needLogin()) return;
      likeBtn.disabled = true;
      try {
        liked = await api.toggleCommentLike(c.id);
        count = Math.max(0, count + (liked ? 1 : -1));
        likeBtn.classList.toggle('on', liked);
        likeBtn.setAttribute('aria-pressed', String(liked));
        num.textContent = count ? fmtNum(count) : '좋아요';
      } catch (e) { toast(friendlyError(e)); } finally { likeBtn.disabled = false; }
    });
    const replyHolder = h('div');
    const replyBtn = h('button', { class: 'c-act', onclick: () => { if (!needLogin()) toggleReply(c, replyHolder); } }, icon('comment', 15), '답글');
    return h('div', { class: `comment${isReply ? ' reply' : ''}` },
      h('button', { class: 'c-av', 'aria-label': `${c.nickname} 프로필 보기`, onclick: () => showProfile(c.author_id) }, avatarFull(c.avatar, isReply ? 38 : 52, avBg(c.author_id))),
      h('div', { class: 'c-body' },
        h('div', { class: 'c-name' }, h('button', { class: 'c-nick', onclick: () => showProfile(c.author_id) }, c.nickname), h('span', { class: 'muted small c-time' }, timeAgo(c.created_at))),
        h('div', { class: 'c-text' }, ...linkify(c.content)),
        h('div', { class: 'c-acts' }, likeBtn, replyBtn),
        replyHolder),
      (c.is_mine || isAdmin) ? h('button', { class: 'icon-btn', 'aria-label': '댓글 삭제', onclick: async () => {
        if (!(await confirmDialog('댓글을 삭제할까요?', { okText: '삭제', danger: true }))) return;
        try { await api.deleteComment(c.id); onCount(-1); load(); } catch (e) { toast(friendlyError(e)); }
      } }, icon('trash', 18)) : '');
  }

  function toggleReply(c, holder) {
    const wasOpen = openReplyId === c.id && holder.firstChild;
    el.querySelectorAll('.reply-form').forEach((f) => f.remove());
    openReplyId = null;
    if (wasOpen) return;
    openReplyId = c.id;
    const input = h('textarea', { class: 'textarea', maxlength: 500, rows: 2, placeholder: `${c.nickname}님에게 답글 (최대 500자)`, 'aria-label': '답글' });
    const send = h('button', { class: 'btn primary small' }, '답글 등록');
    send.addEventListener('click', async () => {
      const text = input.value.trim();
      if (!text) return;
      send.disabled = true;
      try { await api.addComment(postId, text, c.id); openReplyId = null; onCount(1); await load(); } catch (e) { toast(friendlyError(e)); send.disabled = false; }
    });
    add(holder, h('div', { class: 'reply-form' }, input, send));
    input.focus();
  }

  return { el, load };
}
