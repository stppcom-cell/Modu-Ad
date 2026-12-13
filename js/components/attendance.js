// 출석체크 버튼 카드: 하루 1번 눌러서 포인트 받기. 지급과 추첨은 서버가 해요.
import { h, fill, toast, icon } from '../lib/dom.js';
import { state } from '../state.js';
import { claimAndShow } from '../services/loginReward.js';
import { friendlyError } from '../lib/errors.js';
import { kstToday, currentStreak } from '../lib/points.js';

export function attendanceCard(onDone) {
  const el = h('div', { class: 'attend' });
  let busy = false;
  function draw() {
    const done = state.profile.last_login_bonus === kstToday();
    const base = state.settings.login_bonus || 50;
    const days = state.settings.streak_days || 7;
    const sbonus = state.settings.streak_bonus || 60;
    const streak = currentStreak();
    // 7일 연속 점: 이어서 출석한 날 수만큼 채워져요 (7일을 채우면 보너스, 다음 날 다시 처음부터)
    const filled = streak === 0 ? 0 : (streak % days === 0 ? (done ? days : 0) : streak % days);
    const dots = h('div', { class: 'att-dots', role: 'img', 'aria-label': `${days}일 연속 출석 ${filled}일 달성` },
      Array.from({ length: days }, (_, i) => {
        const last = i === days - 1;
        const cls = [i < filled ? 'on' : '', last ? 'gift' : '', !done && i === filled ? 'next' : ''].filter(Boolean).join(' ');
        return h('i', { class: cls }, last ? '🎁' : (i < filled ? icon('check', 14) : String(i + 1)));
      }));
    fill(el,
      h('div', { class: 'attend-top' },
        h('span', { class: 'att-badge' + (done ? ' done' : '') }, icon(done ? 'check' : 'calendar', 20)),
        h('div', { class: 'attend-text' },
          h('b', null, done ? '오늘 출석 완료!' : '오늘의 출석체크'),
          h('span', null, done ? `${streak}일 연속 출석 중 · 내일 또 만나요` : `기본 ${base}P · 드문 확률로 70P · 아주 드문 확률로 100P`)),
        h('button', { class: 'btn primary small att-btn', disabled: done || busy, onclick: async () => {
          busy = true; draw();
          try { const r = await claimAndShow(); if (!r?.claimed) toast('오늘은 이미 출석했어요'); onDone?.(); }
          catch (e) { toast(friendlyError(e)); }
          busy = false; draw();
        } }, done ? '출석 완료' : '출석체크')),
      h('div', { class: 'att-track' },
        dots,
        h('div', { class: 'att-note' }, `${days}일 연속 출석하면 `, h('b', null, `보너스 +${sbonus}P`), ` · ${filled}/${days}일`)));
  }
  draw();
  return { el, redraw: draw };
}
