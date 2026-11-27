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
for (const perm of ['android.permission.INTERNET', 'android.permission.ACCESS_COARSE_LOCATION']) {
  if (!xml.includes(perm)) xml = xml.replace('</manifest>', `    <uses-permission android:name="${perm}" />\n</manifest>`);
}
// 백업 시 로그인 정보가 클라우드로 복사되지 않게
xml = xml.replace(/android:allowBackup="true"/, 'android:allowBackup="false"');
fs.writeFileSync(manifest, xml);
console.log('✅ AndroidManifest 설정 완료 (딥링크: ' + scheme + '://login-callback)');
