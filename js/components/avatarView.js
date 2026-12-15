// 아바타 그림 보여주기 (프로필, 댓글, 글 카드, 마이 화면 등 모든 곳에서 같이 써요)
// 그림은 아바타 팩(js/avatar/avatar-widget.js)이 그려 줘요. 이 파일은 그 그림을 동그라미에 맞춰 넣기만 해요.
import { h } from '../lib/dom.js';

/** 동그란 얼굴 아바타 (av = 저장된 아바타. 비어 있어도 기본 모양으로 나와요) */
export function avatarBadge(av, size = 44, bg = '#d8e5f4') {
  const wrap = h('span', { class: 'avatar-wrap', style: { width: `${size}px`, height: `${size}px`, background: bg, position: 'relative' } });
  const AS = window.AvatarSystem;
  if (!AS) return wrap;
  // 전신 그림을 크게 그려서 얼굴 쪽만 동그라미 안에 보이게 해요
  const W = size * 1.7;
  const inner = h('span', { style: { position: 'absolute', display: 'block', width: `${W}px`, height: `${W * 1.35}px`, left: `${(size - W) / 2}px`, top: `${size / 2 - W * 0.5}px` } });
  inner.innerHTML = AS.render(av || {}, W);   // 팩이 값을 검사(clean)한 뒤 만든 그림이라 안전해요
  wrap.append(inner);
  return wrap;
}
