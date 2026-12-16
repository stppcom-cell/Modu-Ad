// 견본 파일입니다. 실제 web/js/config.js 는 `node scripts/build-config.mjs` 가 .env 로부터 만들어 줍니다.
// (anon 키는 "공개용 열쇠"예요. 데이터는 DB의 RLS 규칙이 지켜 줍니다. 비밀 키는 절대 여기에 두지 않아요.)
export const CONFIG = {
  SUPABASE_URL: 'https://xxxx.supabase.co',
  SUPABASE_ANON_KEY: 'xxxx',
  APP_URL: '',
  ANDROID_SCHEME: 'kr.app.modugwanggo',
  CONTACT_EMAIL: 'contact@example.com',
  OPERATOR_NAME: '운영자 이름',
};
