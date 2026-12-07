// 안드로이드 런처 아이콘을 우리 아이콘으로 교체: 미리 만든 PNG 를 각 크기 폴더의 아이콘 파일 위에 덮어써요.
import fs from 'node:fs';
const res = 'android/app/src/main/res';
if (!fs.existsSync(res)) process.exit(0);
for (const d of ['mipmap-mdpi', 'mipmap-hdpi', 'mipmap-xhdpi', 'mipmap-xxhdpi', 'mipmap-xxxhdpi']) {
  for (const name of ['ic_launcher.png', 'ic_launcher_round.png', 'ic_launcher_foreground.png']) {
    const target = `${res}/${d}/${name}`;
    if (fs.existsSync(target)) fs.copyFileSync('web/icons/icon-192.png', target);
  }
}
console.log('✅ 아이콘 적용');
