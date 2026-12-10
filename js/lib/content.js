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
