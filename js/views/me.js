// 마이: 내 프로필, 프로필 수정, 내 글, 개인정보처리방침, 로그아웃, 회원 탈퇴
import { h, add, fill, icon, toast, openSheet, confirmDialog, fmtNum, timeAgo } from '../lib/dom.js';
import { currentStreak } from '../lib/points.js';
import { splitPost } from '../lib/content.js';
import { photoImg } from '../services/storage.js';
import { state } from '../state.js';
import { updateProfile, listMyPosts } from '../services/api.js';
import { loadMyProfile, signOut, deleteMyAccount } from '../services/auth.js';
import { tabbar } from '../components/tabbar.js';
import { avatarBadge } from '../components/avatarView.js';
import { pickRegion } from '../components/regionPicker.js';
import { loadRegions, regionFull } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { GENDERS, AGE_GROUPS, INDUSTRIES } from '../lib/profileOptions.js';
import { showCelebratePopup } from '../components/luckyPopup.js';
import { go } from '../router.js';

export async function render({ query } = {}) {
  await loadRegions();
  const p = state.profile;
  const root = h('main', { class: 'page' });
  const myPosts = h('div');
  const postCount = h('b', null, '–');
  const tabBody = h('div');
  let tab = 'settings';   // 마이를 누르면 설정이 먼저, 오른쪽이 내 광고

  function editProfile() {
    const d = { nickname: p.nickname, region: p.region_code, interests: [...(p.interests || [])], gender: p.gender || null, ageGroup: p.age_group || null, industry: p.industry || null };
    const bonus = state.settings.profile_bonus ?? 100;
    const chipRow = (list, key) => h('div', { class: 'chips wrap' }, list.map((o) => h('button', { class: `chip outline ${d[key] === o.id ? 'sel' : ''}`, onclick: () => { d[key] = o.id; draw(); } }, o.label)));
    const body = h('div', { class: 'sheet-body' });
    const nick = h('input', { class: 'input', value: d.nickname, maxlength: 12 });
    const draw = () => {
      fill(body, 
        h('div', { class: 'field' }, h('label', null, '닉네임'), nick),
        h('div', { class: 'field' }, h('label', null, '내 지역'),
          h('button', { class: 'opt-row', style: { marginTop: 0 }, onclick: async () => { const r = await pickRegion({ value: d.region, minLevel: 2 }); if (r) { d.region = r; draw(); } } }, icon('pin', 18), regionFull(d.region))),
        h('div', { class: 'field' }, h('label', null, '관심분야'),
          h('div', { class: 'chips wrap' }, state.categories.map((c) => h('button', { class: `chip outline ${d.interests.includes(c.id) ? 'sel' : ''}`, onclick: () => {
            d.interests = d.interests.includes(c.id) ? d.interests.filter((x) => x !== c.id) : d.interests.length < 8 ? [...d.interests, c.id] : d.interests;
            draw();
          } }, `#${c.name}`)))),
        h('div', { class: 'field' }, h('label', null, '성별'), chipRow(GENDERS, 'gender')),
        h('div', { class: 'field' }, h('label', null, '나이'), chipRow(AGE_GROUPS, 'ageGroup')),
        h('div', { class: 'field' }, h('label', null, '업종'), chipRow(INDUSTRIES, 'industry'),
          h('span', { class: 'hint' }, state.profile.extra_bonus_at ? '성별·나이·업종은 나만 볼 수 있어요.' : `성별·나이·업종을 모두 입력하면 ${bonus}P를 한 번 드려요! (나만 볼 수 있어요)`)),
        h('button', { class: 'btn primary block', onclick: async () => {
          // 바뀐 칸만 서버로 보냄 (전체 재저장 X)
          const patch = {};
          const n = nick.value.trim();
          if (n !== p.nickname) patch.nickname = n;
          if (d.region !== p.region_code) patch.region = d.region;
          if (JSON.stringify(d.interests) !== JSON.stringify(p.interests)) patch.interests = d.interests;
          if (d.gender !== (p.gender || null)) patch.gender = d.gender;
          if (d.ageGroup !== (p.age_group || null)) patch.ageGroup = d.ageGroup;
          if (d.industry !== (p.industry || null)) patch.industry = d.industry;
          if (!d.interests.length) { toast('관심분야를 1개 이상 골라 주세요'); return; }
          if (!Object.keys(patch).length) { ctl.close(); return; }
          const before = { pts: state.profile.points, had: !!state.profile.extra_bonus_at };
          try {
            await updateProfile(patch); await loadMyProfile(); state.homeFilter = null; ctl.close();
            const got = !before.had && state.profile.extra_bonus_at;   // 이번 저장으로 추가정보 보너스를 받았는지
            go('/me', { replace: true });
            if (got) {
              const gain = state.profile.points - before.pts;
              if (gain > 0) showCelebratePopup({ title: '프로필 완성! 🎉', amount: gain, lines: ['성별 · 나이 · 업종 입력 보너스'] });
              else toast('프로필을 저장했어요. (포인트가 가득 차서 보너스는 받지 못했어요)');
            } else toast('저장했어요');
          } catch (e) { toast(friendlyError(e)); }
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

  const settingsMenu = h('div', null,
    h('div', { class: 'menu card' },
      h('button', { onclick: editProfile }, '프로필 수정', icon('chevronRight', 18)),
      h('button', { onclick: () => go('/avatar') }, '아바타 꾸미기', icon('chevronRight', 18)),
      h('button', { onclick: () => go('/rewards') }, '포인트 / 친구 추천', icon('chevronRight', 18)),
      p.is_admin ? h('a', { href: 'admin/index.html' }, '관리자 페이지', icon('chevronRight', 18)) : ''),
    h('div', { class: 'menu card' },
      h('a', { href: 'privacy.html', target: '_blank', rel: 'noopener' }, '개인정보처리방침', icon('chevronRight', 18)),
      h('a', { href: 'terms.html', target: '_blank', rel: 'noopener' }, '이용약관', icon('chevronRight', 18)),
      h('a', { href: 'delete-account.html', target: '_blank', rel: 'noopener' }, '계정 삭제 안내', icon('chevronRight', 18)),
      h('button', { onclick: async () => { await signOut(); go('/login', { replace: true }); } }, '로그아웃'),
      h('button', { class: 'danger-text', onclick: withdraw }, '회원 탈퇴')),
    h('p', { class: 'hint center', style: { padding: '8px' } }, '참말로유'));

  const tabsEl = h('div', { class: 'me-tabs' });
  function drawTab() {
    fill(tabsEl,
      h('button', { class: tab === 'settings' ? 'on' : '', onclick: () => { tab = 'settings'; drawTab(); } }, '설정'),
      h('button', { class: tab === 'posts' ? 'on' : '', onclick: () => { tab = 'posts'; drawTab(); } }, '내 광고'));
    fill(tabBody, tab === 'posts' ? myPosts : settingsMenu);
  }

  add(root,
    h('div', { class: 'me-head' },
      h('div', { class: 'me-av' }, avatarBadge(p.avatar, 104, '#d9f3e8'),
        h('button', { class: 'cam', 'aria-label': '아바타 꾸미기', onclick: () => go('/avatar') }, icon('camera', 15))),
      h('div', { class: 'me-name' }, p.nickname, h('button', { 'aria-label': '프로필 수정', onclick: editProfile }, icon('edit', 16))),
      h('p', { class: 'muted small' }, regionFull(p.region_code)),
      h('div', { class: 'me-stats' },
        h('div', null, postCount, h('span', null, '내 광고')),
        h('div', null, h('b', null, p.is_admin ? '무제한' : `${fmtNum(p.points)}P`), h('span', null, '보유 포인트')),
        h('div', null, h('b', null, `${currentStreak(p)}일`), h('span', null, '연속 출석'))),
      ''),
    tabsEl, tabBody,
    tabbar('me'));
  drawTab();
  if (query?.edit) setTimeout(editProfile, 150);   // 가입 직후 팝업의 "지금 입력하기"

  listMyPosts().then((rows) => {
    postCount.textContent = String(rows.length);
    fill(myPosts, ...(rows.length ? rows.map((r) => {
      const { title } = splitPost(r.content);
      return h('div', { class: 'my-post', onclick: () => go(`/post/${r.id}`) },
        h('div', { class: 'mp-thumb' }, r.image_paths?.length ? photoImg(r.image_paths[0], { thumb: true }) : null),
        h('div', { class: 'grow', style: { minWidth: 0 } }, h('div', { class: 'mp-title' }, title),
          h('div', { class: 'muted small' }, `${timeAgo(r.created_at)} · 조회 ${r.view_count} · 좋아요 ${r.like_count} · 댓글 ${r.comment_count}${r.status === 'hidden' ? ' · 숨김 처리됨' : ''}`)));
    }) : [h('p', { class: 'muted small', style: { padding: '18px 16px' } }, '아직 올린 광고가 없어요. 아래 + 버튼으로 첫 광고를 올려 보세요!')]));
  }).catch(() => { postCount.textContent = '0'; });
  return { el: root };
}
