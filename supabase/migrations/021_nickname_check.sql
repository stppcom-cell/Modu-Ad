-- ============================================================
-- 021: 가입 화면에서 닉네임이 이미 쓰이고 있는지 "다음" 누르기 전에 확인
--  · 돌려주는 값은 true/false 뿐이라 다른 사람의 정보는 하나도 새지 않아요
--  · 로그인한 회원만 호출 가능, 내 닉네임은 "사용 가능"으로 처리
-- 여러 번 실행해도 안전해요. (020 다음에 실행)
-- ============================================================
create or replace function public.is_nickname_available(p_nickname text)
returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  p_nickname := btrim(coalesce(p_nickname, ''));
  if p_nickname !~ '^[0-9A-Za-z가-힣_]{2,12}$' then return false; end if;
  return not exists (select 1 from public.profiles where lower(nickname) = lower(p_nickname) and id <> auth.uid());
end $$;
revoke all on function public.is_nickname_available(text) from public, anon, authenticated;
grant execute on function public.is_nickname_available(text) to authenticated;
