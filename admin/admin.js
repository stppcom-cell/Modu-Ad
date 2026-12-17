// 관리자 페이지 (잠금): 구글 로그인 + 서버가 "관리자 계정"으로 확인해 준 사람만 내용을 볼 수 있어요.
// 이 파일에는 비밀번호·키가 없어요. 관리자 판단은 100% 서버(DB 함수 is_admin)가 합니다.
import { h, toast, timeAgo, confirmDialog } from '../js/lib/dom.js';
import { initSupabase, sb } from '../js/lib/supabase.js';
import { state } from '../js/state.js';
import * as api from '../js/services/api.js';

const app = document.getElementById('app');
const REASON = { spam: '스팸', illegal: '불법', abuse: '욕설/비방', fraud: '사기', other: '기타' };

function lock(msg, withBack = true) {
  app.replaceChildren(h('div', { class: 'card pad', style: { maxWidth: '420px', margin: '60px auto', textAlign: 'center' } },
    h('h2', null, '🔒 관리자 전용'), h('p', { class: 'muted', style: { margin: '10px 0' } }, msg),
    withBack ? h('a', { class: 'btn ghost', href: './' }, '앱으로 돌아가기') : ''));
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
  const reportsPane = h('div', { class: 'hidden' }, h('h3', { style: { margin: '4px 0 8px' } }, '신고 목록'), list);
  const usersPane = h('div');
  const userList = h('div');
  const q = h('input', { class: 'input', placeholder: '닉네임 · 실명 · 이메일로 검색', maxlength: 40, 'aria-label': '회원 검색' });
  const SORTS = [['seen', '최근 방문순'], ['joined', '가입 최신순'], ['joined_old', '가입 오래된순'], ['post', '최신 글 쓴순'], ['posts', '글 많은 순'], ['likes', '좋아요 많이 누른 순'], ['points', '포인트 많은 순']];
  const sortSel = h('select', { class: 'input adm-sort', 'aria-label': '정렬' }, SORTS.map(([v, l]) => h('option', { value: v }, l)));
  const countEl = h('span', { class: 'muted small' });
  const moreBtn = h('button', { class: 'btn ghost block hidden', onclick: () => drawUsers(true) }, '더 보기');
  const tabBtn = (label, on, fn) => h('button', { class: on ? 'on' : '', onclick: fn }, label);
  const tabsEl = h('div', { class: 'adm-tabs' });
  function showTab(t) {   // 회원관리(왼쪽) · 신고(오른쪽)
    reportsPane.classList.toggle('hidden', t !== 'reports');
    usersPane.classList.toggle('hidden', t !== 'users');
    tabsEl.replaceChildren(tabBtn('회원관리', t === 'users', () => showTab('users')), tabBtn(`신고${stats.open_reports ? ` (${stats.open_reports})` : ''}`, t === 'reports', () => showTab('reports')));
  }
  showTab('users');
  const num = (v) => Number(v || 0).toLocaleString('ko-KR');
  const KST_FMT = new Intl.DateTimeFormat('ko-KR', { timeZone: 'Asia/Seoul', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hour12: false });
  const parts = (v) => Object.fromEntries(KST_FMT.formatToParts(new Date(v)).map((x) => [x.type, x.value]));
  const ymd = (v) => { if (!v) return ''; const p = parts(v); return `${p.year}-${p.month}-${p.day}`; };            // 2026-11-02 (한국 시간)
  const when = (v) => { if (!v) return ''; const p = parts(v); return `${p.year}-${p.month}-${p.day} ${p.hour === '24' ? '00' : p.hour}:${p.minute}`; };   // 2026-11-02 10:30
  const TYPE = { personal: '개인', business: '사업자', company: '기업' };
  const stat = (label, value, sub) => h('div', { class: 'adm-stat' }, h('small', null, label), h('b', null, value), sub ? h('em', null, sub) : '');
  let offset = 0;
  async function drawUsers(more = false) {
    if (!more) { offset = 0; userList.replaceChildren(h('p', { class: 'muted' }, '불러오는 중…')); }
    try {
      const rows = await api.adminMembers(q.value.trim(), sortSel.value, offset);
      const cards = rows.map((u) => {
        const amt = h('input', { class: 'input', type: 'number', inputmode: 'numeric', placeholder: '포인트 (빼려면 -100)', style: { width: '170px' }, 'aria-label': '지급 포인트' });
        const pts = h('b', null, `${num(u.points)}P`);
        return h('div', { class: 'card pad adm-member' },
          h('div', { class: 'adm-head' },
            h('b', { class: 'adm-nick' }, u.nickname || '(닉네임 없음)'), u.is_admin ? ' 👑' : '',
            h('span', { class: 'adm-real' }, u.real_name ? `실명 ${u.real_name}` : '실명 없음'),
            h('span', { class: 'adm-tag' }, TYPE[u.member_type] || u.member_type || '')),
          h('div', { class: 'muted small' }, u.email || ''),
          h('div', { class: 'adm-stats' },
            stat('가입', ymd(u.created_at)),
            stat('최종 방문', u.last_seen_at ? when(u.last_seen_at) : '기록 없음', u.last_seen_at ? timeAgo(u.last_seen_at) : ''),
            stat('최근 글', u.last_post_at ? ymd(u.last_post_at) : '없음', u.last_post_at ? timeAgo(u.last_post_at) : ''),
            stat('글 / 댓글', `${num(u.post_count)} / ${num(u.comment_count)}`),
            stat('좋아요 누른 수', `${num(u.like_count)}개`),
            stat('연속 출석', `${num(u.login_streak)}일`, u.last_login_bonus ? `마지막 ${u.last_login_bonus}` : ''),
            stat('신고 받음', `${num(u.reported_count)}건`),
            h('div', { class: 'adm-stat' }, h('small', null, '보유 포인트'), pts)),
          h('div', { class: 'adm-grant' }, amt,
            h('button', { class: 'btn small primary', onclick: async () => {
              const v = parseInt(amt.value, 10);
              if (!v) return toast('포인트를 입력해 주세요');
              if (!(await confirmDialog(`${u.nickname || '이 회원'}님에게 ${num(v)}P를 ${v > 0 ? '지급' : '회수'}할까요?`))) return;
              try { const now = await api.adminGrant(u.id, v); pts.textContent = `${num(now)}P`; amt.value = ''; toast('완료'); } catch { toast('실패했어요 (한도 ±1,000,000, 잔액 부족 확인)'); }
            } }, '지급')));
      });
      if (!more) userList.replaceChildren();
      userList.querySelectorAll('p.muted').forEach((n) => n.remove());
      if (!cards.length && !more) userList.append(h('p', { class: 'muted' }, '회원이 없어요.'));
      userList.append(...cards);
      offset += rows.length;
      const total = rows[0]?.total_count ?? (more ? Number(countEl.dataset.total || 0) : 0);
      countEl.dataset.total = String(total);
      countEl.textContent = `총 ${num(total)}명 중 ${num(Math.min(offset, total))}명 표시`;
      moreBtn.classList.toggle('hidden', offset >= total);
    } catch { userList.replaceChildren(h('p', { class: 'muted' }, '불러오지 못했어요. (031 SQL 을 Supabase 에서 실행했는지 확인해 주세요)')); }
  }
  q.addEventListener('input', (() => { let t; return () => { clearTimeout(t); t = setTimeout(() => drawUsers(), 400); }; })());
  sortSel.addEventListener('change', () => drawUsers());
  usersPane.append(h('div', { class: 'adm-tools' }, q, sortSel), h('div', { style: { margin: '8px 0' } }, countEl), userList, h('div', { style: { height: '8px' } }), moreBtn);
  const draw = async () => {
    const rows = await api.adminReports();
    list.replaceChildren(...(rows.length ? rows.map((r) => h('div', { class: 'card pad', style: { marginBottom: '10px', opacity: r.handled ? 0.6 : 1 } },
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

  app.replaceChildren(h('div', { style: { maxWidth: '900px', margin: '0 auto' } },
    h('div', { class: 'row between' }, h('h2', null, '관리자'), h('a', { href: './' }, '앱으로')),
    h('div', { class: 'row gap', style: { margin: '12px 0', flexWrap: 'wrap' } },
      ...[['회원', stats.users], ['공개 글', stats.posts], ['숨김 글', stats.hidden_posts], ['미처리 신고', stats.open_reports]]
        .map(([k, v]) => h('div', { class: 'card pad', style: { flex: '1', minWidth: '110px', textAlign: 'center' } }, h('div', { class: 'muted small' }, k), h('b', { style: { fontSize: '22px' } }, v)))),
    tabsEl, reportsPane, usersPane));
  draw();
  drawUsers();
}
load().catch(() => lock('불러오지 못했어요.'));
