-- ============================================================
-- 019: 회원 탈퇴 보강 — 서버 함수(Edge Function)가 없거나 실패해도 DB 에서 직접 탈퇴 처리
--  · 호출한 본인의 로그인 계정(auth.users)만 지워요 → 내 정보·글·댓글·좋아요·포인트·추천·알림이 연쇄 삭제
--  · 남의 계정은 지울 수 없어요 (함수에 대상 인자가 없고, 항상 "지금 로그인한 나"만 지움)
--  · 사진 파일은 앱이 먼저 지워요 (내 폴더 삭제 권한은 이미 있어요)
-- 여러 번 실행해도 안전해요. (018 다음에 실행)
-- ============================================================
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  delete from auth.users where id = v_uid;
end $$;
revoke all on function public.delete_my_account() from public, anon, authenticated;
grant execute on function public.delete_my_account() to authenticated;
