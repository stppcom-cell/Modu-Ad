// 사진 고르기 상자 (글 쓰기 + 글 수정에서 같이 써요): 추가 · 삭제 · ◀ ▶ 로 순서 바꾸기 (맨 앞이 대표 사진)
// items: [{ path }]  이미 올라간 사진  /  [{ file, url }]  새로 고른 사진
import { h, fill, icon, toast } from '../lib/dom.js';
import { previewUrl } from '../lib/image.js';

export function photoManager(initial = [], { max = 5, thumbOf = (p) => p } = {}) {
  let items = initial.map((it) => ({ ...it, url: it.url || (it.path ? thumbOf(it.path) : '') }));
  const box = h('div');
  const input = h('input', { type: 'file', accept: 'image/*', multiple: true, class: 'hidden' });
  input.addEventListener('change', () => {
    const picked = [...input.files].filter((f) => f.type.startsWith('image/'));
    const room = max - items.length;
    if (picked.length > room) toast(`사진은 최대 ${max}장까지예요`);
    picked.slice(0, room).forEach((f) => items.push({ file: f, url: previewUrl(f) }));
    input.value = '';
    draw();
  });
  const move = (i, d) => { [items[i], items[i + d]] = [items[i + d], items[i]]; draw(); };
  const remove = (i) => { if (items[i].file) URL.revokeObjectURL(items[i].url); items.splice(i, 1); draw(); };

  function draw() {
    if (!items.length) {
      fill(box, h('button', { type: 'button', class: 'photo-drop', onclick: () => input.click() },
        icon('camera', 34), '사진을 업로드하세요', h('small', null, `최대 ${max}장까지 · 자동으로 용량을 줄여 올려요`)), input);
      return;
    }
    fill(box,
      h('div', { class: 'thumbs reorder' },
        ...items.map((p, i) => h('div', { class: `thumb ${i === 0 ? 'first' : ''}` },
          h('img', { src: p.url, alt: `사진 ${i + 1}` }),
          h('button', { type: 'button', 'aria-label': '사진 삭제', class: 'rm', onclick: () => remove(i) }, icon('close', 14)),
          h('div', { class: 'mv' },
            h('button', { type: 'button', 'aria-label': '앞으로', disabled: i === 0, onclick: () => move(i, -1) }, '◀'),
            h('button', { type: 'button', 'aria-label': '뒤로', disabled: i === items.length - 1, onclick: () => move(i, 1) }, '▶')))),
        items.length < max ? h('button', { type: 'button', class: 'add-photo', 'aria-label': '사진 추가', onclick: () => input.click() }, icon('plus', 28)) : ''),
      h('p', { class: 'hint', style: { marginTop: '6px' } }, '◀ ▶ 로 순서를 바꿔요. 맨 앞 사진이 대표 사진이에요.'), input);
  }
  draw();
  return { el: box, items: () => items.map((x) => ({ ...x })), revoke: () => items.forEach((x) => x.file && URL.revokeObjectURL(x.url)) };
}
