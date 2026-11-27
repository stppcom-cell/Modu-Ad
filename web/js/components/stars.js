// 별 5개 평점 선택기 (글쓴이가 "열람 보상 단계"를 정할 때 사용)
import { h, add, fill, icon } from '../lib/dom.js';

export function starSelector(value, onChange) {
  const wrap = h('div', { class: 'star-row', role: 'radiogroup', 'aria-label': '열람 보상 단계' });
  const draw = () => {
    fill(wrap, ...[1, 2, 3, 4, 5].map((n) => h('button', {
      type: 'button', class: n <= value ? 'on' : '', 'aria-label': `${n}단계`, role: 'radio', 'aria-checked': n === value,
      onclick: () => { value = value === n ? 0 : n; onChange(value); draw(); },
    }, icon('star', 30))));
  };
  draw();
  return wrap;
}
