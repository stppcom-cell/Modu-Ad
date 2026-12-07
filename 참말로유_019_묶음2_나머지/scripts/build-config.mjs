// .env 파일의 "공개용 설정"을 web/js/config.js 로 만들어 줍니다.
// 사용법:  node scripts/build-config.mjs
//
// ⚠️ 여기에는 "공개해도 되는 값"(Supabase 주소, anon/publishable 키)만 들어갑니다.
//    비밀 키(service_role, Google client secret)는 절대 .env 에 넣지 마세요. (이 스크립트가 막아요)
import fs from 'node:fs';
import path from 'node:path';

// 값 읽는 순서: ① .env 파일(내 PC) ② 환경 변수(Cloudflare/GitHub 빌드 서버)
const env = { ...process.env };
const envPath = path.resolve('.env');
if (fs.existsSync(envPath)) {
  for (const line of fs.readFileSync(envPath, 'utf8').split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$/);
    if (m) env[m[1]] = m[2].replace(/^['"]|['"]$/g, '');
  }
}

const url = env.SUPABASE_URL;
const key = env.SUPABASE_ANON_KEY;
if (!url || !key || url.includes('xxxx') || key.includes('xxxx')) {
  console.log('❌ .env 의 SUPABASE_URL / SUPABASE_ANON_KEY 를 실제 값으로 채워 주세요.');
  process.exit(1);
}

// 안전장치: 비밀 키를 실수로 넣으면 중단
function looksSecret(k) {
  if (k.startsWith('sb_secret_')) return true;
  try {
    const payload = JSON.parse(Buffer.from(k.split('.')[1], 'base64url').toString('utf8'));
    return payload.role === 'service_role';
  } catch {
    return false;
  }
}
if (looksSecret(key)) {
  console.log('🚫 이 키는 "비밀 키(service_role/secret)"예요! 앱에 넣으면 안 됩니다.');
  console.log('   Supabase → Project Settings → API 에서 "anon(public)" 또는 "publishable" 키를 쓰세요.');
  process.exit(1);
}

const config = {
  SUPABASE_URL: url,
  SUPABASE_ANON_KEY: key,
  APP_URL: env.APP_URL || '',
  ANDROID_SCHEME: env.ANDROID_SCHEME || 'kr.app.modugwanggo',
  CONTACT_EMAIL: env.CONTACT_EMAIL || '',
  OPERATOR_NAME: env.OPERATOR_NAME || '',
};

const out =
  '// 자동 생성 파일입니다. 직접 고치지 말고 .env 를 고친 뒤 node scripts/build-config.mjs 를 다시 실행하세요.\n' +
  `export const CONFIG = ${JSON.stringify(config, null, 2)};\n`;
fs.writeFileSync('web/js/config.js', out);
console.log('✅ web/js/config.js 생성 완료');
