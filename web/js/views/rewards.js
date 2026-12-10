// 혜택/포인트: 내 포인트, 오늘의 미션, 친구 추천, 포인트 내역
import { h, add, fill, icon, toast, fmtNum, timeAgo } from '../lib/dom.js';
import { state } from '../state.js';
import { listLedger, referralCount, getPointStatus } from '../services/api.js';
import { claimAndShow } from '../services/loginReward.js';
import { refreshPoints } from '../services/auth.js';
import { tabbar } from '../components/tabbar.js';
import { goalBar, pointNudges } from '../components/pointGoal.js';
import { go } from '../router.js';
import { friendlyError } from '../lib/errors.js';
import { attendanceCard } from '../components/attendance.js';
import { shareLink } from '../lib/share.js';
import { kstToday, currentStreak } from '../lib/points.js';

const REASON = {
  login_bonus: '출석체크', referral_referrer: '친구 추천 보상', referral_welcome: '추천 가입 보상',
  view_reward: '글 열람 보상', view_click: '글 열람 포인트', profile_bonus: '프로필 완성 보너스', bump_cost: '끌어올리기', avatar_change: '아바타 변경', extra_post: '광고 등록',
  signup_bonus: '가입 축하 포인트', login_streak: '연속 출석 보너스', login_lucky: '🎲 출석 당첨 보너스', post_cost: '광고 등록', admin_grant: '🎁 관리자 지급', point_expired: '⏰ 기간 만료로 소멸', carryover: '기존 포인트 이월(14일 뒤부터 소멸)',
};

