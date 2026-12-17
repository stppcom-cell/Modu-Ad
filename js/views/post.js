// 글 상세: 사진(큰 것), 지도, 좋아요, 댓글, 신고/차단, 내 글 수정·삭제, 열람 보상
import { h, add, fill, icon, toast, timeAgo, fmtNum, openSheet, confirmDialog, clear } from '../lib/dom.js';
import { state, categoryById } from '../state.js';
import * as api from '../services/api.js';
import { refreshPoints } from '../services/auth.js';
import { photoImg, thumbUrl, removePostImages, uploadImages } from '../services/storage.js';
import { photoManager } from '../components/photoManager.js';
import { avatarFull } from '../components/avatarView.js';
import { avBg, badgeText } from '../components/postCard.js';
import { splitPost, joinPost, TITLE_MAX, BODY_MAX, PLACE_HINT, CONTACT_MAX, CONTACT_HINT, CONTACT_LOCK_NOTE, telHref, contactEnabled } from '../lib/content.js';
import { mapLinks } from '../lib/maplinks.js';
import { friendlyError } from '../lib/errors.js';
import { loadRegions, getRegion, regionFull } from '../lib/regions.js';
import { pickRegion } from '../components/regionPicker.js';
import { linkify } from '../lib/linkify.js';
import { back, go } from '../router.js';
import { shareLink } from '../lib/share.js';

const REPORT_REASONS = [['spam', '스팸/광고 도배'], ['fraud', '사기/허위 정보'], ['illegal', '불법/위험한 내용'], ['abuse', '욕설/비방/혐오'], ['other', '기타']];

const p2 = (n) => String(n).padStart(2, '0');
const kst = (iso) => new Date(new Date(iso).getTime() + 9 * 3600e3);
const fmtDate = (iso) => { const d = kst(iso); return `${d.getUTCFullYear()}.${p2(d.getUTCMonth() + 1)}.${p2(d.getUTCDate())}`; };
const fmtDateTime = (iso) => { const d = kst(iso); return `${fmtDate(iso)} ${p2(d.getUTCHours())}:${p2(d.getUTCMinutes())}`; };

// 맨 위 "글 보기" 칸은 없앴어요. 폰에서만 작은 뒤로가기 화살표가 보여요 (PC는 위쪽 메뉴 사용)
const backRow = () => h('div', { class: 'detail-back' }, h('button', { class: 'icon-btn', 'aria-label': '뒤로가기', onclick: () => back() }, icon('back', 24)));

