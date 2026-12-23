// 관리자 페이지 (잠금): 구글 로그인 + 서버가 "관리자 계정"으로 확인해 준 사람만 내용을 볼 수 있어요.
// 이 파일에는 비밀번호·키가 없어요. 관리자 판단은 100% 서버(DB 함수 is_admin)가 합니다.
import { h, toast, timeAgo, confirmDialog } from '../js/lib/dom.js';
import { initSupabase, sb } from '../js/lib/supabase.js';
import { state } from '../js/state.js';
import { avatarCanvas } from '../js/components/avatarCanvas.js';
import * as api from '../js/services/api.js';
import { ico, mascot } from './adminIcons.js';

const app = document.getElementById('app');
const REASON = { spam: '스팸', illegal: '불법', abuse: '욕설/비방', fraud: '사기', other: '기타' };

function lock(msg, withBack = true) {
  app.replaceChildren(h('div', { class: 'adm-lock' },
    h('h2', null, '🔒 관리자 전용'), h('p', { class: 'muted', style: { margin: '10px 0' } }, msg),
    withBack ? h('a', { class: 'btn ghost', href: '../' }, '앱으로 돌아가기') : ''));
}

async function load() {
  let CONFIG;
  try { ({ CONFIG } = await import('../js/config.js')); } catch { return lock('설정 파일(config.js)이 없어요.'); }
  state.config = CONFIG;
  await initSupabase(CONFIG);
  const { data } = await sb().auth.getSession();
  if (!data.session) return lock('먼저 앱에서 관리자 계정으로 로그인해 주세요.');

  let stats;
  try { stats = await api.adminStats(); } catch { return lock('이 계정은 관리자 권한이 없어요.'); }   // 서버가 거부하면 아무것도 보여주지 않음

  const list = h('div');
  const reportsPane = h('div', { class: 'hidden' }, h('h3', { style: { margin: '4px 4px 8px', color: '#16345c' } }, '신고 목록'), list);
  const usersPane = h('div');
  const userList = h('div');
  const q = h('input', { placeholder: '닉네임 · 실명 · 이메일로 검색', maxlength: 40, 'aria-label': '회원 검색' });
  const SORTS = [['seen', '최근 방문순'], ['joined', '가입 최신순'], ['joined_old', '가입 오래된순'], ['post', '최신 글 쓴순'], ['posts', '글 많은 순'], ['likes', '좋아요 많이 누른 순'], ['refs', '추천 많이 한 순'], ['points', '포인트 많은 순']];
  const sortSel = h('select', { 'aria-label': '정렬' }, SORTS.map(([v, l]) => h('option', { value: v }, l)));
  const countEl = h('span');
  const liveEl = h('span', { class: 'adm-livecount' });
  const moreBtn = h('button', { class: 'adm-more hidden', onclick: () => drawUsers(true) }, '더 보기');
  const tabBtn = (label, on, fn, icon) => h('button', { class: on ? 'on' : '', onclick: fn }, ico(icon), label);
  const tabsEl = h('div', { class: 'adm-tabs' });
  // 댓글 탭: 모든 글의 모든 댓글을 최신순으로 (처음 눌렀을 때 한 번만 불러와요 → 서버 요청 절약)
  const commentsPane = h('div', { class: 'hidden' });
  const commentList = h('div');
  const cq = h('input', { placeholder: '댓글 · 닉네임 · 글 내용으로 검색', maxlength: 40, 'aria-label': '댓글 검색' });
  const commentCount = h('span');
  const commentMore = h('button', { class: 'adm-more hidden', onclick: () => drawComments(true) }, '더 보기');
  let commentsLoaded = false;
  function showTab(t) {   // 회원관리 · 댓글 · 신고
    reportsPane.classList.toggle('hidden', t !== 'reports');
    usersPane.classList.toggle('hidden', t !== 'users');
    commentsPane.classList.toggle('hidden', t !== 'comments');
    tabsEl.replaceChildren(tabBtn('회원관리', t === 'users', () => showTab('users'), 'users'), tabBtn('댓글', t === 'comments', () => showTab('comments'), 'chat'), tabBtn(`신고${stats.open_reports ? ` (${stats.open_reports})` : ''}`, t === 'reports', () => showTab('reports'), 'warn'));
    if (t === 'comments' && !commentsLoaded) { commentsLoaded = true; drawComments(); }
  }
  showTab('users');
  const num = (v) => Number(v || 0).toLocaleString('ko-KR');
  const KST_FMT = new Intl.DateTimeFormat('ko-KR', { timeZone: 'Asia/Seoul', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hour12: false });
  const parts = (v) => Object.fromEntries(KST_FMT.formatToParts(new Date(v)).map((x) => [x.type, x.value]));
  const ymd = (v) => { if (!v) return ''; const p = parts(v); return `${p.year}-${p.month}-${p.day}`; };            // 2026-11-02 (한국 시간)
  const when = (v) => { if (!v) return ''; const p = parts(v); return `${p.year}-${p.month}-${p.day} ${p.hour === '24' ? '00' : p.hour}:${p.minute}`; };   // 2026-11-02 10:30
  const TYPE = { personal: '개인', business: '사업자', company: '기업' };
  const stat = (icon, label, value, sub) => h('div', { class: `adm-stat s-${icon}` }, ico(icon === 'coin' ? 'coinbig' : icon), h('div', null, h('small', null, label), h('b', null, value), sub ? h('em', null, sub) : ''));
  // 실제 아바타를 머리부터 신발까지 전체 그림으로 보여줘요 (그림은 아바타 팩이 그려요)
  const faceOf = (av, w = 96) => {
    const box = h('span', { class: 'face' });
    const AS = window.AvatarSystem;
    if (AS) { const c = avatarCanvas(AS.render(av || {}, w), w, w * 1.35); Object.assign(c.style, { width: '100%', height: '100%', objectFit: 'contain' }); box.append(c); }   // 팩이 값을 검사(clean)해서 만든 그림이라 안전해요
    return box;
  };
  const LIVE_MS = 24 * 3600 * 1000;   // 최근 24시간 안에 접속(앱을 연) 기록이 있으면 "활동중" (앱을 열 때 이미 기록돼서 서버 비용 추가 0)
  const cardOf = (u) => {
        const amt = h('input', { type: 'number', inputmode: 'numeric', placeholder: '포인트 (빼려면 -100)', 'aria-label': '지급 포인트' });
        const pts = h('b', null, `${num(u.points)}P`);
        const live = u.last_seen_at && Date.now() - new Date(u.last_seen_at).getTime() < LIVE_MS;
        return h('div', { class: 'adm-card' },
          h('div', { class: 'adm-av' }, faceOf(u.avatar), u.is_admin ? h('span', { class: 'crown' }, ico('crown')) : ''),
          h('div', { class: 'adm-main' },
            h('div', { class: 'adm-head' },
              h('b', { class: 'adm-nick' }, u.nickname || '(닉네임 없음)'),
              h('span', { class: 'adm-real' }, u.is_admin ? ico('crown') : '', u.real_name ? `실명 ${u.real_name}` : '실명 없음'),
              h('span', { class: 'adm-tag' }, TYPE[u.member_type] || u.member_type || ''),
              h('span', { class: `adm-live${live ? '' : ' off'}` }, live ? '활동중' : (u.last_seen_at ? '휴면' : '미방문'))),
            h('div', { class: 'adm-mail' }, ico('mail'), u.email || ''),
            h('div', { class: 'adm-stats' },
              stat('cal', '가입일', ymd(u.created_at)),
              stat('clock', '최종 방문', u.last_seen_at ? (u.seen_estimated ? ymd(u.last_seen_at) : when(u.last_seen_at)) : '기록 없음', u.last_seen_at ? (u.seen_estimated ? '활동 기록으로 추정' : timeAgo(u.last_seen_at)) : ''),
              stat('doc', '최근 글', u.last_post_at ? ymd(u.last_post_at) : '없음', u.last_post_at ? timeAgo(u.last_post_at) : ''),
              stat('chat', '글 / 댓글', `${num(u.post_count)} / ${num(u.comment_count)}`),
              stat('heart', '좋아요 누른 수', `${num(u.like_count)}개`),
              stat('gift', '회원 추천', `${num(u.referral_count)}명`),
              stat('check', '연속 출석', `${num(u.login_streak)}일`, u.last_login_bonus ? `마지막 ${u.last_login_bonus}` : ''),
              stat('warn', '신고 받음', `${num(u.reported_count)}건`),
              h('div', { class: 'adm-stat s-coin' }, ico('coinbig'), h('div', null, h('small', null, '보유 포인트'), pts))),
            h('div', { class: 'adm-grant' }, amt,
              h('button', { onclick: async () => {
                const v = parseInt(amt.value, 10);
                if (!v) return toast('포인트를 입력해 주세요');
                if (!(await confirmDialog(`${u.nickname || '이 회원'}님에게 ${num(v)}P를 ${v > 0 ? '지급' : '회수'}할까요?`))) return;
                try { const now = await api.adminGrant(u.id, v); pts.textContent = `${num(now)}P`; amt.value = ''; toast('완료'); } catch { toast('실패했어요 (한도 ±1,000,000, 잔액 부족 확인)'); }
              } }, '지급', ico('go')))));
  };
  // 목록 맨 밑("더 보기" 자리)이 화면에 보이면 다음 묶음을 자동으로 불러와요. 버튼은 그대로 남겨 둬요(자동이 안 되는 기기용)
  function autoMore(btn, loadMore) {
    if (!('IntersectionObserver' in window)) return;
    let busy = false;
    const io = new IntersectionObserver(async (entries) => {
      if (busy || btn.classList.contains('hidden') || !entries.some((e) => e.isIntersecting)) return;
      busy = true;
      try { await loadMore(); } finally { busy = false; io.unobserve(btn); io.observe(btn); }   // 아직 맨 밑이 보이면 한 번 더
    }, { rootMargin: '300px' });
    io.observe(btn);
  }
  let offset = 0;
  let usersBusy = false;
  async function drawUsers(more = false) {
    if (more && usersBusy) return;   // 불러오는 중에 같은 요청이 또 나가지 않게
    usersBusy = true;
    if (!more) { offset = 0; userList.replaceChildren(h('p', { class: 'adm-note' }, '불러오는 중…')); }
    try {
      const rows = await api.adminMembers(q.value.trim(), sortSel.value, offset);
      const noAvatarCol = rows.length > 0 && !('avatar' in rows[0]);   // SQL 을 아직 안 돌렸을 때 알려줘요
      const cards = rows.map(cardOf);
      if (!more) userList.replaceChildren(...(noAvatarCol ? [h('p', { class: 'adm-note' }, '아바타를 보려면 Supabase 에서 035 SQL 을 실행해 주세요. (033 → 034 → 035 순서)')] : []));
      userList.querySelectorAll('p.adm-note').forEach((n) => n.remove());
      if (!cards.length && !more) userList.append(h('p', { class: 'adm-note' }, '회원이 없어요.'));
      userList.append(...cards);
      offset += rows.length;
      const total = rows[0]?.total_count ?? (more ? Number(countEl.dataset.total || 0) : 0);
      countEl.dataset.total = String(total);
      countEl.replaceChildren('총 ', h('em', null, num(total)), '명 중 ', h('em', null, num(Math.min(offset, total))), '명 표시');
      moreBtn.classList.toggle('hidden', offset >= total);
      updateLive();
    } catch { moreBtn.classList.add('hidden'); userList.replaceChildren(h('p', { class: 'adm-note' }, '불러오지 못했어요. (033 SQL 을 Supabase 에서 실행했는지 확인해 주세요)')); }
    finally { usersBusy = false; }
  }
  function updateLive() {   // 지금 화면에 보이는 회원 중 최근 24시간 안에 접속한 사람 수
    const n = userList.querySelectorAll('.adm-live:not(.off)').length;
    liveEl.textContent = ` · 🟢 최근 24시간 접속 ${num(n)}명`;
  }
  // ----- 댓글 탭 -----
  let cOffset = 0;
  let commentsBusy = false;
  const commentCard = (c) => {
    const row = h('div', { class: 'adm-cm' },
      h('div', { class: 'cm-top' },
        h('b', { class: 'cm-nick' }, c.nickname || '(탈퇴/알 수 없음)'),
        h('span', { class: 'cm-when' }, `${when(c.created_at)} · ${timeAgo(c.created_at)}`),
        c.post_status !== 'active' ? h('span', { class: 'cm-hidden' }, '숨김 글') : ''),
      h('p', { class: 'cm-text' }, c.content),
      h('div', { class: 'cm-post' }, ico('doc'), h('span', null, c.post_preview || '(글 내용 없음)')),
      h('div', { class: 'cm-act' },
        h('a', { class: 'cm-btn', href: `/#/post/${c.post_id}`, target: '_blank', rel: 'noopener' }, '글 보기'),
        h('button', { class: 'cm-btn danger', onclick: async () => {
          if (!(await confirmDialog('이 댓글을 삭제할까요? 되돌릴 수 없어요.', { okText: '삭제', danger: true }))) return;
          try { await api.deleteComment(c.id); row.remove(); toast('삭제했어요'); } catch { toast('삭제하지 못했어요'); }
        } }, '삭제')));
    return row;
  };
  async function drawComments(more = false) {
    if (more && commentsBusy) return;
    commentsBusy = true;
    if (!more) { cOffset = 0; commentList.replaceChildren(h('p', { class: 'adm-note' }, '불러오는 중…')); }
    try {
      const rows = await api.adminComments(cq.value.trim(), cOffset);
      if (!more) commentList.replaceChildren();
      if (!rows.length && !more) commentList.append(h('p', { class: 'adm-note' }, '댓글이 없어요.'));
      commentList.append(...rows.map(commentCard));
      cOffset += rows.length;
      const total = rows[0]?.total_count ?? (more ? Number(commentCount.dataset.total || 0) : 0);
      commentCount.dataset.total = String(total);
      commentCount.replaceChildren('총 ', h('em', null, num(total)), '개 중 ', h('em', null, num(Math.min(cOffset, total))), '개 표시');
      commentMore.classList.toggle('hidden', cOffset >= total);
    } catch { commentMore.classList.add('hidden'); commentList.replaceChildren(h('p', { class: 'adm-note' }, '불러오지 못했어요. (043 SQL 을 Supabase 에서 실행했는지 확인해 주세요)')); }
    finally { commentsBusy = false; }
  }
  cq.addEventListener('input', (() => { let t; return () => { clearTimeout(t); t = setTimeout(() => drawComments(), 400); }; })());
  commentsPane.append(h('div', { class: 'adm-tools' }, h('label', { class: 'adm-search' }, ico('search'), cq)), h('div', { class: 'adm-count' }, ico('chat'), commentCount), commentList, h('div', { style: { height: '8px' } }), commentMore);
  q.addEventListener('input', (() => { let t; return () => { clearTimeout(t); t = setTimeout(() => drawUsers(), 400); }; })());
  sortSel.addEventListener('change', () => drawUsers());
  usersPane.append(h('div', { class: 'adm-tools' }, h('label', { class: 'adm-search' }, ico('search'), q), h('label', { class: 'adm-sortbox' }, ico('filter'), sortSel, ico('chev'))), h('div', { class: 'adm-count' }, ico('users'), countEl, liveEl), userList, h('div', { style: { height: '8px' } }), moreBtn);
  const draw = async () => {
    const rows = await api.adminReports();
    list.replaceChildren(...(rows.length ? rows.map((r) => h('div', { class: 'adm-rep', style: { opacity: r.handled ? 0.6 : 1 } },
      h('div', { class: 'row between' }, h('b', null, `${REASON[r.reason] || r.reason} 신고`), h('span', { class: 'muted small' }, timeAgo(r.created_at))),
      h('p', { style: { margin: '8px 0', whiteSpace: 'pre-line' } }, r.post_preview),
      h('p', { class: 'muted small' }, `작성자 ${r.post_author} · 신고자 ${r.reporter} · 글 상태: ${r.post_status}${r.detail ? ` · ${r.detail}` : ''}`),
      h('div', { class: 'row gap', style: { marginTop: '8px' } },
        r.post_status === 'active'
          ? h('button', { class: 'btn small danger', onclick: () => act(() => api.adminSetStatus(r.post_id, 'hidden'), '글을 숨길까요?') }, '글 숨기기')
          : h('button', { class: 'btn small', onclick: () => act(() => api.adminSetStatus(r.post_id, 'active'), '글을 복구할까요?') }, '글 복구'),
        !r.handled ? h('button', { class: 'btn small ghost', onclick: () => act(() => api.adminHandled(r.report_id)) }, '처리 완료') : '')))
      : [h('p', { class: 'muted' }, '신고가 없어요 🎉')]));
  };
  async function act(fn, ask) {
    if (ask && !(await confirmDialog(ask))) return;
    try { await fn(); toast('완료'); draw(); } catch { toast('실패했어요'); }
  }

  let myAv = mascot();   // 내 아바타를 못 불러오면 기본 마스코트 그림을 보여줘요
  try {
    const { data: me } = await sb().rpc('get_my_profile');
    const mine = Array.isArray(me) ? me[0] : me;
    if (mine && window.AvatarSystem) { myAv = h('span', { class: 'adm-me' }); const c = avatarCanvas(window.AvatarSystem.render(mine.avatar || {}, 96), 96, 96 * 1.35); Object.assign(c.style, { width: '100%', height: '100%', objectFit: 'contain' }); myAv.append(c); }
  } catch { /* 기본 마스코트 */ }
  app.replaceChildren(
    h('div', { class: 'adm-hero' }, myAv,
      h('div', { class: 'adm-title' }, h('h1', null, '참말로유'), h('span', { class: 'pill' }, ico('crown'), '관리자 페이지')),
      h('a', { class: 'adm-back', href: '../' }, ico('home'), '앱으로')),
    h('div', { class: 'adm-kpis' },
      ...[['users', 'k1', '회원 수', stats.users], ['mega', 'k2', '광고 수', stats.posts], ['eyeoff', 'k3', '숨김 글', stats.hidden_posts], ['warn', 'k4', '미처리 신고', stats.open_reports]]
        .map(([ic, k, label, v]) => h('div', { class: `adm-kpi ${k}` }, ico(ic), h('div', null, h('small', null, label), h('b', null, num(v)))))),
    tabsEl, reportsPane, usersPane, commentsPane);
  draw();
  drawUsers();
  autoMore(moreBtn, () => drawUsers(true));
  autoMore(commentMore, () => drawComments(true));
}
load().catch(() => lock('불러오지 못했어요.'));