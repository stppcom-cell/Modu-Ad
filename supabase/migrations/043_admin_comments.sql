-- ============================================================
-- 043: 관리자 페이지 "댓글" 탭 — 모든 글의 모든 댓글을 최신순으로 한 곳에서 보기
--  · 관리자만 볼 수 있어요 (서버가 is_admin() 으로 확인. 일반 회원이 불러오면 거부)
--  · 숨김 처리된 글의 댓글도 보여요 (글 상태 표시)
--  · 검색: 댓글 내용 · 작성자 닉네임 · 글 내용, 30개씩 "더 보기"
--  · 댓글 삭제는 기존 규칙 그대로 (작성자 본인 또는 관리자만 가능 · 남이 지울 수 없음)
-- 여러 번 실행해도 안전해요. (042 다음에 실행)
-- ============================================================
drop function if exists public.admin_list_comments(text, int, int);
create function public.admin_list_comments(
  p_query text default null, p_limit int default 30, p_offset int default 0)
returns table (
  id uuid, post_id uuid, post_preview text, post_status text,
  author_id uuid, nickname text, content text, created_at timestamptz, total_count bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_lim int := least(greatest(coalesce(p_limit, 30), 1), 50);
  v_off int := greatest(coalesce(p_offset, 0), 0);
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  select c.id, c.post_id, left(p.content, 60), p.status, c.author_id, u.nickname, c.content, c.created_at,
         count(*) over () as total_count
    from public.comments c
    join public.posts p on p.id = c.post_id
    left join public.profiles u on u.id = c.author_id
   where v_q is null
      or c.content ilike '%' || v_q || '%'
      or u.nickname ilike '%' || v_q || '%'
      or p.content ilike '%' || v_q || '%'
   order by c.created_at desc
   limit v_lim offset v_off;
end $$;
revoke all on function public.admin_list_comments(text, int, int) from public, anon, authenticated;
grant execute on function public.admin_list_comments(text, int, int) to authenticated;