export async function render() {
  const s = state.settings;
  const root = h('main', { class: 'page' });
  const pointsEl = h('div', { class: 'num' }, h('span', { class: 'coin' }, 'P'), state.profile.is_admin ? '무제한' : fmtNum(state.profile.points));
  const tasks = h('div');
  const attend = attendanceCard(() => drawAll());
  const ledger = h('div', null, h('div', { class: 'skeleton', style: { height: '80px' } }));
  const refCount = h('span', null, '…');
  const goalEl = h('div');
  const nudgeEl = h('div');

  function drawTasks() {
    const claimed = state.profile.last_login_bonus === kstToday();
    const days = s.streak_days || 7;
    const streak = currentStreak();
    const cyc = streak === 0 ? 0 : ((streak - 1) % days) + 1;
    const row = (done, title, pts, action, sub) => h('div', { class: 'task' },
      h('span', { class: `ok ${done ? '' : 'off'}` }, icon('check', 16)),
      h('div', { class: 'grow' }, title, sub || null),
      action || h('span', { class: 'pts' }, pts));
    fill(tasks,
      row(true, `가입 선물 +${s.signup_bonus || 200}P`, '', h('span', { class: 'pts' }, '가입 때 1번')),
      row((state.profile.interests || []).length > 0, `프로필 완성 +${s.profile_bonus || 100}P`, '', h('span', { class: 'pts' }, (state.profile.interests || []).length ? '완료 ✓' : '관심분야를 골라요'),
        h('small', null, '마이 → 프로필 수정에서 관심분야를 1개 이상 고르면 1번 지급')),
      row(claimed, `출석체크 +${s.login_bonus || 50}P`, '', h('span', { class: 'pts' }, claimed ? '완료 ✓' : '버튼을 눌러요 ☝️')),
      row(cyc === days && claimed, `${days}일 연속 출석 보너스`, `+${s.streak_bonus || 60}P`, null,
        h('div', { class: 'streak' }, Array.from({ length: days }, (_, i) => h('i', { class: i + 1 <= cyc ? 'on' : (i + 1 === days ? 'gift' : '') }, i + 1 === days ? '🎁' : String(i + 1))))),
      row(false, '다른 사람의 글 열람하기', `+${s.view_click_reward || 4}P`, null, h('small', null, `글 안의 "포인트 받기" 버튼 · 글마다 1번 · 하루 최대 ${s.view_click_daily_cap || 20}P`)),
      row(false, '친구 추천하기', `+${s.referral_referrer_bonus || 1000}P`, null, h('small', null, `친구가 프로필을 완성하거나 첫 광고를 올리면 나 ${s.referral_referrer_bonus || 1000}P · 추천코드로 가입한 친구 ${s.referral_new_bonus || 500}P`)),
      row(false, `광고 1개 등록 시 ${s.post_cost ?? 300}P 사용`, '', null, h('small', null, `끌어올리기 ${s.bump_cost ?? 150}P (24시간에 1번, 맨 위 노출) · 이미 올린 글 수정은 무료`)),
      row(false, `포인트 유효기간 ${s.point_expire_days || 14}일 · 최대 ${fmtNum(s.point_cap || 1500)}P`, '', null, h('small', null, '적립 후 14일이 지나면 사라지고, 곧 사라질 포인트부터 먼저 써요. 1,500P가 넘게는 모을 수 없어요.')));
  }

  function drawGoal() {
    fill(goalEl, goalBar(state.profile.points, s.post_cost ?? 300, { unlimited: !!state.profile.is_admin }));
  }

  function drawAll() {
    fill(pointsEl, h('span', { class: 'coin' }, 'P'), state.profile.is_admin ? '무제한' : fmtNum(state.profile.points));
    attend.redraw();
    drawTasks();
    drawGoal();
  }

  const code = state.profile.referral_code;
  const shareUrl = `${state.config.APP_URL || location.origin + location.pathname}?ref=${code}`;
  const shareBtn = h('button', { class: 'btn primary block', onclick: async () => {
    const text = `참말로유에서 무료로 홍보해요! 추천코드 ${code} 를 입력하고 가입하면 ${s.referral_new_bonus || 500}P를 받아요 🎁`;
    await shareLink({ title: '참말로유', text, url: shareUrl });
  } }, icon('share', 18), '친구에게 공유하기');

  add(root, 
    h('div', { class: 'topbar row gap' }, h('button', { class: 'icon-btn', 'aria-label': '홈으로', onclick: () => go('/home') }, icon('home', 24)), h('div', { class: 'title' }, '포인트')),
    h('div', { class: 'hero-points' }, h('div', { class: 'muted' }, '내 포인트'), pointsEl,
      h('p', { class: 'small muted' }, `포인트로 광고를 올리고(1개 ${s.post_cost ?? 300}P) 끌어올릴 수(${s.bump_cost ?? 150}P) 있어요`)),
    h('div', { style: { padding: '0 16px' } }, goalEl, nudgeEl),
    h('div', { style: { padding: '0 16px' } }, attend.el),
    h('div', { class: 'pad' },
      h('h3', null, '포인트 모으기'), tasks,
      h('h3', { style: { margin: '22px 0 8px' } }, '친구 추천'),
      h('div', { class: 'card pad' }, h('p', { class: 'muted small', style: { marginBottom: '8px' } }, '내 추천코드'), h('div', { class: 'ref-code' }, code),
        h('p', { class: 'hint', style: { margin: '10px 0' } }, '지금까지 추천한 친구: ', refCount, '명'), shareBtn),
      h('h3', { style: { margin: '22px 0 4px' } }, '포인트 내역'), ledger),
    tabbar('rewards'));

  drawTasks(); drawGoal();
  refreshPoints().then(drawAll).catch(() => {});
  getPointStatus().then((st) => fill(nudgeEl, ...pointNudges(st))).catch(() => {});
  referralCount().then((n) => { refCount.textContent = n; }).catch(() => { refCount.textContent = '-'; });
  listLedger().then((rows) => {
    fill(ledger, ...(rows.length ? rows.map((r) => h('div', { class: 'ledger-row' },
      h('span', null, REASON[r.reason] || '포인트', h('span', { class: 'muted small', style: { marginLeft: '8px' } }, timeAgo(r.created_at))),
      h('span', { class: r.delta >= 0 ? 'plus' : 'minus' }, `${r.delta >= 0 ? '+' : ''}${fmtNum(r.delta)}P`)))
      : [h('p', { class: 'muted small', style: { padding: '10px 0' } }, '아직 내역이 없어요.')]));
  }).catch(() => { ledger.textContent = ''; });
  return { el: root };
}
