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
    const base = state.settings.login_bonus || 10;
    fill(el,
      h('div', { class: 'attend-text' },
        h('b', null, done ? '오늘 출석체크 완료! ✅' : '📅 오늘의 출석체크'),
        h('span', null, done ? `${currentStreak()}일 연속 출석 중 · 내일 또 만나요` : `누르면 +${base}P! 작은 확률로 30P, 아주 드물게 100P!`)),
      h('button', { class: 'btn primary small', disabled: done || busy, onclick: async () => {
        busy = true; draw();
        try { const r = await claimAndShow(); if (!r?.claimed) toast('오늘은 이미 출석했어요'); onDone?.(); }
        catch (e) { toast(friendlyError(e)); }
        busy = false; draw();
      } }, done ? '출석 완료' : '출석체크'));
  }
  draw();
  return { el, redraw: draw };
}
