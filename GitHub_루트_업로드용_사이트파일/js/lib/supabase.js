// Supabase 연결(문 열쇠). 여기서 쓰는 anon 키는 "공개용"이고, 실제 보호는 DB의 RLS 규칙이 해요.
import { loadScript } from './loader.js';

let client = null;

export async function initSupabase(config) {
  await loadScript('supabase-js', [
    'vendor/supabase.js',
    'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/dist/umd/supabase.js',
  ]);
  client = window.supabase.createClient(config.SUPABASE_URL, config.SUPABASE_ANON_KEY, {
    auth: {
      flowType: 'pkce',          // 더 안전한 로그인 방식
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: true,
    },
  });
  return client;
}

export const sb = () => {
  if (!client) throw new Error('supabase_not_ready');
  return client;
};
