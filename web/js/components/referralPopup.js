// 친구 추천 팝업 2종
//  ① maybeShowReferralPopup: 홈에 들어왔을 때 뜨는 안내. 조건: 마지막 노출로부터 7일 경과 + 앱 방문 3일 이상(날짜당 1번으로 셈) → 1번
//     (가입 축하 팝업도 "마지막 노출"로 쳐요)
//     "친구 추천하면 포인트 + (팝업 본 뒤 24시간 안에 가입한 친구 수만큼) 아바타 파츠 선물!"  (몇 번 보여 줬는지는 이 기기에만 기억해요 → 서버 비용 0)
//  ② showGiftPopup: 친구 추천이 성사돼서 서버가 실제로 지급한 아바타 파츠를 알려 주는 "선물 도착" 팝업
import { h, fmtNum, toast } from '../lib/dom.js';
import { state } from '../state.js';
import { go } from '../router.js';
import { shareLink } from '../lib/share.js';
import { avatarFull } from './avatarView.js';
import { ackGifts, getNextGift } from '../services/api.js';

const DAY = 24 * 3600 * 1000;
const GAP = 7 * DAY;       // 마지막으로 보여 준 뒤 이 기간(7일)이 지나야 다시 떠요
const MIN_VISITS = 3;      // 그리고 앱을 3일(날짜 기준, 하루 1번만 셈) 이상 열어야 해요
const SLOT_NAME = { hair: '머리', eyes: '눈', mouth: '입', top: '상의', bottom: '하의', shoes: '신발', head: '모자', face: '안경', neck: '목', hand: '손', back: '등' };

let decided = false;   // 앱을 켠 뒤 "뜰지 말지"는 한 번만 정해요 (홈을 오가도 반복 안 됨)

function openOverlay(card, label) {
  const close = () => { document.removeEventListener('keydown', onKey); overlay.remove(); };
  const onKey = (e) => { if (e.key === 'Escape') close(); };
  const overlay = h('div', { class: 'lucky-overlay', role: 'dialog', 'aria-modal': 'true', 'aria-label': label, onclick: (e) => { if (e.target === overlay) close(); } }, card(close));
  document.addEventListener('keydown', onKey);
  document.body.append(overlay);
  overlay.querySelector('.btn.primary')?.focus();
}

// 이 기기에만 기억해요 (서버 비용 0): 마지막 노출 시각 + 그 뒤 앱을 연 날짜 목록
const keyLast = (id) => `refpopup:${id}`;
const keyDays = (id) => `refvisits:${id}`;
const today = () => { const d = new Date(); return `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`; };
function readDays(id) {
  try { const v = JSON.parse(localStorage.getItem(keyDays(id)) || '[]'); return Array.isArray(v) ? v.slice(-10) : []; } catch { return []; }
}

/** 앱을 연 날을 기록해요 (같은 날 여러 번 열어도 1번). 홈에 들어올 때마다 불러 주세요 */
export function recordAppVisit() {
  const id = state.profile?.id;
  if (!id) return;
  const days = readDays(id);
  const t = today();
  if (days.includes(t)) return;
  days.push(t);
  try { localStorage.setItem(keyDays(id), JSON.stringify(days.slice(-10))); } catch { /* 저장이 막힌 기기면 무시 */ }
}

/** "방금 보여 줬다"고 기록 (마지막 노출 시각 = 지금, 방문 횟수는 0부터 다시) */
export function markReferralShown() {
  const id = state.profile?.id;
  if (!id) return;
  try {
    localStorage.setItem(keyLast(id), String(Date.now()));
    localStorage.setItem(keyDays(id), '[]');
  } catch { /* 무시 */ }
}

