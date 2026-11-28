// 가입 마법사: ① 이름·닉네임 ② 회원유형 ③ 지역 ④ 관심분야 ⑤ 아바타(+추천코드)
import { h, add, fill, toast, icon } from '../lib/dom.js';
import { state, MEMBER_TYPES } from '../state.js';
import { completeOnboarding, loadBasics } from '../services/api.js';
import { loadMyProfile, signOut } from '../services/auth.js';
import { claimAndShow } from '../services/loginReward.js';
import { pickRegion } from '../components/regionPicker.js';
import { avatarEditor } from '../components/avatarEditor.js';
import { loadRegions, regionFull } from '../lib/regions.js';
import { randomAvatar } from '../lib/avatar.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';

const NICK_RE = /^[0-9A-Za-z가-힣_]{2,12}$/;

export async function render() {
  await loadRegions();
  let basicsError = null;
  if (!state.categories.length) {
    try { await loadBasics(); } catch (e) { basicsError = e; }
  }
  const d = {
    name: state.profile?.name || '', nickname: '', memberType: 'personal', region: null,
    interests: [], avatar: randomAvatar(), referral: sessionStorageGet('ref') || '',
  };
  let step = 0;
  let editor = null;
  const root = h('main', { class: 'page no-nav' });

  function steps() {
    return h('div', { class: 'steps' }, [0, 1, 2, 3, 4].map((i) => h('i', { class: i <= step ? 'on' : '' })));
  }

  function nav(next, nextText = '다음', valid = true) {
    return h('div', { class: 'row gap', style: { marginTop: '18px' } },
      step > 0 ? h('button', { class: 'btn ghost', onclick: () => { step -= 1; draw(); } }, '이전') : h('button', { class: 'btn ghost', onclick: async () => { await signOut(); go('/login', { replace: true }); } }, '취소'),
      h('button', { class: 'btn primary grow', disabled: !valid, onclick: next }, nextText));
  }

  function draw() {
    fill(root, steps());
    const body = h('div', { class: 'pad' });
    add(root, body);

    if (step === 0) {
      const name = h('input', { class: 'input', value: d.name, maxlength: 30, placeholder: '실명 또는 상호 담당자 이름', autocomplete: 'name' });
      const nick = h('input', { class: 'input', value: d.nickname, maxlength: 12, placeholder: '2~12자 (한글/영문/숫자/_)', autocomplete: 'nickname' });
      const err = h('div', { class: 'error-text' });
      const next = h('button', { class: 'btn primary grow', onclick: () => {
        d.name = name.value.trim(); d.nickname = nick.value.trim();
        if (!d.name) { err.textContent = '이름을 입력해 주세요.'; return; }
        if (!NICK_RE.test(d.nickname)) { err.textContent = '닉네임은 2~12자의 한글·영문·숫자·_ 만 가능해요.'; return; }
        step = 1; draw();
      } }, '다음');
      add(body, h('h2', null, '반가워요! 👋'), h('p', { class: 'muted', style: { margin: '6px 0 18px' } }, '이름과 닉네임을 정해 주세요. 닉네임만 다른 사람에게 보여요.'),
        h('div', { class: 'field' }, h('label', null, '이름'), name, h('span', { class: 'hint' }, '이름은 비공개로 보관돼요.')),
        h('div', { class: 'field' }, h('label', null, '닉네임'), nick),
        err,
        h('div', { class: 'row gap', style: { marginTop: '12px' } }, h('button', { class: 'btn ghost', onclick: async () => { await signOut(); go('/login', { replace: true }); } }, '취소'), next));
    } else if (step === 1) {
      add(body, h('h2', null, '어떤 분이세요?'), h('p', { class: 'muted', style: { margin: '6px 0 18px' } }, '누구나 무엇이든 홍보할 수 있어요. 기본 탭만 정해 주세요.'),
        MEMBER_TYPES.map((t) => h('button', { class: `type-card ${d.memberType === t.id ? 'sel' : ''}`, onclick: () => { d.memberType = t.id; draw(); } },
          h('div', null, h('b', null, t.label), h('span', { class: 'muted small' }, t.desc)))),
        nav(() => { step = 2; draw(); }));
    } else if (step === 2) {
      const label = d.region ? regionFull(d.region) : '지역을 선택해 주세요';
      add(body, h('h2', null, '우리 동네는 어디예요?'), h('p', { class: 'muted', style: { margin: '6px 0 18px' } }, '내 지역의 글이 가장 먼저 보여요. 나중에 바꿀 수 있어요.'),
        h('button', { class: 'opt-row', onclick: async () => { const r = await pickRegion({ value: d.region, minLevel: 2, title: '내 지역 선택' }); if (r) { d.region = r; draw(); } } },
          icon('pin', 20), h('span', null, label), h('span', { class: 'val' }, icon('chevronRight', 18))),
        nav(() => { step = 3; draw(); }, '다음', !!d.region));
    } else if (step === 3) {
      const noList = !state.categories.length;
      add(body, h('h2', null, '관심분야를 골라 주세요'), h('p', { class: 'muted', style: { margin: '6px 0 18px' } }, '최대 8개까지 선택할 수 있어요. 건너뛰어도 괜찮아요.'),
        noList ? h('div', { class: 'quota-box' },
          h('p', null, '관심분야 목록을 불러오지 못했어요.'),
          h('p', { class: 'small muted', style: { margin: '6px 0' } }, basicsError ? friendlyError(basicsError) : '서버에서 받은 목록이 비어 있어요. (Supabase 에서 all_in_one.sql 을 실행했는지 확인해 주세요)'),
          h('button', { class: 'btn small primary', onclick: async () => {
            try { await loadBasics(); basicsError = null; } catch (e) { basicsError = e; }
            draw();
          } }, '다시 불러오기'))
        : h('div', { class: 'chips wrap' }, state.categories.map((c) => h('button', {
          class: `chip outline ${d.interests.includes(c.id) ? 'sel' : ''}`,
          onclick: () => {
            if (d.interests.includes(c.id)) d.interests = d.interests.filter((x) => x !== c.id);
            else if (d.interests.length < 8) d.interests = [...d.interests, c.id];
            else toast('최대 8개까지 고를 수 있어요');
            draw();
          },
        }, `#${c.name}`))),
        nav(() => { step = 4; draw(); }));
    } else {
      editor = avatarEditor(d.avatar, { onChange: (v) => { d.avatar = v; } });
      const ref = h('input', { class: 'input', value: d.referral, maxlength: 12, placeholder: '친구 추천코드 (선택)', autocapitalize: 'none' });
      const finish = h('button', { class: 'btn primary grow', onclick: async () => {
        finish.disabled = true;
        try {
          await completeOnboarding({ ...d, avatar: editor.value, referral: ref.value.trim().toLowerCase() });
          sessionStorageSet('ref', '');
          await loadMyProfile();
          toast('가입 완료! 🎉 가입 선물 100P가 지급됐어요');
          go('/home', { replace: true });
          claimAndShow().catch(() => {});   // 오늘의 로그인 보상(랜덤 당첨 포함)도 바로 받아요
        } catch (e) { toast(friendlyError(e)); finish.disabled = false; }
      } }, '가입 완료');
      add(body, h('h2', null, '나만의 아바타 만들기'), h('p', { class: 'muted', style: { margin: '6px 0 12px' } }, '가입할 때는 무료! 이후 변경은 포인트로 할 수 있어요.'),
        editor.el,
        h('div', { class: 'row gap', style: { margin: '12px 0' } }, h('button', { class: 'btn ghost grow', onclick: () => editor.randomize() }, icon('dice', 18), '랜덤 생성')),
        h('div', { class: 'field' }, h('label', null, '추천코드 (선택)'), ref, h('span', { class: 'hint' }, '친구 코드를 입력하면 둘 다 포인트를 받아요.')),
        h('div', { class: 'row gap' }, h('button', { class: 'btn ghost', onclick: () => { d.avatar = editor.value; step = 3; draw(); } }, '이전'), finish));
    }
  }

  draw();
  return { el: root };
}

function sessionStorageGet(k) { try { return sessionStorage.getItem(k); } catch { return null; } }
function sessionStorageSet(k, v) { try { sessionStorage.setItem(k, v); } catch { /* 무시 */ } }