export async function render({ params }) {
  await loadRegions();
  const root = h('main', { class: 'page no-nav detail' });
  add(root, backRow(), h('div', { class: 'pad' }, h('div', { class: 'skeleton', style: { height: '260px' } })));
  const cleanups = [];

  (async () => {
    let post;
    try { post = await api.getPost(params.id); } catch (e) { toast(friendlyError(e)); }
    if (!post) { fill(root, backRow(), h('div', { class: 'empty-state' }, '삭제되었거나 볼 수 없는 글이에요.')); return; }

    // 열람 보상 (서버가 중복/한도 검사)
    const needLogin = () => { if (state.session) return false; toast('로그인이 필요해요'); go('/login'); return true; };
    // 조회수는 글을 열 때마다 +1 (비회원 포함). 화면의 숫자도 바로 반영
    const viewEl = h('span', { class: 'stat-mini' }, icon('eye', 17), `조회 ${fmtNum(post.view_count)}`);
    api.viewPost(post.id).then(() => {
      post.view_count += 1; viewEl.lastChild.textContent = `조회 ${fmtNum(post.view_count)}`;
    }).catch(() => {});

    // 글 열람 포인트 버튼: 글당 1번, 열고 몇 초 뒤부터 활성, 하루 한도 (지급·검사는 모두 서버)
    const rewardBox = h('div', { class: 'reward-note' });
    const RW = { claimed: false, reward: state.settings.view_click_reward || 4, today: 0, cap: state.settings.view_click_daily_cap || 20, delay: state.settings.view_click_delay_sec || 3 };
    let waitLeft = RW.delay + 1;   // 서버 기준(3초)보다 1초 여유
    let timer = null;
    function drawReward() {
      if (post.is_mine) { rewardBox.classList.add('hidden'); return; }
      rewardBox.classList.remove('hidden');
      if (RW.claimed) { fill(rewardBox, `✅ 이 글의 열람 포인트 +${RW.reward}P 를 받았어요`); return; }
      if (RW.today + RW.reward > RW.cap) { fill(rewardBox, `오늘 받을 수 있는 열람 포인트(${RW.cap}P)를 모두 받았어요. 내일 또 만나요!`); return; }
      const btn = h('button', { class: 'btn primary small', disabled: waitLeft > 0 }, waitLeft > 0 ? `🎁 ${waitLeft}초 뒤 받을 수 있어요` : `🎁 포인트 받기 +${RW.reward}P`);
      btn.addEventListener('click', async () => {
        if (needLogin()) return;
        btn.disabled = true;
        try {
          RW.reward = await api.claimViewReward(post.id);
          RW.claimed = true; RW.today += RW.reward;
          toast(`열람 포인트 +${RW.reward}P 🎉`); await refreshPoints();
        } catch (e) {
          const m = String(e?.message || e);
          if (m.includes('already_claimed')) { RW.claimed = true; toast('이미 포인트를 받은 글이에요'); }
          else if (m.includes('daily_cap')) { RW.today = RW.cap; toast('오늘 받을 수 있는 열람 포인트를 모두 받았어요'); }
          else if (m.includes('too_early')) { waitLeft = 2; toast('잠시 뒤에 다시 눌러 주세요'); }
          else toast(friendlyError(e));
        }
        drawReward();
      });
      fill(rewardBox, h('span', null, `다른 사람의 글 읽고 `), btn, h('small', { class: 'rw-sub' }, ` 오늘 ${RW.today}/${RW.cap}P`));
    }
    if (!post.is_mine) {
      drawReward();
      cleanups.push(() => clearInterval(timer));
      timer = setInterval(() => { if (waitLeft > 0) { waitLeft -= 1; drawReward(); } else { clearInterval(timer); } }, 1000);
      if (state.session) api.getViewRewardStatus(post.id).then((st) => { if (st) { Object.assign(RW, { claimed: st.claimed, today: st.today, reward: st.reward, cap: st.cap, delay: st.delay }); drawReward(); } }).catch(() => {});
    } else rewardBox.classList.add('hidden');

    const likeBtn = h('button', { class: post.liked ? 'liked' : '', 'aria-label': '좋아요' }, icon('heart', 20), h('span', null, fmtNum(post.like_count)));
    likeBtn.addEventListener('click', async () => {
      if (needLogin()) return;
      try {
        const on = await api.toggleLike(post.id);
        post.like_count += on ? 1 : -1; post.liked = on;
        likeBtn.classList.toggle('liked', on);
        likeBtn.lastChild.textContent = fmtNum(post.like_count);
      } catch (e) { toast(friendlyError(e)); }
    });

    const commentsBox = h('div');
    const input = h('textarea', { class: 'textarea', placeholder: '댓글을 남겨 보세요. (최대 500자)', maxlength: 500, rows: 3, 'aria-label': '댓글' });
    const cmtCount = h('span', { class: 'hint' }, '0/500');
    input.addEventListener('input', () => { cmtCount.textContent = `${input.value.length}/500`; });
    const sendBtn = h('button', { class: 'btn primary' }, '댓글 등록');

    const isAdmin = !!state.profile?.is_admin;   // 관리자 표시는 화면용일 뿐, 실제 삭제 권한은 서버가 판단해요
    async function loadComments() {
      try {
        const rows = await api.getComments(post.id);
        clear(commentsBox);
        if (!rows.length) add(commentsBox, h('p', { class: 'muted small', style: { padding: '10px 0' } }, '첫 댓글을 남겨 보세요.'));
        rows.forEach((c) => add(commentsBox, h('div', { class: 'comment' },
          h('button', { class: 'c-av', 'aria-label': `${c.nickname} 프로필 보기`, onclick: () => showProfile(c.author_id) }, avatarFull(c.avatar, 52, avBg(c.author_id))),
          h('div', { class: 'c-body' },
            h('div', { class: 'c-name' }, h('button', { class: 'c-nick', onclick: () => showProfile(c.author_id) }, c.nickname), h('span', { class: 'muted small', style: { marginLeft: '6px', fontWeight: 400 } }, timeAgo(c.created_at))),
            h('div', { class: 'c-text' }, ...linkify(c.content))),
          (c.is_mine || isAdmin) ? h('button', { class: 'icon-btn', 'aria-label': '댓글 삭제', onclick: async () => {
            if (!(await confirmDialog('댓글을 삭제할까요?', { okText: '삭제', danger: true }))) return;
            try { await api.deleteComment(c.id); post.comment_count -= 1; loadComments(); } catch (e) { toast(friendlyError(e)); }
          } }, icon('trash', 18)) : '')));
      } catch (e) { toast(friendlyError(e)); }
    }
    sendBtn.addEventListener('click', async () => {
      if (needLogin()) return;
      const text = input.value.trim();
      if (!text) return;
      sendBtn.disabled = true;
      try { await api.addComment(post.id, text); input.value = ''; cmtCount.textContent = '0/500'; post.comment_count += 1; await loadComments(); } catch (e) { toast(friendlyError(e)); } finally { sendBtn.disabled = false; }
    });

    // 남의 글 버튼: 신고 · 작성자 차단 · (관리자) 삭제 — 위치 아래에 버튼으로 보여요. (내 글은 아래 수정/삭제 버튼)
    const actionBox = h('div', { class: 'action-box' });
    if (!post.is_mine) {
      const removePost = async (msg) => {
        if (!(await confirmDialog(msg, { okText: '삭제', danger: true }))) return;
        try { await api.deletePost(post.id); await removePostImages(post.image_paths || []); toast('삭제했어요'); back(); } catch (e) { toast(friendlyError(e)); }
      };
      add(actionBox,
        h('button', { class: 'btn outline-pill', onclick: () => { if (!needLogin()) reportFlow(); } }, icon('flag', 16), '신고'),
        h('button', { class: 'btn outline-pill', onclick: async () => {
          if (needLogin()) return;
          if (!(await confirmDialog(`${post.nickname}님을 차단할까요? 이 사용자의 글과 댓글이 보이지 않아요.`, { okText: '차단' }))) return;
          try { await api.blockUser(post.author_id); toast('차단했어요'); back(); } catch (e) { toast(friendlyError(e)); }
        } }, '작성자 차단'),
        isAdmin ? h('button', { class: 'btn outline-pill danger-pill', onclick: () => removePost('[관리자] 이 글을 삭제할까요? 되돌릴 수 없어요.') }, icon('trash', 16), '관리자 삭제') : '');
    } else actionBox.classList.add('hidden');
    // 글 수정: 제목/내용 · 위치(지명·주소) · 사진 순서. 바뀐 것만 서버로 보내요.
    function editContent() {
      const { title: t0, body: b0 } = splitPost(post.content);
      const titleIn = h('input', { class: 'input', maxlength: TITLE_MAX, 'aria-label': '제목' });
      const ta = h('textarea', { class: 'textarea', maxlength: BODY_MAX, 'aria-label': '상세 내용' });
      const placeIn = h('input', { class: 'input', maxlength: 80, placeholder: '예: 부산 해운대구 우동 123 / 해운대역', 'aria-label': '위치' });
      const contactIn = h('input', { class: 'input', maxlength: CONTACT_MAX, placeholder: '예: 010-1234-5678 / 카카오톡 ID', 'aria-label': '연락처' });
      titleIn.value = t0; ta.value = b0; placeIn.value = post.place_name || ''; contactIn.value = post.contact || '';
      const pm = photoManager((post.image_paths || []).map((path) => ({ path })), { max: 5, thumbOf: thumbUrl });   // 사진 추가·삭제·순서 변경
      // 카테고리 · 노출 지역 (글쓰기 때 고른 항목을 전부 다시 바꿀 수 있어요)
      const ed = { category: post.category || null, region: post.region_code || 'ALL' };
      const optBox = h('div');
      const regionText = () => (ed.region === 'ALL' ? '전국 (모든 지역에 노출)' : regionFull(ed.region));
      function drawOpts() {
        fill(optBox,
          h('div', { class: 'block-title' }, '카테고리'),
          h('div', { class: 'chips wrap' },
            state.categories.map((c) => h('button', { class: `chip cat ${ed.category === c.id ? 'sel' : ''}`, onclick: () => { ed.category = ed.category === c.id ? null : c.id; drawOpts(); } }, c.name))),
          h('button', { class: 'opt-row', onclick: async () => {
            const r = await pickRegion({ value: ed.region === 'ALL' ? null : ed.region, minLevel: 1, title: '노출 지역 (시·구·동 어디든 선택)', allowNationwide: true });
            if (r) { ed.region = r; drawOpts(); }
          } }, icon('target', 20), h('span', null, '노출 지역'), h('span', { class: 'val' }, regionText())));
      }
      drawOpts();
      const save = h('button', { class: 'btn primary block', onclick: async () => {
        const title = titleIn.value.trim();
        if (!title) return toast('제목을 입력해 주세요');
        const content = joinPost(title, ta.value);
        const place = placeIn.value.trim() || null;
        const contact = contactIn.value.trim() || null;
        save.disabled = true;
        try {
          const patch = {};
          if (content !== post.content) patch.content = content;
          if (place !== (post.place_name || null)) patch.place_name = place;
          if (contact !== (post.contact || null)) patch.contact = contact;
          if (ed.category !== (post.category || null)) patch.category = ed.category;
          if (Object.keys(patch).length) {   // 바뀐 칸만 보내요
            await api.updatePost(post.id, patch);
            Object.assign(post, patch);
            post.has_contact = !!post.contact;
          }
          if (ed.region !== (post.region_code || 'ALL')) {
            await api.setPostRegion(post.id, ed.region);
            post.region_code = ed.region === 'ALL' ? null : ed.region;
            post.region_name = ed.region === 'ALL' ? null : (getRegion(ed.region)?.name || null);
          }
          const cur = pm.items();
          const oldPaths = post.image_paths || [];
          const sameAsBefore = cur.length === oldPaths.length && cur.every((x, i) => x.path === oldPaths[i]);
          if (!sameAsBefore) {
            save.textContent = '사진 올리는 중…';
            const fresh = cur.filter((x) => x.file);
            const uploaded = fresh.length ? await uploadImages(fresh.map((x) => x.file)) : [];
            let k = 0;
            const finalPaths = cur.map((x) => x.path || uploaded[k++]);
            try { await api.setPostImages(post.id, finalPaths); } catch (e) { await removePostImages(uploaded); throw e; }   // 실패하면 방금 올린 사진도 정리
            await removePostImages(oldPaths.filter((pp) => !finalPaths.includes(pp)));   // 뺀 사진은 저장소에서도 삭제 (용량 절약)
            post.image_paths = finalPaths;
            pm.revoke();
            drawStrip();
          }
          drawContent(); drawPlace(); drawContact(); drawMeta(); ctl.close(); toast('수정했어요');
        } catch (e) { toast(friendlyError(e)); save.disabled = false; save.textContent = '저장'; }
      } }, '저장');
      const ctl = openSheet(h('div', { class: 'sheet-body' },
        h('div', { class: 'block-title' }, '제목'), titleIn,
        h('div', { class: 'block-title' }, '상세 내용'), ta,
        h('div', { class: 'block-title' }, '위치 (정확한 지명이나 주소)'), placeIn, h('p', { class: 'hint place-hint' }, PLACE_HINT),
        h('div', null, h('div', { class: 'block-title' }, '전화번호 / 연락처 (선택)'),
          contactEnabled() || post.contact ? h('div', null, contactIn, h('p', { class: 'hint place-hint' }, CONTACT_HINT)) : h('div', { class: 'contact-lock' }, CONTACT_LOCK_NOTE)),
        optBox,
        h('div', { class: 'block-title' }, '사진 (추가·삭제·순서 변경)'), pm.el,
        h('div', { style: { height: '10px' } }), save), { title: '글 수정' });
    }
    function reportFlow() {
      const body = h('div', { class: 'sheet-body col', style: { gap: '8px' } });
      const ctl = openSheet(body, { title: '신고 사유' });
      REPORT_REASONS.forEach(([id, label]) => add(body, h('button', { class: 'btn ghost block', onclick: async () => {
        try { await api.reportPost(post.id, id); ctl.close(); toast('신고가 접수되었어요. 검토 후 조치할게요.'); } catch (e) { toast(friendlyError(e)); }
      } }, label)));
    }

    // 카테고리 배지 · 지역/날짜 줄 (글 수정에서 바뀌면 다시 그려요)
    const tagRow = h('div', { class: 'tag-row' });
    const metaEl = h('span', { class: 'meta' });
    function drawMeta() {
      fill(tagRow, post.category ? h('span', { class: 'tag-badge' }, categoryById(post.category)?.name || '') : '');
      metaEl.textContent = `${post.region_name || '전국'} · ${fmtDateTime(post.created_at)} (${timeAgo(post.created_at)})`;
    }
    drawMeta();
    const titleEl = h('h1', { class: 'd-title' });
    const contentEl = h('p', { class: 'content' });
    let bodyWrap;
    function drawContent() {
      const { title, body } = splitPost(post.content);
      fill(titleEl, ...linkify(title));
      fill(contentEl, ...linkify(body));
      bodyWrap?.classList.toggle('hidden', !body && !post.is_mine);
    }
    drawContent();
    const imgs = post.image_paths || [];
    // 사진은 둥근 모서리로 깔끔하게, 가로 폭에 맞춰 세로로 이어서 보여줘요
    const strip = h('div', { class: 'detail-photos rounded' });
    const sheetEl = h('div', { class: 'detail-sheet nophoto' });
    function drawStrip() {   // 사진이 바뀌면(수정) 다시 그려요
      const list = post.image_paths || [];
      fill(strip, ...list.map((p, i) => photoImg(p, { eager: i === 0, alt: `첨부 사진 ${i + 1}` })));
      strip.classList.toggle('hidden', !list.length);
      sheetEl.classList.toggle('no-photo-wide', !list.length);
    }
    drawStrip();
    // 사진을 누르면 크게, 한 번 더 누르면 닫힘
    function openLightbox(src) {
      const box = h('div', { class: 'lightbox', role: 'dialog', 'aria-label': '사진 크게 보기' }, h('img', { src, alt: '' }), h('span', { class: 'lb-hint' }, '한 번 더 누르면 닫혀요'));
      const close = () => { box.remove(); document.removeEventListener('keydown', onKey); document.body.classList.remove('no-scroll'); };
      const onKey = (e) => { if (e.key === 'Escape') close(); };
      box.addEventListener('click', close);
      document.addEventListener('keydown', onKey);
      document.body.classList.add('no-scroll');
      document.body.append(box);
      cleanups.push(close);
    }
    strip.addEventListener('click', (e) => { const im = e.target.closest('img'); if (im) openLightbox(im.currentSrc || im.src); });

    // 글쓴이 프로필 (아바타를 누르면)
    const wide = matchMedia('(min-width: 900px)').matches;   // PC·태블릿(넓은 화면)이면 아바타를 더 크게
    async function showProfile(uid) {
      const body = h('div', { class: 'sheet-body prof-sheet' }, h('p', { class: 'muted' }, '불러오는 중…'));
      openSheet(body, { title: '프로필' });
      try {
        const u = await api.getPublicProfile(uid);
        if (!u) { fill(body, h('p', { class: 'muted' }, '정보를 찾지 못했어요.')); return; }
        fill(body,
          h('div', { class: 'prof-av' }, avatarFull(u.avatar, wide ? 230 : 190, avBg(uid))),   // 프로필은 크게 보여요
          h('div', { class: 'prof-name' }, u.nickname),
          h('div', { class: 'prof-tags' }, u.region_name ? h('span', { class: 'tag-badge' }, u.region_name) : ''),
          h('div', { class: 'prof-stats' }, h('div', null, h('b', null, fmtNum(u.post_count)), h('span', null, '광고')), h('div', null, h('b', null, fmtDate(u.created_at)), h('span', null, '가입일'))));
      } catch (e) { fill(body, h('p', { class: 'muted' }, friendlyError(e))); }
    }

    // 연락처: 로그인한 회원에게만 보여요 (전화번호면 눌러서 바로 전화)
    const contactEl = h('div', { class: 'place-box' });
    function drawContact() {
      if (!post.has_contact && !post.contact) { contactEl.classList.add('hidden'); return; }
      contactEl.classList.remove('hidden');
      const href = post.contact ? telHref(post.contact) : null;
      fill(contactEl, h('div', { class: 'place-card' }, h('div', { class: 'pc-label' }, '연락처'),
        post.contact
          ? (href ? h('a', { class: 'contact-val', href }, post.contact) : h('span', { class: 'contact-val' }, ...linkify(post.contact)))
          : h('button', { class: 'contact-login', onclick: () => go('/login') }, '🔒 로그인하면 연락처를 볼 수 있어요')));
    }
    drawContact();

    const placeEl = h('div', { class: 'place-box' });
    function drawPlace() {
      if (!post.place_name) { placeEl.classList.add('hidden'); return; }
      placeEl.classList.remove('hidden');
      fill(placeEl, h('div', { class: 'place-card' }, h('div', { class: 'pc-label' }, '위치'),
        h('button', { class: 'place-row', onclick: () => {
          openSheet(mapLinks(post.place_name), { title: '지도로 보기' });
        } }, h('span', { class: 'pn' }, '📍 ', post.place_name), h('span', { class: 'go' }, '지도 보기 ›'))));
    }
    drawPlace();
    // 수정 아이콘: 사진 아래 "상세 설명" 제목 옆 (내 글일 때만)
    bodyWrap = h('div', null,
      h('div', { class: 'd-h row between' }, h('span', null, '상세 설명'),
        post.is_mine ? h('button', { class: 'edit-fab', 'aria-label': '글 수정', onclick: editContent }, icon('edit', 16), '수정') : ''),
      contentEl);
    drawContent();

    // 끌어올리기: 올린 지(또는 마지막 올림) 24시간이 지나면 목록 맨 위로. 노출 기간은 설정(기본 10일)
    const bumpHours = state.settings.bump_hours || 24;
    const expireDays = state.settings.post_expire_days || 10;
    const ownerBox = h('div', { class: 'owner-box' });
    function drawOwner() {
      if (!post.is_mine) { ownerBox.classList.add('hidden'); return; }
      const wait = new Date(post.bumped_at || post.created_at).getTime() + bumpHours * 3600e3 - Date.now();
      const bump = h('button', { class: 'btn bump block', disabled: wait > 0 }, wait > 0 ? `⏳ ${Math.ceil(wait / 3600e3)}시간 뒤에 끌어올릴 수 있어요` : `⬆ 끌어올리기 (${state.settings.bump_cost ?? 150}P)`);
      bump.addEventListener('click', async () => {
        bump.disabled = true;
        try { await api.bumpPost(post.id); refreshPoints().catch(() => {}); post.bumped_at = new Date().toISOString(); toast('목록 맨 위로 올렸어요! ⬆'); drawOwner(); } catch (e) { toast(friendlyError(e)); drawOwner(); }
      });
      fill(ownerBox,
        h('div', { class: 'row gap' },
          h('button', { class: 'btn primary', onclick: editContent }, '수정'),
          h('button', { class: 'btn outline-danger', onclick: async () => {
            if (!(await confirmDialog('이 글을 삭제할까요? 되돌릴 수 없어요.', { okText: '삭제', danger: true }))) return;
            try { await api.deletePost(post.id); await removePostImages(post.image_paths || []); toast('삭제했어요'); back(); } catch (e) { toast(friendlyError(e)); }
          } }, '삭제')),
        bump,
        h('p', { class: 'hint' }, `${bumpHours}시간에 1번, ${state.settings.bump_cost ?? 150}P로 목록 맨 위에 다시 올려요. 노출 기간은 ${expireDays}일이에요.`));
    }
    drawOwner();

    fill(root,
      backRow(),
      add(sheetEl,
        strip,
        h('div', { class: 'd-info' },   // PC: 오른쪽 칸 (사진은 왼쪽 칸)
        tagRow,
        titleEl,
        h('div', { class: 'd-author' },
          metaEl,
          h('button', { class: `author-chip ${wide ? 'big' : ''}`, 'aria-label': `${post.nickname} 프로필 보기`, onclick: () => showProfile(post.author_id) },
            avatarFull(post.avatar, wide ? 88 : 48, avBg(post.author_id)), h('b', null, post.nickname))),   // 웹(넓은 화면)은 글쓴이 아바타를 크게
        h('div', { class: 'post-actions' },
          h('span', { class: 'like-wrap' }, likeBtn),
          h('span', { class: 'stat-mini' }, icon('comment', 17), `댓글 ${fmtNum(post.comment_count)}`),
          viewEl,
          h('button', { class: 'share-btn', 'aria-label': '공유', onclick: async () => { const tt = splitPost(post.content).title; const shared = await shareLink({ title: tt || '참말로유', text: `[참말로유] ${tt || '새 광고'}`, url: `${state.config.APP_URL || location.origin}/#/post/${post.id}` });
            if (shared && state.profile && post.author_id !== state.profile.id) api.notifyShare(post.id).catch(() => {});   // 글쓴이에게 공유 알림 (실패해도 무시)
          } }, icon('share', 18), '공유')),
        bodyWrap,
        rewardBox,   // 글 아래: "이 글의 열람 포인트를 받았어요" 여부
        contactEl,
        placeEl,
        actionBox,
        ownerBox)),
      h('div', { class: 'detail-sheet comments-card' },
        h('div', { class: 'd-h' }, `댓글 ${fmtNum(post.comment_count)}`),
        input, h('div', { class: 'row between', style: { margin: '4px 0 10px' } }, cmtCount, sendBtn),
        commentsBox));

    loadComments();
  })();

  return { el: root, cleanup: () => { cleanups.forEach((f) => f()); } };
}
