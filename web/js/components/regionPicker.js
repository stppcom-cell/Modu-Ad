// 지역 고르기: 시/도 → 구/군 → 동 (당근처럼 동네 단위까지)
import { h, add, fill, openSheet, clear } from '../lib/dom.js';
import { loadRegions, regionChildren, getRegion, regionFull } from '../lib/regions.js';

/**
 * @param {{value?: string, minLevel?: 1|2|3, title?: string, allowAll?: boolean}} opts
 *  minLevel: 2 = 구/군까지 선택해야 확인 가능, 1 = 시/도만 골라도 됨(필터용)
 * @returns Promise<string|null|undefined> 선택한 지역 코드 (null = 전체/내 지역 해제, undefined = 취소)
 */
export async function pickRegion({ value, minLevel = 2, title = '지역 선택', allowAll = false } = {}) {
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

    const col = (items, selected, onPick, emptyText) => h('div', { class: 'region-col' },
      items.length ? items.map((r) => h('button', { class: r.code === selected ? 'sel' : '', onclick: () => onPick(r.code) }, r.name))
        : h('div', { class: 'empty' }, emptyText));

    function draw() {
      clear(cols);
      add(cols, 
        col(regionChildren(null), sido, (c) => { sido = c; gu = null; dong = null; draw(); }, ''),
        col(sido ? regionChildren(sido) : [], gu, (c) => { gu = c; dong = null; draw(); }, '시/도를 먼저 골라 주세요'),
        col(gu ? regionChildren(gu) : [], dong, (c) => { dong = c; draw(); }, gu ? '동 목록 준비 중 (구/군까지만 선택돼요)' : '구/군을 먼저 골라 주세요'),
      );
      const sel = dong || gu || sido;
      summary.textContent = sel ? `선택: ${regionFull(sel)}` : '지역을 골라 주세요';
      okBtn.disabled = !sel || (minLevel >= 2 && !gu);
    }

    const body = h('div', { class: 'sheet-body' },
      cols, summary,
      h('div', { class: 'col', style: { gap: '8px' } },
        okBtn,
        allowAll ? h('button', { class: 'btn ghost block', onclick: () => { result = null; ctl.close(); } }, '내 지역 기준으로 보기') : ''));
    const ctl = openSheet(body, { title, onClose: () => resolve(result) });
    draw();
  });
}
