// `npx cap add android` 로 만들어진 안드로이드 프로젝트에 "구글 로그인 후 앱으로 돌아오기(딥링크)"와 위치 권한을 넣어 줘요.
// 여러 번 실행해도 안전해요(이미 있으면 건너뜀).
import fs from 'node:fs';

const manifest = 'android/app/src/main/AndroidManifest.xml';
if (!fs.existsSync(manifest)) { console.log('android 폴더가 아직 없어요. 먼저: npx cap add android'); process.exit(0); }

let scheme = 'kr.app.modugwanggo';
try { scheme = JSON.parse(fs.readFileSync('capacitor.config.json', 'utf8')).appId; } catch { /* 기본값 */ }
const envScheme = fs.existsSync('.env') && fs.readFileSync('.env', 'utf8').match(/^ANDROID_SCHEME=(.+)$/m)?.[1]?.trim();
if (envScheme) scheme = envScheme;

let xml = fs.readFileSync(manifest, 'utf8');
if (!xml.includes(`android:scheme="${scheme}"`)) {
  const filter = `
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="${scheme}" android:host="login-callback" />
            </intent-filter>
`;
  xml = xml.replace(/(<activity[\s\S]*?)(<\/activity>)/, `$1${filter}        $2`);
}
for (const perm of ['android.permission.INTERNET']) {   // 위치 권한은 쓰지 않아요 (지도는 글로 된 주소로 열어요)
  if (!xml.includes(perm)) xml = xml.replace('</manifest>', `    <uses-permission android:name="${perm}" />\n</manifest>`);
}
// 백업 시 로그인 정보가 클라우드로 복사되지 않게
xml = xml.replace(/android:allowBackup="true"/, 'android:allowBackup="false"');
fs.writeFileSync(manifest, xml);
console.log('✅ AndroidManifest 설정 완료 (딥링크: ' + scheme + '://login-callback)');

// ---- 전체 화면 시작(스플래시) 화면: 보라→파랑 바탕이 꽉 차고 가운데에 앱 그림 ----
try {
  const res = 'android/app/src/main/res';
  const art = 'web/icons/icon-512.png';
  if (fs.existsSync(res) && fs.existsSync(art)) {
    fs.mkdirSync(`${res}/drawable-nodpi`, { recursive: true });
    fs.mkdirSync(`${res}/drawable`, { recursive: true });
    fs.copyFileSync(art, `${res}/drawable-nodpi/splash_art.png`);
    fs.writeFileSync(`${res}/drawable/splash_full.xml`, `<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item>
        <shape android:shape="rectangle">
            <gradient android:angle="315" android:startColor="#7d3bf7" android:centerColor="#5666f7" android:endColor="#0493f9" />
        </shape>
    </item>
    <item android:gravity="center">
        <bitmap android:src="@drawable/splash_art" android:gravity="fill_horizontal" />
    </item>
</layer-list>
`);
    const styles = `${res}/values/styles.xml`;
    if (fs.existsSync(styles)) {
      let st = fs.readFileSync(styles, 'utf8');
      if (!st.includes('splash_full')) {
        st = st.replace(/(<style name="AppTheme\.NoActionBarLaunch"[^>]*>)/, `$1
        <item name="android:windowBackground">@drawable/splash_full</item>
        <item name="android:background">@drawable/splash_full</item>
        <item name="android:windowSplashScreenBackground">#5666f7</item>`);
        fs.writeFileSync(styles, st);
      }
    }
    console.log('✅ 전체 화면 스플래시 설정 완료');
  }
} catch (e) { console.log('(스플래시 설정 건너뜀)', e.message); }
