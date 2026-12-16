-- 025: 글 수정에서 사진 추가·삭제·순서 변경
--  · 내 글만 가능, 사진은 최대 5장, 사진 경로는 반드시 "내 폴더(내 id/)" 안의 올바른 이름이어야 해요
--  · 기존 reorder_post_images(순서만 변경)는 그대로 두어요
-- 여러 번 실행해도 안전해요. (024 다음에 실행)
create or replace function public.set_post_images(p_post_id uuid, p_paths text[])
returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_img text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  p_paths := coalesce(p_paths, '{}');
  if cardinality(p_paths) > 5 then raise exception 'too_many_images'; end if;
  if (select count(distinct x) from unnest(p_paths) x) <> cardinality(p_paths) then raise exception 'invalid_image_path'; end if;
  foreach v_img in array p_paths loop
    if v_img !~ ('^' || v_uid::text || '/[0-9a-fA-F-]{36}\.(webp|jpg)$') then raise exception 'invalid_image_path'; end if;
  end loop;
  perform 1 from public.posts where id = p_post_id and author_id = v_uid for update;
  if not found then raise exception 'forbidden'; end if;
  update public.posts set image_paths = p_paths where id = p_post_id;
end $$;
revoke all on function public.set_post_images(uuid, text[]) from public, anon;
grant execute on function public.set_post_images(uuid, text[]) to authenticated;
