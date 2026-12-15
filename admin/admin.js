// 관리자 페이지 (잠금): 구글 로그인 + 서버가 "관리자 계정"으로 확인해 준 사람만 내용을 볼 수 있어요.
// 이 파일에는 비밀번호·키가 없어요. 관리자 판단은 100% 서버(DB 함수 is_admin)가 합니다.
import { h, toast, timeAgo, confirmDialog } from '../js/lib/dom.js';
import { initSupabase, sb } from '../js/lib/supabase.js';
import { state } from '../js/state.js';
import * as api from '../js/services/api.js';
import { loadPrices, setItemPrice } from '../js/services/avatarApi.js';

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
  const reportsPane = h('div', null, h('h3', { style: { margin: '4px 0 8px' } }, '신고 목록'), list);
  const usersPane = h('div', { class: 'hidden' });
  const avatarPane = h('div', { class: 'hidden' });
  const userList = h('div');
  const q = h('input', { class: 'input', placeholder: '닉네임 또는 이메일로 검색', maxlength: 40, 'aria-label': '회원 검색' });
  const tabBtn = (label, on, fn) => h('button', { class: on ? 'on' : '', onclick: fn }, label);
  const tabsEl = h('div', { class: 'adm-tabs' });
  function showTab(t) {
    reportsPane.classList.toggle('hidden', t !== 'reports');
    usersPane.classList.toggle('hidden', t !== 'users');
    avatarPane.classList.toggle('hidden', t !== 'avatar');
    if (t === 'avatar') drawAvatarPrices();
    tabsEl.replaceChildren(tabBtn('신고', t === 'reports', () => showTab('reports')), tabBtn('회원관리', t === 'users', () => showTab('users')), tabBtn('아바타 가격', t === 'avatar', () => showTab('avatar')));
  }
  showTab('reports');
  const num = (v) => Number(v).toLocaleString('ko-KR');
  async function drawUsers() {
    try {
      const rows = await api.adminUsers(q.value.trim());
      userList.replaceChildren(...(rows.length ? rows.map((u) => {
        const amt = h('input', { class: 'input', type: 'number', inputmode: 'numeric', placeholder: '포인트 (빼려면 -100)', style: { width: '170px' }, 'aria-label': '지급 포인트' });
        const pts = h('b', null, `${num(u.points)}P`);
        return h('div', { class: 'card pad', style: { marginBottom: '8px' } },
          h('div', { class: 'adm-user' },
            h('div', { class: 'grow' }, h('b', null, u.nickname || '(닉네임 없음)'), u.is_admin ? ' 👑' : '', h('div', { class: 'muted small' }, u.email || ''), h('div', { class: 'muted small' }, '보유 ', pts)),
            amt,
            h('button', { class: 'btn small primary', onclick: async () => {
              const v = parseInt(amt.value, 10);
              if (!v) return toast('포인트를 입력해 주세요');
              if (!(await confirmDialog(`${u.nickname || '이 회원'}님에게 ${num(v)}P를 ${v > 0 ? '지급' : '회수'}할까요?`))) return;
              try { const now = await api.adminGrant(u.id, v); pts.textContent = `${num(now)}P`; amt.value = ''; toast('완료'); } catch { toast('실패했어요 (한도 ±1,000,000, 잔액 부족 확인)'); }
            } }, '지급')));
      }) : [h('p', { class: 'muted' }, '회원이 없어요.')]));
    } catch { userList.replaceChildren(h('p', { class: 'muted' }, '불러오지 못했어요.')); }
  }
  q.addEventListener('input', (() => { let t; return () => { clearTimeout(t); t = setTimeout(drawUsers, 400); }; })());
  usersPane.append(h('h3', { style: { margin: '4px 0 8px' } }, '회원 포인트 지급'), q, h('div', { style: { height: '10px' } }), userList);
  // ----- 아바타 아이템 가격 (바꾸면 서버가 관리자인지 확인한 뒤 저장해요) -----
  const SLOT_NAME = { hair: '머리', eyes: '눈', mouth: '입', top: '상의', bottom: '하의', shoes: '신발', head: '모자', face: '안경', neck: '목', hand: '손', back: '등' };
  async function drawAvatarPrices() {
    const AS = window.AvatarSystem;
    try { await loadPrices(); } catch { avatarPane.replaceChildren(h('p', { class: 'muted' }, '가격표를 불러오지 못했어요.')); return; }
    const rows = AS.SLOTS.flatMap((slot) => {
      const items = AS.CATALOG.filter((i) => i.slot === slot);
      return [h('h4', { style: { margin: '14px 0 6px' } }, SLOT_NAME[slot] || slot), ...items.map((it) => {
        const inp = h('input', { class: 'input', type: 'number', inputmode: 'numeric', min: 0, max: 100000, value: it.price, style: { width: '110px' }, 'aria-label': `${it.name} 가격` });
        const save = async (v) => {
          if (!Number.isInteger(v) || v < 0 || v > 100000) return toast('0~100000 사이 숫자로 입력해 주세요');
          try { await setItemPrice(it.id, v); it.price = v; inp.value = v; toast(`${it.name} → ${v}P`); } catch { toast('실패했어요 (관리자만 가능)'); }
        };
        return h('div', { class: 'card pad', style: { marginBottom: '6px' } }, h('div', { class: 'adm-user' },
          h('div', { class: 'grow' }, h('b', null, it.name), h('div', { class: 'muted small' }, it.id)),
          inp, h('span', null, 'P'),
          h('button', { class: 'btn small ghost', onclick: () => save(0) }, '무료'),
          h('button', { class: 'btn small primary', onclick: () => save(parseInt(inp.value, 10)) }, '저장')));
      })];
    });
    avatarPane.replaceChildren(h('h3', { style: { margin: '4px 0 4px' } }, '아바타 아이템 가격'), h('p', { class: 'muted small' }, '무료(0P)로 바꾸면 모두가 바로 쓸 수 있어요. 이미 산 사람은 그대로 유지돼요.'), ...rows);
  }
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

  app.replaceChildren(h('div', { style: { maxWidth: '720px', margin: '0 auto' } },
    h('div', { class: 'row between' }, h('h2', null, '관리자'), h('a', { href: './' }, '앱으로')),
    h('div', { class: 'row gap', style: { margin: '12px 0', flexWrap: 'wrap' } },
      ...[['회원', stats.users], ['공개 글', stats.posts], ['숨김 글', stats.hidden_posts], ['미처리 신고', stats.open_reports]]
        .map(([k, v]) => h('div', { class: 'card pad', style: { flex: '1', minWidth: '110px', textAlign: 'center' } }, h('div', { class: 'muted small' }, k), h('b', { style: { fontSize: '22px' } }, v)))),
    tabsEl, reportsPane, usersPane, avatarPane));
  draw();
  drawUsers();
}
load().catch(() => lock('불러오지 못했어요.'));
