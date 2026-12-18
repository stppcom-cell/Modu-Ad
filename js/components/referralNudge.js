// 홈의 "무료 광고 등록하기" 아래에 가끔 나오는 친구 추천 혜택 안내 카드
//  ① 새로 가입한 회원: 가입 후 14일 안에 최대 3번 (한 번 보여 준 뒤 6시간 이상 지나서 다시)
//  ② 광고를 5개 이상 올린 회원: 가끔 (3일에 한 번 정도, 열 때마다 50% 확률)
// 몇 번 보여 줬는지는 이 기기(브라우저)에만 기억해요. 서버에는 아무것도 저장하지 않아서 비용이 들지 않아요.
// 관리자는 포인트가 무제한이라 보여 주지 않아요.
import { h, icon } from '../lib/dom.js';
import { state } from '../state.js';
import { myPostCount } from '../services/api.js';
import { shareLink } from '../lib/share.js';

const HOUR = 3600 * 1000;
const DAY = 24 * HOUR;
const NEW_USER_DAYS = 14;     // 가입 후 이 기간 안에서만 "새 회원" 안내
const NEW_USER_MAX = 3;       // 새 회원 안내 최대 횟수
const NEW_USER_GAP = 6 * HOUR;
const POST_MIN = 5;           // 광고 몇 개부터 "가끔" 안내할지
const POST_GAP = 3 * DAY;
const POST_CHANCE = 0.5;

let shownNow = null;   // 이번에 앱을 켠 동안 보여 주는 중인 카드 (홈으로 돌아와도 같은 카드를 다시 보여 줘요. 횟수는 늘리지 않아요)

const keyOf = () => `refnudge:${state.profile.id}`;
function load() { try { return JSON.parse(localStorage.getItem(keyOf())) || {}; } catch { return {}; } }
function save(v) { try { localStorage.setItem(keyOf(), JSON.stringify(v)); } catch { /* 저장이 막힌 기기면 그냥 건너뛰어요 */ } }

/** 어떤 안내를 보여 줄지 정해요: 'new' | 'post' | null */
async function decide() {
  const p = state.profile;
  if (!p || p.is_admin) return null;
  const now = Date.now();
  const rec = load();
  const age = now - new Date(p.created_at || now).getTime();
  if (age <= NEW_USER_DAYS * DAY && (rec.n || 0) < NEW_USER_MAX) {
    return now - (rec.t || 0) >= NEW_USER_GAP ? 'new' : null;
  }
  if (now - (rec.p || 0) < POST_GAP || Math.random() >= POST_CHANCE) return null;
  try { return (await myPostCount()) >= POST_MIN ? 'post' : null; } catch { return null; }
}

function record(mode) {
  const rec = load();
  const now = Date.now();
  if (mode === 'new') { rec.n = (rec.n || 0) + 1; rec.t = now; } else { rec.p = now; }
  save(rec);
}

function bonuses() {   // 설정값은 앱을 켤 때 이미 받아 와서 서버를 또 부르지 않아요
  return { ref: state.settings.referral_referrer_bonus || 1000, nu: state.settings.referral_new_bonus || 500 };
}

function card(mode, b, onClose) {
  const code = state.profile.referral_code;
  const url = `${state.config.APP_URL || location.origin + location.pathname}?ref=${code}`;
  const title = mode === 'new' ? '🎁 친구 추천하고 포인트 받으세요!' : '🎉 광고 척척 올리시네요! 친구도 초대해 보세요';
  const desc = mode === 'new'
    ? `내 추천코드로 가입한 친구는 +${b.nu}P, 친구가 프로필을 완성하거나 첫 광고를 올리면 나는 +${b.ref}P! (추천 팝업을 본 뒤 24시간 안에 가입한 친구 수만큼 아바타 파츠 선물도!)`
    : `친구가 내 추천코드로 가입해서 첫 광고를 올리면 나는 +${b.ref}P, 친구는 +${b.nu}P를 받아요. (추천 팝업을 본 뒤 24시간 안에 가입한 친구 수만큼 아바타 파츠 선물도!)`;
  return h('section', { class: 'ref-nudge', role: 'region', 'aria-label': '친구 추천 혜택' },
    h('button', { class: 'rn-x', 'aria-label': '닫기', onclick: onClose }, '✕'),
    h('b', { class: 'rn-t' }, title),
    h('p', { class: 'rn-d' }, desc),
    h('button', { class: 'rn-btn', onclick: () => shareLink({ title: '참말로유', url,
      text: `참말로유에서 무료로 홍보해요! 추천코드 ${code} 를 입력하고 가입하면 ${b.nu}P를 받아요 🎁` }) }, icon('share', 16), '친구에게 공유하기'));
}

/** 홈에 끼워 넣을 빈 칸을 돌려주고, 보여 줄 차례면 비동기로 카드를 채워요 (아니면 빈 칸 그대로 → 화면에 안 보여요) */
export function referralNudge() {
  const slot = h('div', { class: 'ref-nudge-slot' });
  if (!state.profile) return slot;
  const close = () => { shownNow = null; slot.replaceChildren(); };
  (async () => {
    if (shownNow && shownNow.uid !== state.profile.id) shownNow = null;   // 다른 계정으로 바꿨으면 초기화
    if (shownNow) { slot.append(card(shownNow.mode, shownNow.b, close)); return; }
    const mode = await decide();
    if (!mode) return;
    const b = bonuses();
    record(mode);
    shownNow = { mode, b, uid: state.profile.id };
    slot.append(card(mode, b, close));
  })().catch(() => {});
  return slot;
}
