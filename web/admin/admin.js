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
    h('h3', { style: { margin: '16px 0 8px' } }, '신고 목록'), list));
  draw();
}
load().catch(() => lock('불러오지 못했어요.'));
