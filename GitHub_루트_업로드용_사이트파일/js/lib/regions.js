// 지역 데이터 (시/도 → 구/군 → 동). 처음 필요할 때 한 번만 불러오고(약 11KB), 이후엔 메모리/캐시 사용.
let cache = null;

export async function loadRegions() {
  if (cache) return cache;
  const rows = await (await fetch('data/regions.json')).json();
  const byCode = new Map();
  const children = new Map();
  for (const [code, parent, level, name] of rows) {
    const r = { code, parent, level, name };
    byCode.set(code, r);
    const key = parent || 'ROOT';
    if (!children.has(key)) children.set(key, []);
    children.get(key).push(r);
  }
  cache = { byCode, children };
  return cache;
}

export const regionChildren = (parent) => cache?.children.get(parent || 'ROOT') || [];
export const getRegion = (code) => cache?.byCode.get(code) || null;

const shortSido = (name) =>
  name.replace(/(특별자치시|특별자치도|특별시|광역시)$/, '').replace(/^(.+)도$/, '$1');

/** 화면에 보여줄 이름. 동: "해운대구 우동", 구/군: "부산 해운대구", 시/도: "부산" */
export function regionLabel(code) {
  const r = getRegion(code);
  if (!r) return '지역 선택';
  if (r.level === 1) return shortSido(r.name);
  const p = getRegion(r.parent);
  if (r.level === 2) return `${shortSido(p.name)} ${r.name}`;
  return `${p.name} ${r.name}`;
}

/** "부산 해운대구 우동" 처럼 전체 경로 */
export function regionFull(code) {
  const r = getRegion(code);
  if (!r) return '';
  const names = [r.name];
  let cur = r;
  while (cur.parent) {
    cur = getRegion(cur.parent);
    names.unshift(cur.level === 1 ? shortSido(cur.name) : cur.name);
  }
  return names.join(' ');
}
