// 아바타 꾸미기 화면: 모든 부품 조정 + 랜덤 생성 + 포인트로 변경
import { h, icon, toast, confirmDialog, fmtNum } from '../lib/dom.js';
import { state } from '../state.js';
import { changeAvatar } from '../services/api.js';
import { setPoints } from '../services/auth.js';
import { avatarEditor } from '../components/avatarEditor.js';
import { subbar } from '../components/tabbar.js';
import { friendlyError } from '../lib/errors.js';
import { sanitizeAvatar } from '../lib/avatar.js';

export async function render() {
  const cost = state.settings.avatar_change_cost ?? 150;
  const original = JSON.stringify(sanitizeAvatar(state.profile.avatar));
  let editor;
  const saveBtn = h('button', { class: 'btn blue' }, h('span', { class: 'coin', style: { width: '22px', height: '22px', fontSize: '12px' } }, 'P'), `포인트로 변경 ${fmtNum(cost)}P`);

  saveBtn.addEventListener('click', async () => {
    if (JSON.stringify(sanitizeAvatar(editor.value)) === original) return toast('바뀐 부분이 없어요');
    if (state.profile.points < cost) return toast(`포인트가 부족해요 (보유 ${fmtNum(state.profile.points)}P)`);
    if (!(await confirmDialog(`${fmtNum(cost)}P를 사용해서 아바타를 바꿀까요?`, { okText: '변경하기' }))) return;
    saveBtn.disabled = true;
    try {
      const left = await changeAvatar(editor.value);
      state.profile.avatar = sanitizeAvatar(editor.value);
      setPoints(left);
      toast('아바타를 바꿨어요! ✨');
      history.back();
    } catch (e) { toast(friendlyError(e)); saveBtn.disabled = false; }
  });

  editor = avatarEditor(state.profile.avatar);
  const el = h('main', { class: 'page no-nav' },
    subbar('아바타 꾸미기', { right: h('span', { class: 'badge' }, `${fmtNum(state.profile.points)}P`) }),
    editor.el,
    h('div', { class: 'av-footer' },
      h('button', { class: 'btn ghost', onclick: () => editor.randomize() }, '랜덤 생성 ', icon('dice', 18)),
      saveBtn));
  return { el };
}
