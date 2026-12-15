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
