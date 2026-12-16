// 마이: 내 프로필 화면 (하늘색 배경 + 아바타 + 4개 바로가기 + 메뉴 목록)
// 프로필 수정 창은 components/profileEdit.js, 장식 그림은 components/meDecor.js, 아이콘은 lib/menuIcons.js 에 있어요.
import { h, fill, icon, toast, openSheet, confirmDialog, timeAgo, fmtNum } from '../lib/dom.js';
import { splitPost } from '../lib/content.js';
import { currentStreak } from '../lib/points.js';
import { photoImg } from '../services/storage.js';
import { state } from '../state.js';
import { listMyPosts } from '../services/api.js';
import { signOut, deleteMyAccount } from '../services/auth.js';
import { tabbar } from '../components/tabbar.js';
import { avatarFull } from '../components/avatarView.js';
import { editProfile } from '../components/profileEdit.js';
import { skyDecor, hillsDecor } from '../components/meDecor.js';
import { menuIcon } from '../lib/menuIcons.js';
import { loadRegions, regionFull } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';

async function withdraw() {
  const ok = await confirmDialog('정말 탈퇴할까요?\n\n내 회원 정보, 작성한 글·댓글·사진, 포인트가 모두 삭제되고 구글 로그인 연동도 해제돼요. 되돌릴 수 없어요.', { okText: '탈퇴하기', danger: true });
  if (!ok) return;
  try { await deleteMyAccount(); toast('탈퇴가 완료되었어요. 이용해 주셔서 감사합니다.'); go('/login', { replace: true }); } catch (e) { toast(friendlyError(e)); }
}

/** 내 광고 목록 창 (옛 "내 광고" 탭을 창으로 옮겼어요) */
function openMyPosts() {
  const body = h('div', { class: 'sheet-body' }, h('div', { class: 'skeleton', style: { height: '80px' } }));
  const ctl = openSheet(body, { title: '내 광고' });
  listMyPosts().then((rows) => {
    fill(body, ...(rows.length ? rows.map((r) => {
      const { title } = splitPost(r.content);
      return h('div', { class: 'my-post flat', onclick: () => { ctl.close(); go(`/post/${r.id}`); } },
        h('div', { class: 'mp-thumb' }, r.image_paths?.length ? photoImg(r.image_paths[0], { thumb: true }) : null),
        h('div', { class: 'grow', style: { minWidth: 0 } }, h('div', { class: 'mp-title' }, title),
          h('div', { class: 'muted small' }, `${timeAgo(r.created_at)} · 조회 ${r.view_count} · 좋아요 ${r.like_count} · 댓글 ${r.comment_count}${r.status === 'hidden' ? ' · 숨김 처리됨' : ''}`)));
    }) : [h('p', { class: 'muted small', style: { padding: '18px 4px' } }, '아직 올린 광고가 없어요. 아래 + 버튼으로 첫 광고를 올려 보세요!')]));
  }).catch((e) => fill(body, h('p', { class: 'muted small', style: { padding: '18px 4px' } }, friendlyError(e))));
}

/** 톱니바퀴: 알림 설정 / 로그아웃 */
function openSettings() {
  const body = h('div', { class: 'sheet-body' },
    h('div', { class: 'menu card flat' },
      h('button', { onclick: () => { ctl.close(); editProfile(); } }, '알림 설정 (프로필 수정에서 바꿔요)', icon('chevronRight', 18)),
      h('button', { onclick: async () => { ctl.close(); await signOut(); go('/login', { replace: true }); } }, '로그아웃')));
  const ctl = openSheet(body, { title: '설정' });
}

export async function render({ query } = {}) {
  await loadRegions();
  const p = state.profile;
  const postCount = h('b', null, '–');

  const tile = (ico, label, onclick, href) => (href
    ? h('a', { class: 'me-tile', href }, menuIcon(ico, 46), h('span', { class: 'lbrow' }, h('span', { class: 'lb' }, label), icon('chevronRight', 16)))
    : h('button', { class: 'me-tile', onclick }, menuIcon(ico, 46), h('span', { class: 'lbrow' }, h('span', { class: 'lb' }, label), icon('chevronRight', 16))));
  const row = (ico, label, { onclick, href, danger } = {}) => (href
    ? h('a', { class: 'me-row', href, target: '_blank', rel: 'noopener' }, menuIcon(ico, 34), h('span', { class: 'lb' }, label), icon('chevronRight', 18))
    : h('button', { class: `me-row ${danger ? 'danger' : ''}`, onclick }, menuIcon(ico, 34), h('span', { class: 'lb' }, label), icon('chevronRight', 18)));

  const root = h('main', { class: 'page me2' },
    skyDecor(),
    h('div', { class: 'me2-top' },
      h('button', { class: 'me2-round', 'aria-label': '뒤로', onclick: () => go('/home') }, icon('back', 22)),
      h('button', { class: 'me2-round', 'aria-label': '설정', onclick: openSettings }, menuIcon('gear', 24))),
    h('div', { class: 'me2-profile' },
      h('div', { class: 'me2-av' },
        h('div', { class: 'me2-frame' }, avatarFull(p.avatar, 150, 'transparent')),
        h('button', { class: 'cam', 'aria-label': '아바타 꾸미기', onclick: () => go('/avatar') }, icon('camera', 16))),
      h('div', { class: 'me2-info' },
        h('div', { class: 'me2-name' }, p.nickname, h('button', { 'aria-label': '프로필 수정', onclick: editProfile }, icon('edit', 17))),
        h('p', { class: 'me2-region' }, regionFull(p.region_code)),
        h('div', { class: 'me2-stats' },
          h('button', { class: 'st', onclick: openMyPosts, 'aria-label': '내 광고 보기' }, menuIcon('star', 30), h('span', { class: 'tx' }, postCount, h('small', null, '내 광고'))),
          h('div', { class: 'st' }, menuIcon('coin', 30), h('span', { class: 'tx' }, h('b', null, p.is_admin ? '무제한' : `${fmtNum(p.points)}P`), h('small', null, '보유 포인트'))),
          h('div', { class: 'st' }, menuIcon('heart', 30), h('span', { class: 'tx' }, h('b', null, `${currentStreak(p)}일`), h('small', null, '연속 출석'))))),
      h('div', { class: 'me2-hero', 'aria-hidden': 'true' }, avatarFull(p.avatar, 210, 'transparent'))),
    h('div', { class: 'me2-tiles' },
      tile('shirt', '아바타 꾸미기', () => go('/avatar')),
      tile('coins', '포인트 / 친구추천', () => go('/rewards')),
      tile('userEdit', '프로필 수정', editProfile),
      p.is_admin ? tile('shield', '관리자 페이지', null, 'admin/index.html') : ''),
    h('div', { class: 'me2-list' },
      row('lock', '개인정보처리방침', { href: 'privacy.html' }),
      row('doc', '이용약관', { href: 'terms.html' }),
      row('info', '계정 삭제 안내', { href: 'delete-account.html' }),
      row('trash', '계정 삭제', { onclick: withdraw }),
      row('exit', '회원 탈퇴', { onclick: withdraw, danger: true })),
    h('div', { class: 'me2-foot' },
      h('div', { class: 'brand-line' }, h('i'), h('b', null, '참말로유'), h('em', null, '|'), h('span', null, '누구나 무료광고'), h('i'))),
    hillsDecor(),
    tabbar('me'));
  listMyPosts().then((rows) => { postCount.textContent = String(rows.length); }).catch(() => { postCount.textContent = '0'; });
  if (query?.edit) setTimeout(editProfile, 150);   // 가입 직후 팝업의 "지금 입력하기"
  return { el: root };
}
