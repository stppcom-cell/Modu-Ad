// 지역 고르기: 시/도 → 구/군 → 동 (당근처럼 동네 단위까지)
import { h, add, fill, openSheet, clear } from '../lib/dom.js';
import { loadRegions, regionChildren, getRegion, regionFull } from '../lib/regions.js';

/**
 * @param {{value?: string, minLevel?: 1|2|3, title?: string, allowAll?: boolean, allowNationwide?: boolean}} opts
 *  allowNationwide: 글쓰기에서 "전국(모든 지역에 노출)" 버튼을 보여 줘요 → 'ALL' 을 돌려줘요
 *  minLevel: 2 = 구/군까지 선택해야 확인 가능, 1 = 시/도만 골라도 됨(필터용)
 * @returns Promise<string|null|undefined> 선택한 지역 코드 (null = 전체/내 지역 해제, undefined = 취소)
 */
export async function pickRegion({ value, minLevel = 2, title = '지역 선택', allowAll = false, allowNationwide = false } = {}) {
  await loadRegions();
  return new Promise((resolve) => {
    const cur = getRegion(value);
    let sido = cur ? (cur.level === 1 ? cur.code : cur.level === 2 ? cur.parent : getRegion(cur.parent)?.parent) : null;
    let gu = cur ? (cur.level === 2 ? cur.code : cur.level === 3 ? cur.parent : null) : null;
    let dong = cur?.level === 3 ? cur.code : null;
    let result;

    const cols = h('div', { class: 'region-cols' });
    const summary = h('p', { class: 'hint', style: { margin: '10px 0' } });
    const okBtn = h('button', { class: 'btn primary block', onclick: () => { result = dong || gu || sido; ctl.close(); } }, '이 지역으로 선택');

    // allItem: 맨 위에 "전체" 버튼 ({label, selected, onPick})
    const col = (items, selected, onPick, emptyText, allItem) => h('div', { class: 'region-col' },
      allItem ? h('button', { class: `all ${allItem.selected ? 'sel' : ''}`, onclick: allItem.onPick }, allItem.label) : '',
      items.length ? items.map((r) => h('button', { class: r.code === selected ? 'sel' : '', onclick: () => onPick(r.code) }, r.name))
        : h('div', { class: 'empty' }, emptyText));

    function draw() {
      clear(cols);
      add(cols, 
        col(regionChildren(null), sido, (c) => { sido = c; gu = null; dong = null; draw(); }, ''),
        col(sido ? regionChildren(sido) : [], gu, (c) => { gu = c; dong = null; draw(); }, '시/도를 먼저 골라 주세요',
          // "시 전체": 글 보기 필터(minLevel 1)에서만 (가입/글쓰기는 구·군 이상 필요)
          sido && minLevel <= 1 ? { label: `${getRegion(sido).name} 전체`, selected: !gu, onPick: () => { gu = null; dong = null; draw(); } } : null),
        // "구/군 전체": 동 목록 맨 위. 누르면 그 구/군 전체가 선택돼요
        col(gu ? regionChildren(gu) : [], dong, (c) => { dong = c; draw(); }, gu ? '동 목록 준비 중 (구/군까지만 선택돼요)' : '구/군을 먼저 골라 주세요',
          gu && regionChildren(gu).length ? { label: `${getRegion(gu).name} 전체`, selected: !dong, onPick: () => { dong = null; draw(); } } : null),
      );
      const sel = dong || gu || sido;
      summary.textContent = sel ? `선택: ${regionFull(sel)}` : '지역을 골라 주세요';
      okBtn.disabled = !sel || (minLevel >= 2 && !gu);
    }

    const body = h('div', { class: 'sheet-body' },
      cols, summary,
      h('div', { class: 'col', style: { gap: '8px' } },
        okBtn,
        allowNationwide ? h('button', { class: 'btn ghost block', onclick: () => { result = 'ALL'; ctl.close(); } }, '🇰🇷 전국 (모든 지역에 노출)') : '',
        allowAll ? h('button', { class: 'btn ghost block', onclick: () => { result = null; ctl.close(); } }, '내 지역 기준으로 보기') : '',
        allowAll ? h('button', { class: 'btn ghost block', onclick: () => { result = ''; ctl.close(); } }, '전국 전체 보기') : ''));
    const ctl = openSheet(body, { title, onClose: () => resolve(result) });
    draw();
  });
}
