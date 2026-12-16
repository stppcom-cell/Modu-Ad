// 글 "제목"과 "본문" 나누기. 서버에는 content 한 칸만 있어서, 첫 줄을 제목으로 써요.
// (새 칸을 만들지 않으니 DB 를 바꿀 필요가 없고, 예전 글도 그대로 보여요)
export const TITLE_MAX = 40;
export const BODY_MAX = 1900;

export function joinPost(title, body) {
  const t = String(title || '').replace(/\s+/g, ' ').trim().slice(0, TITLE_MAX);
  const b = String(body || '').trim();
  return b ? `${t}\n${b}` : t;
}

export function splitPost(content) {
  const text = String(content || '').trim();
  const i = text.indexOf('\n');
  if (i === -1) return { title: text.length > 60 ? `${text.slice(0, 60)}…` : text, body: text.length > 60 ? text : '' };
  return { title: text.slice(0, i).trim(), body: text.slice(i + 1).trim() };
}

// 위치 입력칸 아래에 보여줄 안내 (글 쓰기 / 글 수정 공통). 지도 검색은 글자를 그대로 검색하기 때문에 정확해야 찾아져요.
export const PLACE_HINT = '📍 지도에서 검색되려면 정확한 주소(도로명·지번)나 정확한 상호·건물 이름을 적어 주세요. 예) 부산 동래구 여고북로 188 (층·호수는 빼고 쓰면 더 잘 찾아요)';

// 연락처(선택): 전화번호 또는 카카오톡 ID 등. 최대 30자, 로그인한 회원에게만 보여요.
export const CONTACT_MAX = 30;
export const CONTACT_HINT = '전화번호나 카카오톡 ID 등을 적어 두면 관심 있는 사람이 바로 연락할 수 있어요. 글을 보는 로그인 회원에게 공개돼요. (선택)';
/** 전화번호처럼 생겼으면 tel: 주소를 돌려줘요 (아니면 null → 그냥 글자로만 보여줘요) */
export function telHref(v) {
  const t = String(v || '').trim();
  return /^[+]?[0-9][0-9\-\s()]{6,}$/.test(t) ? `tel:${t.replace(/[^0-9+]/g, '')}` : null;
}

// 연락처 입력은 개인정보처리방침 공지(12/15) 후 7일이 지난 시행일부터 열려요. (한국 시간 기준 날짜. 앞당기거나 미루려면 이 날짜만 바꾸세요)
export const CONTACT_START = '2026-12-23';
export const contactEnabled = () => new Date(Date.now() + 9 * 3600e3).toISOString().slice(0, 10) >= CONTACT_START;

export const CONTACT_LOCK_NOTE = `📞 전화번호(연락처) 입력은 ${CONTACT_START.slice(5, 7).replace(/^0/, '')}월 ${CONTACT_START.slice(8).replace(/^0/, '')}일부터 열려요. (개인정보처리방침 변경 7일 사전 공지 기간)`;
