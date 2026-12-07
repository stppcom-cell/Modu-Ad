-- ============================================================
-- 006_social_login_names.sql : 구글 + 카카오 로그인 지원
-- 카카오는 이름 대신 "닉네임"을 주기 때문에, 가입 시 이름칸 기본값을 여러 후보에서 찾아 채워요.
-- (비밀번호/이메일은 이 표에 저장하지 않아요. 이메일은 Supabase 로그인 시스템 안에만 있어요.)
-- 여러 번 실행해도 안전해요.
-- ============================================================
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_name text;
begin
  v_name := coalesce(
    nullif(new.raw_user_meta_data ->> 'full_name', ''),
    nullif(new.raw_user_meta_data ->> 'name', ''),
    nullif(new.raw_user_meta_data ->> 'nickname', ''),
    nullif(new.raw_user_meta_data ->> 'preferred_username', ''),
    nullif(new.raw_user_meta_data ->> 'user_name', ''),
    ''
  );
  insert into public.profiles (id, name, referral_code)
  values (new.id, left(v_name, 30), substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))
  on conflict (id) do nothing;
  return new;
end $$;
