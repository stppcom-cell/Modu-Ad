// 마이: 내 프로필, 프로필 수정, 내 글, 개인정보처리방침, 로그아웃, 회원 탈퇴
import { h, add, fill, icon, toast, openSheet, confirmDialog, fmtNum, timeAgo } from '../lib/dom.js';
import { state, MEMBER_TYPES, tabLabel } from '../state.js';
import { updateProfile, listMyPosts } from '../services/api.js';
import { loadMyProfile, signOut, deleteMyAccount } from '../services/auth.js';
import { tabbar } from '../components/tabbar.js';
import { avatarFull } from '../components/avatarView.js';
import { pickRegion } from '../components/regionPicker.js';
import { loadRegions, regionFull } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';

export async function render() {
  await loadRegions();
  const p = state.profile;
  const root = h('main', { class: 'page' });
  const myPosts = h('div');

  function editProfile() {
    const d = { nickname: p.nickname, memberType: p.member_type, region: p.region_code, interests: [...(p.interests || [])] };
    const body = h('div', { class: 'sheet-body' });
    const nick = h('input', { class: 'input', value: d.nickname, maxlength: 12 });
    const draw = () => {
      fill(body, 
        h('div', { class: 'field' }, h('label', null, '닉네임'), nick),
        h('div', { class: 'field' }, h('label', null, '회원 유형'),
          h('div', { class: 'chips wrap' }, MEMBER_TYPES.map((t) => h('button', { class: `chip outline ${d.memberType === t.id ? 'sel' : ''}`, onclick: () => { d.memberType = t.id; draw(); } }, t.label)))),
        h('div', { class: 'field' }, h('label', null, '내 지역'),
          h('button', { class: 'opt-row', style: { marginTop: 0 }, onclick: async () => { const r = await pickRegion({ value: d.region, minLevel: 2 }); if (r) { d.region = r; draw(); } } }, icon('pin', 18), regionFull(d.region))),
        h('div', { class: 'field' }, h('label', null, '관심분야'),
          h('div', { class: 'chips wrap' }, state.categories.map((c) => h('button', { class: `chip outline ${d.interests.includes(c.id) ? 'sel' : ''}`, onclick: () => {
            d.interests = d.interests.includes(c.id) ? d.interests.filter((x) => x !== c.id) : d.interests.length < 8 ? [...d.interests, c.id] : d.interests;
            draw();
          } }, `#${c.name}`)))),
        h('button', { class: 'btn primary block', onclick: async () => {
          // 바뀐 칸만 서버로 보냄 (전체 재저장 X)
          const patch = {};
          const n = nick.value.trim();
          if (n !== p.nickname) patch.nickname = n;
          if (d.memberType !== p.member_type) patch.memberType = d.memberType;
          if (d.region !== p.region_code) patch.region = d.region;
          if (JSON.stringify(d.interests) !== JSON.stringify(p.interests)) patch.interests = d.interests;
          if (!Object.keys(patch).length) { ctl.close(); return; }
          try { await updateProfile(patch); await loadMyProfile(); state.homeFilter = null; ctl.close(); toast('저장했어요'); go('/me', { replace: true }); } catch (e) { toast(friendlyError(e)); }
        } }, '저장'));
    };
    const ctl = openSheet(body, { title: '프로필 수정' });
    draw();
  }

  async function withdraw() {
    const ok = await confirmDialog('정말 탈퇴할까요?\n\n내 회원 정보, 작성한 글·댓글·사진, 포인트가 모두 삭제되고 구글 로그인 연동도 해제돼요. 되돌릴 수 없어요.', { okText: '탈퇴하기', danger: true });
    if (!ok) return;
    try { await deleteMyAccount(); toast('탈퇴가 완료되었어요. 이용해 주셔서 감사합니다.'); go('/login', { replace: true }); } catch (e) { toast(friendlyError(e)); }
  }

  add(root, 
    h('div', { class: 'me-head' },
      h('div', { class: 'av-stage', style: { borderRadius: '24px', margin: '0 auto 10px', maxWidth: '240px' } }, avatarFull(p.avatar, 120)),
      h('h2', null, p.nickname), h('p', { class: 'muted small' }, `${tabLabel(p.member_type)} · ${regionFull(p.region_code)}`),
      h('div', { style: { marginTop: '8px' } }, h('span', { class: 'badge' }, `${fmtNum(p.points)} P`))),
    h('div', { class: 'menu card' },
      h('button', { onclick: editProfile }, '프로필 수정', icon('chevronRight', 18)),
      h('button', { onclick: () => go('/avatar') }, '아바타 꾸미기', icon('chevronRight', 18)),
      h('button', { onclick: () => go('/rewards') }, '포인트 / 친구 추천', icon('chevronRight', 18)),
      p.is_admin ? h('a', { href: 'admin/index.html' }, '관리자 페이지', icon('chevronRight', 18)) : ''),
    h('h3', { style: { margin: '18px 16px 4px' } }, '내가 올린 글'), myPosts,
    h('div', { class: 'menu card' },
      h('a', { href: 'privacy.html', target: '_blank', rel: 'noopener' }, '개인정보처리방침', icon('chevronRight', 18)),
      h('a', { href: 'terms.html', target: '_blank', rel: 'noopener' }, '이용약관', icon('chevronRight', 18)),
      h('a', { href: 'delete-account.html', target: '_blank', rel: 'noopener' }, '계정 삭제 안내', icon('chevronRight', 18)),
      h('button', { onclick: async () => { await signOut(); go('/login', { replace: true }); } }, '로그아웃'),
      h('button', { class: 'danger-text', onclick: withdraw }, '회원 탈퇴')),
    h('p', { class: 'hint center', style: { padding: '8px' } }, '모두의 광고'),
    tabbar('me'));

  listMyPosts().then((rows) => {
    fill(myPosts, ...(rows.length ? rows.map((r) => h('div', { class: 'my-post', onclick: () => go(`/post/${r.id}`) },
      h('div', { class: 'grow' }, h('div', null, r.content.slice(0, 60)),
        h('div', { class: 'muted small' }, `${timeAgo(r.created_at)} · 조회 ${r.view_count} · 좋아요 ${r.like_count} · 댓글 ${r.comment_count}${r.status === 'hidden' ? ' · 숨김 처리됨' : ''}`))))
      : [h('p', { class: 'muted small', style: { padding: '8px 16px' } }, '아직 올린 글이 없어요.')]));
  }).catch(() => {});
  return { el: root };
}
