// 프로필 수정 창: 닉네임 · 이름(실명, 필수) · 지역 · 관심분야 · 성별/나이/업종 · 알림 설정 3가지
// 저장은 "바뀐 칸만" 서버로 보내요 (전체 재저장 X).
import { h, fill, icon, toast, openSheet } from '../lib/dom.js';
import { state } from '../state.js';
import { updateProfile, isNicknameAvailable } from '../services/api.js';
import { loadMyProfile } from '../services/auth.js';
import { pickRegion } from './regionPicker.js';
import { regionFull } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { GENDERS, AGE_GROUPS, INDUSTRIES } from '../lib/profileOptions.js';
import { showCelebratePopup } from './luckyPopup.js';
import { go } from '../router.js';

const NICK_RE = /^[0-9A-Za-z가-힣_]{2,12}$/;

// 알림 종류 3가지 (켜짐/꺼짐). 서버 칸 이름과 같아요.
export const NOTIFY_ITEMS = [
  { key: 'notifyComment', col: 'notify_comment', label: '내 글에 댓글이 달렸을 때' },
  { key: 'notifyShare', col: 'notify_share', label: '내 글이 공유됐을 때' },
  { key: 'notifyLike', col: 'notify_like', label: '내 글이 좋아요를 받았을 때' },
];

/** 켜고 끄는 스위치 한 줄 */
function switchRow(label, on, onChange) {
  const btn = h('button', { type: 'button', class: `sw ${on ? 'on' : ''}`, role: 'switch', 'aria-checked': String(on), 'aria-label': label });
  btn.addEventListener('click', () => {
    const next = btn.getAttribute('aria-checked') !== 'true';
    btn.setAttribute('aria-checked', String(next));
    btn.classList.toggle('on', next);
    onChange(next);
  });
  return h('div', { class: 'sw-row' }, h('span', null, label), btn);
}

export function editProfile() {
  const p = state.profile;
  const bonus = state.settings.profile_bonus ?? 100;
  const d = {
    name: p.name || '', region: p.region_code, interests: [...(p.interests || [])],
    gender: p.gender || null, ageGroup: p.age_group || null, industry: p.industry || null,
    notifyComment: p.notify_comment !== false, notifyShare: p.notify_share !== false, notifyLike: p.notify_like !== false,
  };
  const chipRow = (list, key) => h('div', { class: 'chips wrap' }, list.map((o) => h('button', { class: `chip outline ${d[key] === o.id ? 'sel' : ''}`, onclick: () => { d[key] = o.id; draw(); } }, o.label)));
  const body = h('div', { class: 'sheet-body' });
  // 입력칸은 다시 그려도 글자가 지워지지 않게 한 번만 만들어요
  const nick = h('input', { class: 'input', value: p.nickname || '', maxlength: 12, placeholder: '2~12자 (한글/영문/숫자/_)', autocomplete: 'nickname' });
  const name = h('input', { class: 'input', value: d.name, maxlength: 30, placeholder: '실명을 입력해 주세요', autocomplete: 'name' });
  const err = h('div', { class: 'error-text', role: 'alert' });

  const draw = () => {
    fill(body,
      h('div', { class: 'field' }, h('label', null, '닉네임'), nick),
      h('div', { class: 'field' }, h('label', null, '이름 (실명) ', h('b', { class: 'req' }, '필수')), name,
        h('span', { class: 'hint' }, '이름은 비공개로 보관돼요. 다른 사람에게 보이지 않아요.')),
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
        h('span', { class: 'hint' }, p.extra_bonus_at ? '성별·나이·업종은 나만 볼 수 있어요.' : `성별·나이·업종을 모두 입력하면 ${bonus}P를 한 번 드려요! (나만 볼 수 있어요)`)),
      h('div', { class: 'field' }, h('label', null, '알림 설정'),
        h('div', { class: 'sw-list' }, NOTIFY_ITEMS.map((it) => switchRow(it.label, d[it.key], (v) => { d[it.key] = v; }))),
        h('span', { class: 'hint' }, '끄면 그 알림은 오지 않아요. 언제든 다시 켤 수 있어요.')),
      err,
      h('button', { class: 'btn primary block', onclick: save }, '저장'));
  };

  async function save() {
    err.textContent = '';
    const n = nick.value.trim();
    const realName = name.value.trim();
    if (!realName) { err.textContent = '이름(실명)을 입력해 주세요.'; name.focus(); return; }
    if (!NICK_RE.test(n)) { err.textContent = '닉네임은 2~12자의 한글·영문·숫자·_ 만 가능해요.'; nick.focus(); return; }
    if (!d.interests.length) { toast('관심분야를 1개 이상 골라 주세요'); return; }
    // 바뀐 칸만 서버로 보냄
    const patch = {};
    if (realName !== (p.name || '')) patch.name = realName;
    if (n !== p.nickname) {
      let taken = false;
      try { taken = !(await isNicknameAvailable(n)); } catch { /* 서버가 저장할 때 한 번 더 막아요 */ }
      if (taken) { err.textContent = '이미 사용 중인 닉네임이에요.'; return; }
      patch.nickname = n;
    }
    if (d.region !== p.region_code) patch.region = d.region;
    if (JSON.stringify(d.interests) !== JSON.stringify(p.interests)) patch.interests = d.interests;
    if (d.gender !== (p.gender || null)) patch.gender = d.gender;
    if (d.ageGroup !== (p.age_group || null)) patch.ageGroup = d.ageGroup;
    if (d.industry !== (p.industry || null)) patch.industry = d.industry;
    for (const it of NOTIFY_ITEMS) if (d[it.key] !== (p[it.col] !== false)) patch[it.key] = d[it.key];
    if (!Object.keys(patch).length) { ctl.close(); return; }
    const before = { pts: p.points, had: !!p.extra_bonus_at };
    try {
      await updateProfile(patch); await loadMyProfile(); state.homeFilter = null; ctl.close();
      const got = !before.had && state.profile.extra_bonus_at;   // 이번 저장으로 추가정보 보너스를 받았는지
      go('/me', { replace: true });
      if (got) {
        const gain = state.profile.points - before.pts;
        if (gain > 0) showCelebratePopup({ title: '프로필 완성! 🎉', amount: gain, lines: ['성별 · 나이 · 업종 입력 보너스'] });
        else toast('프로필을 저장했어요. (포인트가 가득 차서 보너스는 받지 못했어요)');
      } else toast('저장했어요');
    } catch (e) { err.textContent = friendlyError(e); }
  }

  const ctl = openSheet(body, { title: '프로필 수정' });
  draw();
}
