-- ============================================================
-- 014: 새 글이 항상 맨 위 · 조회수 정확히 세기 · 관리자 포인트 무제한 · 글쓴이 프로필 보기
-- (여러 번 실행해도 안전해요)
-- ============================================================

-- 1) 목록: 지역 우선순위 없이 "가장 최근(끌어올린 시각)" 글이 맨 위
create or replace function public.get_feed(
  p_tab text default null, p_category text default null, p_region text default null, p_query text default null,
  p_cursor_rank int default null, p_cursor_at timestamptz default null, p_limit int default 20
) returns table (
  id uuid, author_id uuid, nickname text, avatar jsonb, tab text, category text,
  region_code text, region_name text, preview text, image_paths text[], place_name text,
  reward_level smallint, view_count int, like_count int, comment_count int,
  created_at timestamptz, region_rank int
) language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();   -- 비회원이면 null
  v_rc text;
  v_lim int := least(greatest(coalesce(p_limit, 20), 1), 30);
  v_q text;
begin
  if v_uid is not null then
    select pr.region_code into v_rc from public.profiles pr where pr.id = v_uid;
  end if;
  if p_region is not null and p_region !~ '^[A-Za-z0-9-]{1,20}$' then p_region := null; end if;
  v_q := nullif(btrim(coalesce(p_query, '')), '');
  if v_q is not null then
    v_q := replace(replace(replace(left(v_q, 30), '\', '\\'), '%', '\%'), '_', '\_');
  end if;

  return query
  with base as (
    select p.*, coalesce(p.bumped_at, p.created_at) as sort_at,
      (case
        when v_rc is null then 3
        when p.region_code = v_rc then 0
        when split_part(p.region_code, '-', 1) || '-' || split_part(p.region_code, '-', 2)
           = split_part(v_rc, '-', 1) || '-' || split_part(v_rc, '-', 2) then 1
        when split_part(p.region_code, '-', 1) = split_part(v_rc, '-', 1) then 2
        else 3
      end)::int as rk
    from public.posts p
    where p.status = 'active'
      and coalesce(p.bumped_at, p.created_at) > now() - make_interval(days => public.setting_int('post_expire_days', 10))
      and (p_tab is null or p.tab = p_tab)
      and (p_category is null or p.category = p_category)
      and (p_region is null or p.region_code like p_region || '%')
      and (v_q is null or p.content ilike '%' || v_q || '%')
      and (v_uid is null or not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = p.author_id))
  )
  select b.id, b.author_id, u.nickname, u.avatar, b.tab, b.category,
         b.region_code, r.name, left(b.content, 200), b.image_paths, b.place_name,
         b.reward_level, b.view_count, b.like_count, b.comment_count, b.sort_at, b.rk
    from base b
    join public.profiles u on u.id = b.author_id
    left join public.regions r on r.code = b.region_code
   where p_cursor_at is null
      or b.sort_at < p_cursor_at
   order by b.sort_at desc
   limit v_lim;
end $$;



grant execute on function public.get_feed(text, text, text, text, int, timestamptz, int) to anon, authenticated;

-- 2) 관리자는 포인트가 줄지 않음 (글 등록·아바타·열람 보상 지급 등 모든 차감이 면제)
create or replace function public._add_points(p_user uuid, p_delta int, p_reason text, p_ref uuid default null)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if p_delta < 0 and exists (select 1 from public.profiles where id = p_user and is_admin) then
    return true;
  end if;
  update public.profiles set points = points + p_delta
   where id = p_user and points + p_delta >= 0;
  if not found then
    return false;
  end if;
  insert into public.point_ledger (user_id, delta, reason, ref_id) values (p_user, p_delta, p_reason, p_ref);
  return true;
end $$;

-- 3) 조회수: 글을 열 때마다 1씩 (비회원·글쓴이 포함). 열람 보상은 로그인 회원이 글당 1번만 (글쓴이 본인 제외)
create or replace function public.view_post(p_post_id uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_author uuid;
  v_level int;
  v_unit int := public.setting_int('view_reward_unit', 10);
  v_cap int := public.setting_int('daily_view_reward_cap', 10);
  v_n int;
  v_today_count int;
  v_reward int;
begin
  select author_id, reward_level into v_author, v_level
    from public.posts where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;

  update public.posts set view_count = view_count + 1 where id = p_post_id;

  if v_uid is null or v_author = v_uid then return 0; end if;

  insert into public.post_views (user_id, post_id) values (v_uid, p_post_id) on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return 0; end if;          -- 이미 보상 확인한 글

  select count(*) into v_today_count from public.post_views
   where user_id = v_uid and viewed_on = public.kst_today() and rewarded;
  v_reward := v_level * v_unit;
  if v_reward <= 0 or v_today_count >= v_cap then return 0; end if;

  if public._add_points(v_author, -v_reward, 'view_reward_paid', p_post_id) then
    perform public._add_points(v_uid, v_reward, 'view_reward', p_post_id);
    update public.post_views set rewarded = true where user_id = v_uid and post_id = p_post_id;
    return v_reward;
  end if;
  return 0;
end $$;
revoke all on function public.view_post(uuid) from public;
grant execute on function public.view_post(uuid) to anon, authenticated;

-- 4) 글쓴이 프로필 보기 (공개해도 되는 것만: 닉네임·아바타·회원유형·지역·가입일·글 수)
create or replace function public.get_public_profile(p_user uuid)
returns table (id uuid, nickname text, avatar jsonb, member_type text, region_name text, created_at timestamptz, post_count int)
language sql stable security definer set search_path = public as $$
  select p.id, p.nickname, p.avatar, p.member_type, r.name, p.created_at,
         (select count(*)::int from public.posts x where x.author_id = p.id and x.status = 'active')
    from public.profiles p
    left join public.regions r on r.code = p.region_code
   where p.id = p_user and p.onboarded;
$$;
revoke all on function public.get_public_profile(uuid) from public;
grant execute on function public.get_public_profile(uuid) to anon, authenticated;
