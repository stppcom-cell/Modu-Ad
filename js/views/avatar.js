// 아바타 꾸미기 화면: 그림·꾸미기 도구는 아바타 팩(js/avatar/avatar-widget.js)이 모두 해요.
// 이 파일은 팩에 "내 정보(포인트·보유 아이템)"를 넣어 주고, 구매/저장을 서버에 보내는 연결만 해요.
import { h, toast } from '../lib/dom.js';
import { state, emit } from '../state.js';
import { setPoints } from '../services/auth.js';
import { loadPrices, loadOwned, buyItem, saveAvatar } from '../services/avatarApi.js';
import { subbar } from '../components/tabbar.js';
import { friendlyError } from '../lib/errors.js';

const UNLIMITED = 1000000000;   // 관리자는 포인트가 차감되지 않아요 (서버가 확인)

export async function render() {
  const box = h('div', { class: 'pad av-page' }, h('p', { class: 'muted center' }, '불러오는 중…'));
  const el = h('main', { class: 'page no-nav' }, subbar('아바타 꾸미기'), box);

  (async () => {
    try {
      await loadPrices().catch(() => {});   // 가격표를 못 불러와도 기본 가격으로 열려요 (구매 때 서버가 진짜 가격으로 검사)
      const owned = await loadOwned();
      const admin = !!state.profile.is_admin;
      box.replaceChildren();
      window.AvatarEditor.mount(box, {
        state: state.profile.avatar || {},
        owned,
        points: admin ? UNLIMITED : (state.profile.points || 0),
        hidePoints: admin,
        buy: async (id) => {
          const left = await buyItem(id);
          if (!admin) setPoints(left);
          return { points: admin ? UNLIMITED : left };
        },
        save: async (avatar) => {
          await saveAvatar(avatar);
          state.profile.avatar = avatar;
          emit('profile', state.profile);
        },
      });
    } catch (e) { box.replaceChildren(h('p', { class: 'muted center' }, friendlyError(e))); toast(friendlyError(e)); }
  })();
  return { el };
}
