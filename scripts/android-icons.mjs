// 안드로이드 런처 아이콘을 우리 아이콘으로 교체해요. (scripts/android-res 에 미리 크기별로 만들어 둔 PNG 를 복사)
// 여러 번 실행해도 안전해요.
import fs from 'node:fs';
const res = 'android/app/src/main/res';
if (!fs.existsSync(res)) process.exit(0);
const src = 'scripts/android-res';
for (const d of ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
  fs.mkdirSync(`${res}/mipmap-${d}`, { recursive: true });
  for (const name of ['ic_launcher.png', 'ic_launcher_round.png', 'ic_launcher_foreground.png']) {
    const from = `${src}/mipmap-${d}/${name}`;
    if (fs.existsSync(from)) fs.copyFileSync(from, `${res}/mipmap-${d}/${name}`);
  }
}
// 적응형 아이콘의 뒷배경 색 (아이콘 파랑)
fs.mkdirSync(`${res}/values`, { recursive: true });
fs.writeFileSync(`${res}/values/ic_launcher_background.xml`, `<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#1A8CF8</color>
</resources>
`);
console.log('✅ 아이콘 적용');
