// 아바타 그림 보여주기 (프로필, 댓글, 글 카드, 마이 화면 등 모든 곳에서 같이 써요)
// 그림은 아바타 팩(js/avatar/avatar-widget.js)이 그려 줘요. 이 파일은 그 그림을 상자 크기에 맞춰 넣기만 해요.
// 얼굴만 자르지 않고 머리부터 신발까지 전체가 보여요.
import { h } from '../lib/dom.js';
import { avatarPhoto } from './avatarCanvas.js';

function figure(av, boxW, boxH, bg) {
  const AS = window.AvatarSystem;
  if (!AS) return h('span');
  // 팩이 값을 검사(clean)한 뒤 만든 그림이라 안전해요. 칸 전체를 채우는 사진으로 만들어요
  return avatarPhoto(AS.render(av || {}, Math.round(Math.min(boxW, boxH / 1.35))), boxW, boxH, bg);
}

/** 작은 아바타 칸 (글 카드, 댓글, 프로필 등). size = 한 변 길이(px). 전신이 보여요 */
export function avatarBadge(av, size = 44, bg = '#d8e5f4') {
  const wrap = h('span', { class: 'avatar-wrap avatar-body', style: { width: `${size}px`, height: `${size}px`, background: bg, position: 'relative', borderRadius: '24%' } });
  wrap.append(figure(av, size, size, bg));
  return wrap;
}

/** 큰 전신 아바타 (마이 화면, 축하 팝업, 프로필 보기). width = 가로(px) */
export function avatarFull(av, width = 150, bg = '#d8e5f4') {
  const H = width * 1.35;
  const wrap = h('span', { class: 'avatar-full', style: { position: 'relative', display: 'inline-block', width: `${width}px`, height: `${H}px`, background: bg, borderRadius: '24px' } });
  wrap.append(figure(av, width, H, bg));
  return wrap;
}
