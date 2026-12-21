// 관리자 바로가기 버튼: 관리자로 로그인했을 때만 홈 오른쪽 위에 보여요.
// 보이는 것만 프론트가 정하고, 관리자 페이지 안의 모든 데이터는 서버(is_admin())가 한 번 더 확인해요.
// → 일반 회원이 주소를 직접 열어도 아무 데이터도 볼 수 없어요.
import { h } from '../lib/dom.js';
import { menuIcon } from '../lib/menuIcons.js';
import { state } from '../state.js';

export function adminButton() {
  if (!state.profile?.is_admin) return '';
  return h('a', { class: 'admin-btn', href: '/admin/index.html', 'aria-label': '관리자 페이지로 이동' },
    menuIcon('shield', 24), h('span', null, '관리자'));
}
