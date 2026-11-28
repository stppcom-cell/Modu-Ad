// 글 상세: 사진(큰 것), 지도, 좋아요, 댓글, 신고/차단, 내 글 수정·삭제, 열람 보상
import { h, add, fill, icon, toast, timeAgo, fmtNum, openSheet, confirmDialog, clear } from '../lib/dom.js';
import { state } from '../state.js';
import * as api from '../services/api.js';
import { refreshPoints } from '../services/auth.js';
import { publicUrl, removePostImages } from '../services/storage.js';
import { subbar } from '../components/tabbar.js';
import { avatarBadge } from '../components/avatarView.js';
import { avBg } from '../components/postCard.js';
import { showMiniMap, ATTRIBUTION } from '../components/mapPicker.js';
import { mapLinks } from '../lib/maplinks.js';
import { friendlyError } from '../lib/errors.js';
import { loadRegions } from '../lib/regions.js';
import { back } from '../router.js';

const REPORT_REASONS = [['spam', '스팸/광고 도배'], ['fraud', '사기/허위 정보'], ['illegal', '불법/위험한 내용'], ['abuse', '욕설/비방/혐오'], ['other', '기타']];

export async function render({ params }) {
  await loadRegions();
  const root = h('main', { class: 'page no-nav detail' });
  add(root, subbar('글 보기'), h('div', { class: 'pad' }, h('div', { class: 'skeleton', style: { height: '260px' } })));
  let map;

  (async () => {
    let post;
    try { post = await api.getPost(params.id); } catch (e) { toast(friendlyError(e)); }
    if (!post) { fill(root, subbar('글 보기'), h('div', { class: 'empty-state' }, '삭제되었거나 볼 수 없는 글이에요.')); return; }

    // 열람 보상 (서버가 중복/한도 검사)
    api.viewPost(post.id).then(async (got) => {
      if (got > 0) { toast(`열람 보상 +${got}P 🎉`); await refreshPoints(); }
    }).catch(() => {});

    const likeBtn = h('button', { class: post.liked ? 'liked' : '' }, icon('thumb', 20), h('span', null, `좋아요 ${fmtNum(post.like_count)}`));
    likeBtn.addEventListener('click', async () => {
      try {
        const on = await api.toggleLike(post.id);
        post.like_count += on ? 1 : -1; post.liked = on;
        likeBtn.classList.toggle('liked', on);
        likeBtn.lastChild.textContent = `좋아요 ${fmtNum(post.like_count)}`;
      } catch (e) { toast(friendlyError(e)); }
    });

    const commentsBox = h('div');
    const input = h('input', { class: 'input', placeholder: '댓글을 입력하세요', maxlength: 500 });
    const sendBtn = h('button', { class: 'btn blue small' }, '등록');

    async function loadComments() {
      try {
        const rows = await api.getComments(post.id);
        clear(commentsBox);
        if (!rows.length) add(commentsBox, h('p', { class: 'muted small', style: { padding: '10px 0' } }, '첫 댓글을 남겨 보세요.'));
        rows.forEach((c) => add(commentsBox, h('div', { class: 'comment' },
          avatarBadge(c.avatar, 36, avBg(c.author_id)),
          h('div', { class: 'c-body' },
            h('div', { class: 'c-name' }, c.nickname, h('span', { class: 'muted small', style: { marginLeft: '6px', fontWeight: 400 } }, timeAgo(c.created_at))),
            h('div', { class: 'c-text' }, c.content)),
          c.is_mine ? h('button', { class: 'icon-btn', 'aria-label': '댓글 삭제', onclick: async () => {
            if (!(await confirmDialog('댓글을 삭제할까요?', { okText: '삭제', danger: true }))) return;
            try { await api.deleteComment(c.id); post.comment_count -= 1; loadComments(); } catch (e) { toast(friendlyError(e)); }
          } }, icon('trash', 18)) : '')));
      } catch (e) { toast(friendlyError(e)); }
    }
    sendBtn.addEventListener('click', async () => {
      const text = input.value.trim();
      if (!text) return;
      sendBtn.disabled = true;
      try { await api.addComment(post.id, text); input.value = ''; post.comment_count += 1; await loadComments(); } catch (e) { toast(friendlyError(e)); } finally { sendBtn.disabled = false; }
    });

    // 더보기 메뉴 (내 글: 수정/삭제, 남의 글: 신고/차단)
    const menuBtn = h('button', { class: 'icon-btn', 'aria-label': '더보기', onclick: () => openMenu() }, '⋯');
    function openMenu() {
      const body = h('div', { class: 'sheet-body col', style: { gap: '8px' } });
      const ctl = openSheet(body, { title: '메뉴' });
      if (post.is_mine) {
        add(body, 
          h('button', { class: 'btn ghost block', onclick: () => { ctl.close(); editContent(); } }, icon('edit', 18), '내용 수정'),
          h('button', { class: 'btn danger block', onclick: async () => {
            ctl.close();
            if (!(await confirmDialog('이 글을 삭제할까요? 되돌릴 수 없어요.', { okText: '삭제', danger: true }))) return;
            try { await api.deletePost(post.id); await removePostImages(post.image_paths || []); toast('삭제했어요'); back(); } catch (e) { toast(friendlyError(e)); }
          } }, icon('trash', 18), '글 삭제'));
      } else {
        add(body, 
          h('button', { class: 'btn ghost block', onclick: () => { ctl.close(); reportFlow(); } }, icon('flag', 18), '신고하기'),
          h('button', { class: 'btn ghost block', onclick: async () => {
            ctl.close();
            if (!(await confirmDialog(`${post.nickname}님을 차단할까요? 이 사용자의 글과 댓글이 보이지 않아요.`, { okText: '차단' }))) return;
            try { await api.blockUser(post.author_id); toast('차단했어요'); back(); } catch (e) { toast(friendlyError(e)); }
          } }, '이 사용자 차단'));
      }
    }
    function editContent() {
      const ta = h('textarea', { class: 'textarea', maxlength: 2000 });
      ta.value = post.content;
      const save = h('button', { class: 'btn primary block', onclick: async () => {
        const v = ta.value.trim();
        if (!v) return toast('내용을 입력해 주세요');
        save.disabled = true;
        try { await api.updatePostContent(post.id, v); post.content = v; contentEl.textContent = v; ctl.close(); toast('수정했어요'); } catch (e) { toast(friendlyError(e)); save.disabled = false; }
      } }, '저장');
      const ctl = openSheet(h('div', { class: 'sheet-body' }, ta, h('div', { style: { height: '10px' } }), save), { title: '내용 수정' });
    }
    function reportFlow() {
      const body = h('div', { class: 'sheet-body col', style: { gap: '8px' } });
      const ctl = openSheet(body, { title: '신고 사유' });
      REPORT_REASONS.forEach(([id, label]) => add(body, h('button', { class: 'btn ghost block', onclick: async () => {
        try { await api.reportPost(post.id, id); ctl.close(); toast('신고가 접수되었어요. 검토 후 조치할게요.'); } catch (e) { toast(friendlyError(e)); }
      } }, label)));
    }

    const contentEl = h('p', { class: 'content' }, post.content);
    const photos = (post.image_paths || []).length
      ? h('div', { class: 'detail-photos' }, post.image_paths.map((p) => h('img', { src: publicUrl(p), alt: '첨부 사진', loading: 'lazy', decoding: 'async' })))
      : '';
    const mapEl = post.lat != null ? h('div', null,
      h('div', { class: 'row gap', style: { marginTop: '14px', fontWeight: 700 } }, icon('pin', 18), post.place_name || '위치'),
      h('div', { class: 'mini-map' }),
      mapLinks(post.lat, post.lng, post.place_name || '').el,
      h('p', { class: 'attribution' }, `지도 ${ATTRIBUTION}`)) : '';

    fill(root, 
      subbar('글 보기', { right: menuBtn }),
      photos,
      h('div', { class: 'pad' },
        h('div', { class: 'row gap', style: { marginBottom: '12px' } },
          avatarBadge(post.avatar, 48, avBg(post.author_id)),
          h('div', { class: 'grow' }, h('b', null, post.nickname), h('div', { class: 'muted small' }, `${post.region_name || ''} · ${timeAgo(post.created_at)}`)),
          post.reward_level > 0 ? h('span', { class: 'badge' }, `⭐${post.reward_level}`) : ''),
        contentEl, mapEl,
        h('div', { class: 'post-actions' }, likeBtn, h('button', null, icon('comment', 20), h('span', null, `댓글 ${fmtNum(post.comment_count)}`)),
          h('button', { onclick: async () => { const url = `${state.config.APP_URL || location.origin + location.pathname}#/post/${post.id}`; try { if (navigator.share) await navigator.share({ url, title: '모두의 광고' }); else { await navigator.clipboard.writeText(url); toast('링크를 복사했어요'); } } catch { /* 취소 */ } } }, icon('share', 20), h('span', null, '공유'))),
        h('h3', { style: { margin: '18px 0 4px' } }, '댓글'),
        commentsBox,
        h('div', { class: 'comment-form' }, input, sendBtn)));

    if (post.lat != null) {
      const box = root.querySelector('.mini-map');
      showMiniMap(box, post.lat, post.lng).then((m) => { map = m; }).catch(() => { box.textContent = '지도를 불러오지 못했어요.'; });
    }
    loadComments();
  })();

  return { el: root, cleanup: () => { try { map?.remove(); } catch { /* 이미 정리됨 */ } } };
}
