// 글·댓글 속 주소를 눌러서 바로 열 수 있는 링크로 바꿔요.
//  - https://... / http://... / www.... 그리고 "naver.com", "blog.naver.com/abc", "shop.co.kr" 처럼 .com 등으로 끝나는 주소
//  - 링크는 http / https 만 만들어요 (javascript: 같은 위험한 주소는 절대 링크로 만들지 않아요)
//  - 글자는 항상 "글자"로만 넣어서(innerHTML 안 씀) 스크립트 심기(XSS)가 불가능해요
import { h } from './dom.js';

// 주소에 쓸 수 있는 글자 (한글이 나오면 거기서 주소가 끝나요: "naver.com입니다" → naver.com 만 링크)
const URL_CHARS = "[A-Za-z0-9\\-._~:/?#\\[\\]@!$&'()*+,;=%]";
const TLD = '(?:com|net|org|kr|co|io|me|info|biz|tv|cc|xyz|site|shop|store|link|app|dev|ai|edu|gov|ly|gl|be|online|blog|page)';
const RE = new RegExp(
  `(?:https?://${URL_CHARS}+)` +                                   // 1) http(s)://...
  `|(?:www\\.${URL_CHARS}+)` +                                     // 2) www....
  `|(?:(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\\.)+${TLD}(?![a-z0-9-])(?:[/:?#]${URL_CHARS}*)?)`,   // 3) 이름.com / 이름.co.kr (뒤에 /경로 가능)
  'gi');

/** 주소 끝에 붙은 문장부호(. , ! ? ) 등)를 떼어 내요 */
function trimEnd(u) {
  let s = u;
  for (;;) {
    const last = s.slice(-1);
    if (/[.,;:!?'"*]/.test(last)) { s = s.slice(0, -1); continue; }
    if (last === ')' && (s.match(/\(/g) || []).length < (s.match(/\)/g) || []).length) { s = s.slice(0, -1); continue; }
    if (last === ']' && (s.match(/\[/g) || []).length < (s.match(/\]/g) || []).length) { s = s.slice(0, -1); continue; }
    return s;
  }
}

/** 안전한 http/https 주소로 바꿔요. 안 되면 null */
export function toHref(text) {
  const raw = /^https?:\/\//i.test(text) ? text : `https://${text}`;
  try {
    const u = new URL(raw);
    return (u.protocol === 'http:' || u.protocol === 'https:') && u.hostname.includes('.') ? u.href : null;
  } catch { return null; }
}

/** 글자 → [글자, <a>, 글자 …] 배열 (h()/fill()/add() 의 자식으로 바로 넣을 수 있어요) */
export function linkify(text) {
  const src = String(text ?? '');
  const out = [];
  let last = 0;
  RE.lastIndex = 0;
  let m;
  while ((m = RE.exec(src))) {
    const start = m.index;
    const prev = start > 0 ? src[start - 1] : '';
    const isBare = !/^(https?:\/\/|www\.)/i.test(m[0]);
    // 이메일(abc@naver.com)이나 다른 글자 중간에 끼어 있는 경우는 링크로 만들지 않아요
    if (isBare && /[@A-Za-z0-9._-]/.test(prev)) continue;
    const shown = trimEnd(m[0]);
    const href = shown ? toHref(shown) : null;
    if (!href) continue;
    if (start > last) out.push(src.slice(last, start));
    out.push(h('a', { class: 'auto-link', href, target: '_blank', rel: 'noopener noreferrer nofollow ugc' }, shown));
    last = start + shown.length;
    RE.lastIndex = last;
  }
  if (last < src.length) out.push(src.slice(last));
  return out;
}
