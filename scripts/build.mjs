// 배포용 빌드: web/ → dist/  (코드 압축(minify) + 라이브러리 복사). 사용법:  npm run build
//  - 압축하면 F12 로 봐도 읽기 어려워져요. (※ 브라우저로 내려가는 코드는 완전히 숨길 수 없어요. 그래서 이 앱은 코드에 비밀 키를 아예 두지 않아요.)
import fs from 'node:fs';
import path from 'node:path';
import { build } from 'esbuild';

const out = 'dist';
fs.rmSync(out, { recursive: true, force: true });
fs.cpSync('web', out, { recursive: true });
if (!fs.existsSync('web/js/config.js')) { console.log('❌ web/js/config.js 가 없어요. 먼저 npm run config'); process.exit(1); }

// 브라우저 코드 번들 + 압축 (소스맵 없음)
fs.rmSync(path.join(out, 'js'), { recursive: true, force: true });
await build({
  entryPoints: ['web/js/main.js', 'web/js/legal-fill.js', 'web/admin/admin.js'],
  outdir: out, outbase: 'web', bundle: true, splitting: true, format: 'esm', minify: true, sourcemap: false,
  target: ['es2022'], legalComments: 'none', logLevel: 'warning',
});
for (const f of ['css/base.css', 'css/components.css', 'css/views.css', 'css/legal.css']) {
  const { default: esb } = await import('esbuild');
  const r = await esb.transform(fs.readFileSync(path.join('web', f), 'utf8'), { loader: 'css', minify: true });
  fs.writeFileSync(path.join(out, f), r.code);
}
fs.rmSync(path.join(out, 'js/config.sample.js'), { force: true });

// 라이브러리(지도, 서버연결)를 내 사이트에서 직접 제공 → 외부 CDN 의존 감소
const vendor = path.join(out, 'vendor');
fs.mkdirSync(vendor, { recursive: true });
const copy = (from, to) => fs.existsSync(from) ? fs.copyFileSync(from, path.join(vendor, to)) : console.log(`(건너뜀) ${from}`);
copy('node_modules/@supabase/supabase-js/dist/umd/supabase.js', 'supabase.js');
copy('node_modules/leaflet/dist/leaflet.js', 'leaflet.js');
copy('node_modules/leaflet/dist/leaflet.css', 'leaflet.css');
if (fs.existsSync('node_modules/leaflet/dist/images')) fs.cpSync('node_modules/leaflet/dist/images', path.join(vendor, 'images'), { recursive: true });
console.log('✅ dist/ 빌드 완료');
