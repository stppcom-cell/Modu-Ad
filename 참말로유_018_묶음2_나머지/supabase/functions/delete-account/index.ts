// 회원 탈퇴 서버 함수 (Supabase Edge Function)
// 하는 일: ① 호출한 사람이 "진짜 본인"인지 로그인 토큰으로 확인 ② 내 사진 파일 삭제
//          ③ 로그인 계정(auth.users) 삭제 → DB의 내 정보·글·댓글·포인트·추천기록이 연쇄 삭제(on delete cascade)
//          ④ 구글/카카오 연동 정보도 계정과 함께 사라지고, 카카오는 "연결 끊기"까지 시도(선택)
// 비밀 키(service role)는 Supabase 가 이 함수 안에만 자동으로 넣어 줘요. 앱 코드/깃허브에는 절대 없어요.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';

const allowOrigin = Deno.env.get('ALLOWED_ORIGIN') ?? '*';
const cors = {
  'Access-Control-Allow-Origin': allowOrigin,
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  const jwt = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  if (!jwt) return json({ ok: false, error: 'not_authenticated' }, 401);

  let body: { confirm?: string } = {};
  try { body = await req.json(); } catch { /* 빈 본문 */ }
  if (body.confirm !== 'DELETE') return json({ ok: false, error: 'confirm_required' }, 400);

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // 토큰으로 본인 확인 (남의 계정을 지울 수 없음)
  const { data: userData, error: userErr } = await admin.auth.getUser(jwt);
  if (userErr || !userData?.user) return json({ ok: false, error: 'not_authenticated' }, 401);
  const uid = userData.user.id;

  // 카카오로 가입한 경우: 카카오 쪽 "연결 끊기"도 같이 (선택 기능 - KAKAO_ADMIN_KEY 를 등록한 경우에만, 실패해도 탈퇴는 계속 진행)
  const kakaoAdminKey = Deno.env.get('KAKAO_ADMIN_KEY');
  const kakao = userData.user.identities?.find((i) => i.provider === 'kakao');
  const kakaoId = kakao?.identity_data?.provider_id ?? kakao?.identity_data?.sub;
  if (kakaoAdminKey && kakaoId) {
    try {
      await fetch('https://kapi.kakao.com/v1/user/unlink', {
        method: 'POST',
        headers: { Authorization: `KakaoAK ${kakaoAdminKey}`, 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({ target_id_type: 'user_id', target_id: String(kakaoId) }),
        signal: AbortSignal.timeout(5000),
      });
    } catch (_e) { /* 연결 끊기 실패는 무시 (사용자는 카카오 설정에서 직접 해제 가능) */ }
  }

  try {
    // 사진 삭제 (내 폴더: {uid}/...)
    for (let guard = 0; guard < 20; guard += 1) {
      const { data: files, error } = await admin.storage.from('post-images').list(uid, { limit: 100 });
      if (error || !files || files.length === 0) break;
      await admin.storage.from('post-images').remove(files.map((f) => `${uid}/${f.name}`));
      if (files.length < 100) break;
    }
    // 계정 삭제 → 연결된 모든 DB 행이 함께 삭제됨
    const { error: delErr } = await admin.auth.admin.deleteUser(uid);
    if (delErr) throw delErr;
    return json({ ok: true });
  } catch (_e) {
    return json({ ok: false, error: 'delete_failed' }, 500);
  }
});
