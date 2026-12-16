// 가입 마법사: ① 이름·닉네임 ② 지역 ③ 관심분야 ④ 아바타(+추천코드)
import { h, add, fill, toast, icon } from '../lib/dom.js';
import { state } from '../state.js';
import { completeOnboarding, loadBasics, isNicknameAvailable } from '../services/api.js';
import { loadMyProfile, signOut } from '../services/auth.js';
import { pickRegion } from '../components/regionPicker.js';
import { loadPrices } from '../services/avatarApi.js';
import { loadRegions, regionFull } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';

const NICK_RE = /^[0-9A-Za-z가-힣_]{2,12}$/;

export async function render() {
  await loadRegions();
  await loadPrices().catch(() => {});   // 무료/유료 표시를 서버 가격과 맞춰요
  let basicsError = null;
  if (!state.categories.length) {
    try { await loadBasics(); } catch (e) { basicsError = e; }
  }
  const d = {
    name: state.profile?.name || '', nickname: '', region: null,
    interests: [], avatar: window.AvatarSystem.clean({}), referral: sessionStorageGet('ref') || '',
  };
  let step = 0;
  let editor = null;
  const root = h('main', { class: 'page no-nav' });

  function steps() {
    return h('div', { class: 'steps' }, [0, 1, 2, 3].map((i) => h('i', { class: i <= step ? 'on' : '' })));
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
      // 닉네임이 이미 쓰이고 있으면 다음 단계로 넘어가지 않아요
      async function nickTaken(value) {
        try { return !(await isNicknameAvailable(value)); } catch { return false; }   // 확인 서버가 응답 못 해도 가입 마지막 단계에서 서버가 한 번 더 막아요
      }
      const next = h('button', { class: 'btn primary grow', onclick: async () => {
        d.name = name.value.trim(); d.nickname = nick.value.trim();
        if (!d.name) { err.textContent = '이름을 입력해 주세요.'; return; }
        if (!NICK_RE.test(d.nickname)) { err.textContent = '닉네임은 2~12자의 한글·영문·숫자·_ 만 가능해요.'; return; }
        next.disabled = true; next.textContent = '닉네임 확인 중…';
        const taken = await nickTaken(d.nickname);
        next.disabled = false; next.textContent = '다음';
        if (taken) { err.textContent = '이미 다른 분이 쓰고 있는 닉네임이에요. 다른 닉네임을 입력해 주세요.'; nick.focus(); return; }
        err.textContent = '';
        step = 1; draw();
      } }, '다음');
      nick.addEventListener('input', () => { err.textContent = ''; });
      nick.addEventListener('blur', async () => {   // 칸을 벗어날 때 미리 알려 줘요
        const v = nick.value.trim();
        if (NICK_RE.test(v) && await nickTaken(v)) err.textContent = '이미 다른 분이 쓰고 있는 닉네임이에요. 다른 닉네임을 입력해 주세요.';
      });
      add(body, h('h2', null, '반가워요! 👋'), h('p', { class: 'muted', style: { margin: '6px 0 18px' } }, '이름과 닉네임을 정해 주세요. 닉네임만 다른 사람에게 보여요.'),
        h('div', { class: 'field' }, h('label', null, '이름'), name, h('span', { class: 'hint' }, '이름은 비공개로 보관돼요.')),
        h('div', { class: 'field' }, h('label', null, '닉네임'), nick),
        err,
        h('div', { class: 'row gap', style: { marginTop: '12px' } }, h('button', { class: 'btn ghost', onclick: async () => { await signOut(); go('/login', { replace: true }); } }, '취소'), next));
    } else if (step === 1) {
      const label = d.region ? regionFull(d.region) : '지역을 선택해 주세요';
      add(body, h('h2', null, '우리 동네는 어디예요?'), h('p', { class: 'muted', style: { margin: '6px 0 18px' } }, '내 지역의 글이 가장 먼저 보여요. 나중에 바꿀 수 있어요.'),
        h('button', { class: 'opt-row', onclick: async () => { const r = await pickRegion({ value: d.region, minLevel: 2, title: '내 지역 선택' }); if (r) { d.region = r; draw(); } } },
          icon('pin', 20), h('span', null, label), h('span', { class: 'val' }, icon('chevronRight', 18))),
        nav(() => { step = 2; draw(); }, '다음', !!d.region));
    } else if (step === 2) {
      const noList = !state.categories.length;
      add(body, h('h2', null, '관심분야를 1개 이상 골라 주세요'), h('p', { class: 'muted', style: { margin: '6px 0 18px' } }, '마음에 드는 분야를 1개 이상 눌러 주세요.'),
        noList ? h('div', { class: 'quota-box' },
          h('p', null, '관심분야 목록을 불러오지 못했어요.'),
          h('p', { class: 'small muted', style: { margin: '6px 0' } }, basicsError ? friendlyError(basicsError) : '서버에서 받은 목록이 비어 있어요. (Supabase 에서 최신 SQL(018~020)을 실행했는지 확인해 주세요.)'),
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
        nav(() => { step = 3; draw(); }, '다음', d.interests.length >= 1));
    } else {
      const AS = window.AvatarSystem;
      const edBox = h('div');
      // 가입 때는 포인트가 없어서 무료 아이템만 쓸 수 있어요 (유료는 가입 후 포인트로 구매)
      editor = mountAvatar(edBox, d, () => { d.avatar = editor.getState(); toast('저장했어요! 아래 가입 완료를 눌러 주세요'); });
      const ref = h('input', { class: 'input', value: d.referral, maxlength: 12, placeholder: '친구 추천코드 (선택)', autocapitalize: 'none' });
      const finish = h('button', { class: 'btn primary grow', onclick: async () => {
        finish.disabled = true;
        try {
          const st = editor.getState();
          const paid = AS.SLOTS.map((k) => AS.CATALOG.find((i) => i.id === st[k])).filter((i) => i && i.price > 0);
          if (paid.length) { toast(`유료 아이템(${paid.map((i) => i.name).join(', ')})은 가입 후 포인트로 입을 수 있어요. 무료로 골라 주세요`); finish.disabled = false; return; }
          await completeOnboarding({ ...d, avatar: st, referral: ref.value.trim().toLowerCase() });
          sessionStorageSet('ref', '');
          await loadMyProfile();
          state.showProfileBonus = true;   // 홈에서 "프로필 입력하면 +100P" 팝업을 띄워요
          toast('가입 완료! 🎉 가입 선물 200P가 지급됐어요.');
          go('/home', { replace: true });
        } catch (e) { toast(friendlyError(e)); finish.disabled = false; }
      } }, '가입 완료');
      add(body, h('h2', null, '나만의 아바타 만들기'), h('p', { class: 'muted', style: { margin: '6px 0 12px' } }, '가입할 때는 무료 아이템으로 꾸밀 수 있어요. 유료 아이템은 가입 후 포인트로 살 수 있어요.'),
        edBox,
        h('div', { class: 'field' }, h('label', null, '추천코드 (선택)'), ref, h('span', { class: 'hint' }, '친구 코드를 입력하면 가입 선물 외에 500P를 더 받아요. (추천한 친구는 내가 프로필 추가 정보를 입력하거나 첫 광고를 올리면 1000P)')),
        h('div', { class: 'row gap' }, h('button', { class: 'btn ghost', onclick: () => { d.avatar = editor.getState(); step = 2; draw(); } }, '이전'), finish));
    }
  }

  draw();
  return { el: root };
}

function sessionStorageGet(k) { try { return sessionStorage.getItem(k); } catch { return null; } }
function sessionStorageSet(k, v) { try { sessionStorage.setItem(k, v); } catch { /* 무시 */ } }

// 가입 화면용 꾸미기 도구 (아바타 팩). 포인트 0 · 구매 없음
function mountAvatar(box, d, onSave) {
  return window.AvatarEditor.mount(box, { state: d.avatar, points: 0, hidePoints: true, save: async () => onSave() });
}
