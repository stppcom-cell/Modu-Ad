// 포인트 안내 조각들: 300P 목표 진행바 / 곧 사라지는 포인트 / 보유 한도 안내
import { h, fmtNum } from '../lib/dom.js';
import { go } from '../router.js';

/** 광고 1개(기본 300P)를 올리기까지 얼마나 모았는지 보여주는 진행바 */
export function goalBar(points, goal, { unlimited = false } = {}) {
  if (unlimited) return h('div', { class: 'goal ok' }, h('div', { class: 'goal-text' }, h('b', null, '관리자 계정'), h('span', null, '포인트 없이 광고를 올릴 수 있어요')));
  const pts = Math.max(0, points || 0);
  const pct = Math.min(100, Math.round((pts / goal) * 100));
  const left = Math.max(goal - pts, 0);
  return h('div', { class: `goal ${left === 0 ? 'ok' : ''}`, role: 'group', 'aria-label': '광고 등록 목표 포인트' },
    h('div', { class: 'goal-text' },
      h('b', null, left === 0 ? `${fmtNum(goal)}P 모았어요! 지금 광고를 올릴 수 있어요 🎉` : `광고 1개까지 ${fmtNum(left)}P 남았어요`),
      h('span', null, `${fmtNum(pts)} / ${fmtNum(goal)}P`)),
    h('div', { class: 'goal-track', role: 'progressbar', 'aria-valuemin': 0, 'aria-valuemax': goal, 'aria-valuenow': Math.min(pts, goal) },
      h('div', { class: 'goal-fill', style: { width: `${pct}%` } })));
}

const fmtDate = (iso) => {
  const d = new Date(iso);
  return `${d.getMonth() + 1}월 ${d.getDate()}일`;
};

/** 서버가 알려 준 포인트 상태(get_point_status)로 안내 문구 만들기: 소멸 임박 / 한도 도달 */
export function pointNudges(status, { showCompose = true } = {}) {
  const out = [];
  if (!status) return out;
  if (status.expiring > 0) {
    out.push(h('div', { class: 'nudge warn' },
      h('b', null, `⏰ ${fmtNum(status.expiring)}P가 ${status.expiring_at ? fmtDate(status.expiring_at) + '까지' : '곧'} 사라져요`),
      h('span', null, '적립 후 14일이 지나면 소멸돼요. 광고 등록·끌어올리기에 쓰면 곧 사라질 포인트부터 먼저 사용돼요.'),
      showCompose ? h('button', { class: 'btn small primary', onclick: () => go('/compose') }, '광고 올리러 가기') : ''));
  }
  if (status.at_cap) {
    out.push(h('div', { class: 'nudge' },
      h('b', null, `🎯 포인트가 가득 찼어요 (최대 ${fmtNum(status.cap)}P)`),
      h('span', null, '더 받을 수 없어요. 광고를 올리거나 끌어올려서 포인트를 쓰면 다시 모을 수 있어요!'),
      showCompose ? h('button', { class: 'btn small primary', onclick: () => go('/compose') }, '포인트 쓰러 가기') : ''));
  }
  return out;
}
