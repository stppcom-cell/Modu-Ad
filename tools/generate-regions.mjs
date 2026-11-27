// 지역 목록 생성기.  사용법:  node tools/generate-regions.mjs
//  → web/data/regions.json (앱이 읽는 파일, 필요할 때만 불러와 데이터 절약)
//  → supabase/migrations/005_seed_regions.sql (DB에 넣을 SQL)
//  코드 규칙:  시/도 'BS' → 구/군 'BS-01' → 동 'BS-01-03'  (피드 정렬이 이 규칙을 사용해요)
import fs from 'node:fs';
import { REGIONS } from './regions-source.mjs';

const rows = []; // [code, parent, level, name]
for (const sido of REGIONS) {
  rows.push([sido.code, null, 1, sido.name]);
  let gi = 0;
  for (const [guName, dongs] of Object.entries(sido.gu)) {
    gi += 1;
    const guCode = `${sido.code}-${String(gi).padStart(2, '0')}`;
    rows.push([guCode, sido.code, 2, guName]);
    dongs.forEach((dong, di) => {
      rows.push([`${guCode}-${String(di + 1).padStart(2, '0')}`, guCode, 3, dong]);
    });
  }
}

fs.mkdirSync('web/data', { recursive: true });
fs.writeFileSync('web/data/regions.json', JSON.stringify(rows));

const esc = (s) => s.replace(/'/g, "''");
const values = rows
  .map(([c, p, l, n]) => `  ('${c}', ${p ? `'${p}'` : 'null'}, ${l}, '${esc(n)}')`)
  .join(',\n');

const sql = `-- 005_seed_regions.sql : 지역 목록 (tools/generate-regions.mjs 가 자동 생성한 파일)
-- 여러 번 실행해도 안전해요. (이미 있는 지역은 이름만 갱신)
insert into public.regions (code, parent_code, level, name) values
${values}
on conflict (code) do update set name = excluded.name;
`;
fs.writeFileSync('supabase/migrations/005_seed_regions.sql', sql);
console.log(`✅ 지역 ${rows.length}개 생성`);
