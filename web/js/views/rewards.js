// 혜택/포인트: 내 포인트, 오늘의 미션, 친구 추천, 포인트 내역
import { h, add, fill, icon, toast, fmtNum, timeAgo } from '../lib/dom.js';
import { state } from '../state.js';
import { listLedger, referralCount, claimLoginBonus } from '../services/api.js';
import { refreshPoints } from '../services/auth.js';
import { tabbar } from '../components/tabbar.js';
import { friendlyError } from '../lib/errors.js';

const REASON = {
  login_bonus: '로그인 보너스', referral_referrer: '친구 추천 보상', referral_welcome: '추천 가입 보상',
  view_reward: '글 열람 보상', view_reward_paid: '내 글 열람 보상 지급', avatar_change: '아바타 변경', extra_post: '추가 광고 등록',
};

const kstToday = () => new Date(Date.now() + 9 * 3600 * 1000).toISOString().slice(0, 10);

export async function render() {
  const s = state.settings;
  const root = h('main', { class: 'page' });
  const pointsEl = h('div', { class: 'num' }, h('span', { class: 'coin' }, 'P'), fmtNum(state.profile.points));
  const tasks = h('div');
  const ledger = h('div', null, h('div', { class: 'skeleton', style: { height: '80px' } }));
  const refCount = h('span', null, '…');

  function drawTasks() {
    const claimed = state.profile.last_login_bonus === kstToday();
    const row = (done, text, pts, action) => h('div', { class: 'task' },
      h('span', { class: `ok ${done ? '' : 'off'}` }, icon('check', 16)), h('span', null, text),
      action || h('span', { class: 'pts' }, pts));
    fill(tasks, 
      row(claimed, '로그인하고 포인트 받기', `+${s.login_bonus || 50}P`, claimed ? null : h('button', { class: 'btn small primary', onclick: async () => {
        try { const got = await claimLoginBonus(); await refreshPoints(); toast(got ? `+${got}P 받았어요!` : '오늘은 이미 받았어요'); drawAll(); } catch (e) { toast(friendlyError(e)); }
      } }, `+${s.login_bonus || 50}P 받기`)),
      row(false, '다른 사람의 글 열람하기 (글마다 1번, 하루 최대 ' + (s.daily_view_reward_cap || 10) + '개)', '글별 +α'),
      row(false, '친구 추천하기 (친구도 함께 받아요)', `+${s.referral_bonus || 200}P`),
      row(false, `광고 등록: ${(s.ad_cooldown_hours || 24) >= 48 ? '이틀' : '하루'}에 1번 무료, 추가 등록은 ${s.extra_post_cost || 100}P`, ''));
  }

  function drawAll() {
    fill(pointsEl, h('span', { class: 'coin' }, 'P'), fmtNum(state.profile.points));
    drawTasks();
  }

  const code = state.profile.referral_code;
  const shareUrl = `${state.config.APP_URL || location.origin + location.pathname}?ref=${code}`;
  const shareBtn = h('button', { class: 'btn primary block', onclick: async () => {
    const text = `모두의 광고에서 무료로 홍보해요! 추천코드 ${code} 를 입력하면 우리 둘 다 포인트를 받아요 🎁`;
    try { if (navigator.share) await navigator.share({ title: '모두의 광고', text, url: shareUrl }); else { await navigator.clipboard.writeText(`${text}\n${shareUrl}`); toast('초대 문구를 복사했어요'); } } catch { /* 취소 */ }
  } }, icon('share', 18), '친구에게 공유하기');

  add(root, 
    h('div', { class: 'topbar' }, h('div', { class: 'title' }, '혜택 / 포인트')),
    h('div', { class: 'hero-points' }, h('div', { class: 'muted' }, '내 포인트'), pointsEl,
      h('p', { class: 'small muted' }, '포인트로 광고를 올리고 아바타를 바꿀 수 있어요')),
    h('div', { class: 'pad' },
      h('h3', null, '포인트 모으기'), tasks,
      h('h3', { style: { margin: '22px 0 8px' } }, '친구 추천'),
      h('div', { class: 'card pad' }, h('p', { class: 'muted small', style: { marginBottom: '8px' } }, '내 추천코드'), h('div', { class: 'ref-code' }, code),
        h('p', { class: 'hint', style: { margin: '10px 0' } }, '지금까지 추천한 친구: ', refCount, '명'), shareBtn),
      h('h3', { style: { margin: '22px 0 4px' } }, '포인트 내역'), ledger),
    tabbar('rewards'));

  drawTasks();
  refreshPoints().then(drawAll).catch(() => {});
  referralCount().then((n) => { refCount.textContent = n; }).catch(() => { refCount.textContent = '-'; });
  listLedger().then((rows) => {
    fill(ledger, ...(rows.length ? rows.map((r) => h('div', { class: 'ledger-row' },
      h('span', null, REASON[r.reason] || '포인트', h('span', { class: 'muted small', style: { marginLeft: '8px' } }, timeAgo(r.created_at))),
      h('span', { class: r.delta >= 0 ? 'plus' : 'minus' }, `${r.delta >= 0 ? '+' : ''}${fmtNum(r.delta)}P`)))
      : [h('p', { class: 'muted small', style: { padding: '10px 0' } }, '아직 내역이 없어요.')]));
  }).catch(() => { ledger.textContent = ''; });
  return { el: root };
}
