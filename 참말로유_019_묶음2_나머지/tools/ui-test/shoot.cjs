// 사용법: S=결과폴더 node tools/ui-test/shoot.cjs   (미리 web 폴더 복사본에 config.js, vendor/supabase.js 를 넣고 서버를 켜 두세요)
const { chromium } = require('playwright');
const base = process.env.BASE || 'http://localhost:8124';
const out = process.env.S || '.';
(async () => {
  const b = await chromium.launch();
  const sizes = (process.env.SIZES || 'phone:390x800,tab:820x1000,pc:1366x850').split(',').map((s) => { const [n, wh] = s.split(':'); const [w, h] = wh.split('x'); return [n, +w, +h]; });
  const routes = (process.env.ROUTES || 'home,me,compose,post/00000000-0000-0000-0000-000000000001').split(',');
  for (const [n, w, h] of sizes) {
    for (const r of routes) {
      const pg = await b.newPage({ viewport: { width: w, height: h } });
      pg.on('pageerror', (e) => console.log('ERR', n, r, e.message));
      await pg.route('**/storage/v1/**', (rt) => {
        const k = rt.request().url().length % 4; const c = [['#c99b6d', '#6b4a2f'], ['#7aa5d8', '#2b4f86'], ['#e6c27a', '#a0642b'], ['#9fc7a1', '#3d7a4a']][k];
        rt.fulfill({ contentType: 'image/svg+xml', body: `<svg xmlns="http://www.w3.org/2000/svg" width="640" height="400"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${c[0]}"/><stop offset="1" stop-color="${c[1]}"/></linearGradient></defs><rect width="640" height="400" fill="url(#g)"/><circle cx="320" cy="200" r="70" fill="#fff" opacity=".5"/></svg>` });
      });
      await pg.goto(`${base}/#/${r}`); await pg.waitForTimeout(1200);
      const ov = await pg.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
      console.log(n, r.slice(0, 12), 'overflowX=', ov);
      await pg.screenshot({ path: `${out}/${n}_${r.slice(0, 7).replace('/', '')}.png` });
      await pg.close();
    }
  }
  await b.close();
})();
