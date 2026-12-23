// 아바타 꾸미기 화면: 그림·꾸미기 도구는 아바타 팩(js/avatar/avatar-widget.js)이 모두 해요.
// 이 파일은 ① 팩에 "내 정보(포인트·보유 아이템)"를 넣어 주고 ② 구매/저장을 서버에 보내고
// ③ 고르는 동안 "총 소요 포인트"를 실시간으로 보여 주고 ④ 관리자에게 가격 수정 칸을 보여 줘요.
import { h, toast, fmtNum } from '../lib/dom.js';
import { state, emit } from '../state.js';
import { setPoints } from '../services/auth.js';
import { loadPrices, loadOwned, buyItem, saveAvatar, setItemPrice } from '../services/avatarApi.js';
import { replaceAvatarSvgs } from '../components/avatarCanvas.js';
import { subbar } from '../components/tabbar.js';
import { friendlyError } from '../lib/errors.js';

const UNLIMITED = 1000000000;   // 관리자는 포인트가 차감되지 않아요 (서버가 확인)
const SLOT_NAME = { hair: '머리', eyes: '눈', mouth: '입', top: '상의', bottom: '하의', shoes: '신발', head: '모자', face: '안경', neck: '목', hand: '손', back: '등' };

export async function render() {
  const AS = window.AvatarSystem;
  const admin = !!state.profile.is_admin;
  const editorBox = h('div', { class: 'av-editor' }, h('p', { class: 'muted center' }, '불러오는 중…'));
  const costBar = h('div', { class: 'av-cost', role: 'status', 'aria-live': 'polite' });
  const adminBox = h('div');
  const el = h('main', { class: 'page no-nav av-page' }, subbar('아바타 꾸미기'), h('div', { class: 'pad' }, editorBox, adminBox));

  (async () => {
    try {
      await loadPrices().catch(() => {});   // 가격표를 못 불러와도 기본 가격으로 열려요 (구매 때 서버가 진짜 가격으로 검사)
      const ownedSet = new Set(await loadOwned());
      let points = admin ? UNLIMITED : (state.profile.points || 0);
      editorBox.replaceChildren();

      // 꾸미기 도구가 새로 그릴 때마다 canvas 로 바꿔요 (어두운 모드 대비)
      new MutationObserver(() => replaceAvatarSvgs(editorBox)).observe(editorBox, { childList: true, subtree: true });

      const editor = window.AvatarEditor.mount(editorBox, {
        state: state.profile.avatar || {},
        owned: [...ownedSet],
        points,
        hidePoints: admin,
        buy: async (id) => {
          const left = await buyItem(id);
          ownedSet.add(id);
          if (!admin) { setPoints(left); points = left; }
          updateCost();
          return { points: admin ? UNLIMITED : left };
        },
        save: async (avatar) => {
          await saveAvatar(avatar);
          state.profile.avatar = avatar;
          emit('profile', state.profile);
        },
      });

      editorBox.querySelector('.av')?.appendChild(costBar);   // 아바타 오른쪽 옆 칸
      // ----- 총 소요 포인트 (팩의 계산 방식과 같게: 갖고 있지 않은 유료 아이템만, 긴 옷이면 하의는 제외) -----
      const item = (id) => AS.CATALOG.find((i) => i.id === id);
      const isOwned = (i) => i.price === 0 || ownedSet.has(i.id);
      function updateCost() {
        const st = editor.getState(), top = item(st.top);
        const list = AS.SLOTS.map((k) => item(st[k])).filter((i) => i && !isOwned(i) && !(i.slot === 'bottom' && top && top.full));
        const cost = list.reduce((a, i) => a + i.price, 0);
        costBar.classList.toggle('short', !admin && cost > points);
        if (!list.length) { costBar.replaceChildren(h('small', null, '총 변경 비용'), h('b', null, '0P'), h('span', null, '지금 입은 옷은 모두 내 것이에요 (무료/보유)')); return; }
        const names = list.map((i) => `${i.name} ${fmtNum(i.price)}P`).join(' + ');
        const after = points - cost;
        costBar.replaceChildren(
          h('small', null, '총 변경 비용'), h('b', null, `${fmtNum(cost)}P`),
          h('span', { class: 'after' }, admin ? '관리자는 포인트가 차감되지 않아요' : `보유 ${fmtNum(points)}P → 구매 후 ${after >= 0 ? fmtNum(after) + 'P' : `${fmtNum(-after)}P 부족`}`),
          h('small', null, names));
      }
      // 아이템/색/랜덤 등 무엇을 눌러도 바로 다시 계산 (팩의 버튼이 먼저 동작한 뒤 계산해요)
      editorBox.addEventListener('click', () => setTimeout(updateCost, 0));
      updateCost();

      // ----- 관리자: 아이템 가격 수정 -----
      if (admin) {
        let slot = 'hair';
        const panel = h('div', { class: 'av-admin' });
        const drawAdmin = () => {
          const chips = h('div', { class: 'chips wrap' }, AS.SLOTS.map((s) => h('button', { class: `chip cat ${s === slot ? 'sel' : ''}`, onclick: () => { slot = s; drawAdmin(); } }, SLOT_NAME[s] || s)));
          const rows = AS.CATALOG.filter((i) => i.slot === slot).map((it) => {
            const inp = h('input', { class: 'input', type: 'number', inputmode: 'numeric', min: 0, max: 100000, value: it.price, 'aria-label': `${it.name} 가격` });
            const save = async (v) => {
              if (!Number.isInteger(v) || v < 0 || v > 100000) return toast('0~100000 사이 숫자로 입력해 주세요');
              try {
                await setItemPrice(it.id, v);
                it.price = v; inp.value = v;
                if (v === 0) editor.setOwned([it.id]); else editor.setPoints(points);   // 꾸미기 화면 가격 표시도 바로 새로 그려요
                updateCost(); toast(`${it.name} → ${v === 0 ? '무료' : v + 'P'}`);
              } catch { toast('실패했어요 (관리자만 가능)'); }
            };
            return h('div', { class: 'av-admin-row' }, h('span', { class: 'nm' }, it.name), inp, h('span', null, 'P'),
              h('button', { class: 'btn small ghost', onclick: () => save(0) }, '무료'),
              h('button', { class: 'btn small primary', onclick: () => save(parseInt(inp.value, 10)) }, '저장'));
          });
          panel.replaceChildren(chips, ...rows);
        };
        drawAdmin();
        adminBox.append(h('details', { class: 'av-admin-wrap' }, h('summary', null, '🛠 관리자: 아이템 가격 수정'),
          h('p', { class: 'hint' }, '바꾼 가격은 모든 회원에게 바로 적용돼요. 이미 산 사람은 그대로예요.'), panel));
      }
    } catch (e) { editorBox.replaceChildren(h('p', { class: 'muted center' }, friendlyError(e))); toast(friendlyError(e)); }
  })();
  return { el };
}