export function maybeShowReferralPopup() {
  const p = state.profile;
  if (decided || !p || p.is_admin) return;   // 관리자는 포인트가 무제한이라 보여 주지 않아요
  decided = true;
  let last = 0;
  try { last = Number(localStorage.getItem(keyLast(p.id))) || 0; } catch { /* 저장이 막힌 기기면 못 띄워요 */ }
  // 조건: 마지막 노출 시각으로부터 7일 경과 + 그 뒤 앱 방문 3일 이상 → 1번 노출
  if (Date.now() - last < GAP || readDays(p.id).length < MIN_VISITS) return;
  markReferralShown();

  const bonus = state.settings.referral_referrer_bonus ?? 1000;
  const newBonus = state.settings.referral_new_bonus ?? 500;
  const code = p.referral_code;
  const url = `${state.config.APP_URL || location.origin + location.pathname}?ref=${code}`;
  // 서버가 "지금 정해 준" 받을 아이템 (이 팝업을 본 뒤 24시간 안에 친구가 가입하면 실제로 지급돼요)
  const AS = window.AvatarSystem;
  const slot = h('div', { class: 'gift-preview', style: { textAlign: 'center', margin: '0 0 10px' } });
  getNextGift().then((id) => {
    const it = id && AS?.CATALOG?.find((i) => i.id === id);
    if (!it || !slot.isConnected) return;
    const preview = { ...(p.avatar || {}), [it.slot]: it.id };
    slot.replaceChildren(
      h('div', { style: { fontSize: '22px', fontWeight: 900, color: '#e5484d', lineHeight: 1.25, margin: '0 0 8px' } }, '⏰ 이 팝업을 본 뒤 24시간 안에', h('br'), '친구가 가입할 때마다!'),
      h('div', { class: 'lucky-face' }, avatarFull(preview, 110, '#fff4d6')),
      h('p', { class: 'lucky-desc', style: { color: '#c47a00', fontWeight: 900, margin: '6px 0 0' } }, `🎁 첫 선물: ${SLOT_NAME[it.slot] || ''} · ${it.name}`),
      h('p', { class: 'hint', style: { margin: '4px 0 0' } }, '24시간 안에 가입한 친구 수만큼 아이템을 드려요 (코드로 가입해도 같아요). 24시간이 지나서 가입하면 아이템은 없어요. 포인트는 친구가 올 때마다 항상 드려요.'));
  }).catch(() => {});
  openOverlay((close) => h('div', { class: 'lucky-card' },
    h('div', { class: 'lucky-title' }, '친구 추천하고 선물 받아요! 🎁'),
    h('div', { class: 'lucky-amount' }, `+${fmtNum(bonus)}P`),
    h('div', { class: 'lucky-lines' },
      h('p', { class: 'lucky-desc' }, '친구가 내 추천코드로 가입해서 프로필을 완성하거나 첫 광고를 올릴 때마다 드려요.')),
    slot,
    h('p', { class: 'hint', style: { margin: '0 0 14px' } }, `가입한 친구도 ${fmtNum(newBonus)}P를 받아요.`),
    h('div', { class: 'row gap' },
      h('button', { class: 'btn ghost grow', onclick: close }, '나중에'),
      h('button', { class: 'btn primary grow', onclick: async () => {
        await shareLink({ title: '참말로유', url, text: `참말로유에서 무료로 홍보해요! 추천코드 ${code} 를 입력하고 가입하면 ${fmtNum(newBonus)}P를 받아요 🎁` });
        close();
      } }, '공유하기')),
    // 링크 대신 코드로 가입해도 똑같은 혜택이에요 (가입 화면의 "추천코드" 칸에 입력)
    h('div', { class: 'ref-code-box' },
      h('small', null, '내 추천코드'),
      h('b', { class: 'ref-code' }, code),
      h('button', { class: 'btn small ghost', onclick: async () => {
        try { await navigator.clipboard.writeText(code); toast('추천코드를 복사했어요'); } catch { toast(`추천코드: ${code}`); }
      } }, '복사')),
    h('p', { class: 'hint', style: { margin: '6px 0 0' } }, '친구가 링크 대신 이 코드를 가입 화면에 입력해도 똑같은 혜택을 받아요.')), '친구 추천 혜택 안내');
}

/** 서버가 지급해 둔 선물(아바타 파츠 id 목록)을 알려 줘요. 보여 주는 즉시 "알림 완료" 처리해서 다시 안 떠요 */
export function showGiftPopup(ids) {
  const AS = window.AvatarSystem;
  const items = (ids || []).map((id) => AS?.CATALOG?.find((i) => i.id === id)).filter(Boolean);
  if (state.profile) state.profile.pending_gifts = [];
  ackGifts().catch(() => {});
  if (!items.length) return;
  const first = items[0];
  const preview = { ...(state.profile?.avatar || {}), [first.slot]: first.id };   // 내 아바타에 새 파츠를 입힌 모습
  openOverlay((close) => h('div', { class: 'lucky-card' },
    h('div', { class: 'lucky-title' }, '선물이 도착했어요! 🎁'),
    h('div', { class: 'lucky-face' }, avatarFull(preview, 130, '#fff4d6')),
    h('div', { class: 'lucky-lines' },
      h('p', { class: 'lucky-desc' }, '선물로 아바타 파츠를 받았어요 🎁'),
      ...items.map((it) => h('p', { class: 'lucky-desc', style: { color: '#c47a00', fontWeight: 900 } }, `${SLOT_NAME[it.slot] || ''} · ${it.name}`))),
    h('div', { class: 'row gap' },
      h('button', { class: 'btn ghost grow', onclick: close }, '닫기'),
      h('button', { class: 'btn primary grow', onclick: () => { close(); go('/avatar'); } }, '아바타 꾸미기'))), '아바타 파츠 선물');
}
