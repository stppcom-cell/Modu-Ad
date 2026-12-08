-- 015: 열람 보상은 "보상 받기" 버튼을 눌러야만 / 한 사람이 한 글에 1번만 / 관리자는 남의 글·댓글·사진 삭제 가능
-- 여러 번 실행해도 안전해요. (014 다음에 실행)

-- 1) 글을 열 때: 조회수만 +1 (보상은 이제 여기서 주지 않아요)
drop function if exists public.view_post(uuid);
create or replace function public.view_post(p_post_id uuid)
returns int language plpgsql security definer set search_path = public as $$
begin
  update public.posts set view_count = view_count + 1 where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;
  return 0;
end $$;
revoke all on function public.view_post(uuid) from public, anon, authenticated;
grant execute on function public.view_post(uuid) to anon, authenticated;

-- 2) 보상 받기 버튼: 로그인 회원 / 글당 1번 / 내 글 제외 / 하루 한도
create or replace function public.claim_view_reward(p_post_id uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_author uuid;
  v_level int;
  v_unit int := public.setting_int('view_reward_unit', 10);
  v_cap int := public.setting_int('daily_view_reward_cap', 10);
  v_n int;
  v_today int;
  v_reward int;
begin
  if v_uid is null then raise exception 'login_required'; end if;
  select author_id, reward_level into v_author, v_level
    from public.posts where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;
  if v_author = v_uid then raise exception 'own_post'; end if;
  v_reward := coalesce(v_level, 0) * v_unit;
  if v_reward <= 0 then return 0; end if;

  -- 이미 받았는지 확인 (동시에 두 번 눌러도 1번만 통과)
  insert into public.post_views (user_id, post_id) values (v_uid, p_post_id) on conflict do nothing;
  update public.post_views set rewarded = true, viewed_on = public.kst_today()
   where user_id = v_uid and post_id = p_post_id and rewarded = false;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'already_claimed'; end if;

  select count(*) into v_today from public.post_views
   where user_id = v_uid and viewed_on = public.kst_today() and rewarded;
  if v_today > v_cap then
    update public.post_views set rewarded = false where user_id = v_uid and post_id = p_post_id;
    raise exception 'daily_cap';
  end if;

  if public._add_points(v_author, -v_reward, 'view_reward_paid', p_post_id) then
    perform public._add_points(v_uid, v_reward, 'view_reward', p_post_id);
    return v_reward;
  end if;
  -- 글쓴이 포인트 부족: 받은 것으로 치지 않아요
  update public.post_views set rewarded = false where user_id = v_uid and post_id = p_post_id;
  raise exception 'author_no_points';
end $$;
revoke all on function public.claim_view_reward(uuid) from public, anon, authenticated;
grant execute on function public.claim_view_reward(uuid) to authenticated;

-- 3) 이 글의 보상을 이미 받았는지 (버튼 모양을 정하는 데 사용)
create or replace function public.has_claimed_view_reward(p_post_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.post_views
                  where user_id = auth.uid() and post_id = p_post_id and rewarded);
$$;
revoke all on function public.has_claimed_view_reward(uuid) from public, anon, authenticated;
grant execute on function public.has_claimed_view_reward(uuid) to authenticated;

-- 4) 관리자: 모든 글·댓글 삭제 (이미 되어 있어도 다시 확실히 설정)
drop policy if exists posts_delete_own on public.posts;
create policy posts_delete_own on public.posts for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());
drop policy if exists comments_delete_own on public.comments;
create policy comments_delete_own on public.comments for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());

-- 5) 관리자: 남의 글 사진도 지울 수 있게 (글을 지울 때 사진이 저장소에 남지 않도록)
drop policy if exists "post_images_delete_admin" on storage.objects;
create policy "post_images_delete_admin" on storage.objects for delete to authenticated
  using (bucket_id = 'post-images' and public.is_admin());
