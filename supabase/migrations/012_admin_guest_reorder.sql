-- ============================================================
-- 012: 비회원 둘러보기 · 관리자 무제한 글쓰기 · 사진 순서 변경 · 관리자 포인트 지급
-- (여러 번 실행해도 안전해요)
-- ============================================================

-- 1) 비회원(로그인 전)도 "글 목록/글 보기/댓글 보기"만 가능 -------------------------------
--    쓰기(좋아요·댓글·글쓰기 등)는 여전히 로그인 필요. 직접 표(posts) 읽기는 계속 막혀 있어요.
-- (이미 있는 옛 버전의 반환 형태가 달라도 에러 나지 않도록, 먼저 지우고 다시 만들어요. 지워지는 건 함수 "껍데기"뿐이고 데이터는 그대로예요)
drop function if exists public.get_feed(text, text, text, text, int, timestamptz, int);
drop function if exists public.get_post(uuid);
drop function if exists public.get_comments(uuid);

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
    select p.*,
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
      and (p_tab is null or p.tab = p_tab)
      and (p_category is null or p.category = p_category)
      and (p_region is null or p.region_code like p_region || '%')
      and (v_q is null or p.content ilike '%' || v_q || '%')
      and (v_uid is null or not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = p.author_id))
  )
  select b.id, b.author_id, u.nickname, u.avatar, b.tab, b.category,
         b.region_code, r.name, left(b.content, 200), b.image_paths, b.place_name,
         b.reward_level, b.view_count, b.like_count, b.comment_count, b.created_at, b.rk
    from base b
    join public.profiles u on u.id = b.author_id
    left join public.regions r on r.code = b.region_code
   where p_cursor_rank is null
      or b.rk > p_cursor_rank
      or (b.rk = p_cursor_rank and b.created_at < p_cursor_at)
   order by b.rk, b.created_at desc
   limit v_lim;
end $$;

create or replace function public.get_post(p_id uuid)
returns table (
  id uuid, author_id uuid, nickname text, avatar jsonb, tab text, category text,
  region_code text, region_name text, content text, image_paths text[], place_name text,
  lat double precision, lng double precision, reward_level smallint,
  view_count int, like_count int, comment_count int, created_at timestamptz,
  liked boolean, is_mine boolean
) language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
begin
  return query
  select p.id, p.author_id, u.nickname, u.avatar, p.tab, p.category, p.region_code, r.name,
         p.content, p.image_paths, p.place_name, p.lat, p.lng, p.reward_level,
         p.view_count, p.like_count, p.comment_count, p.created_at,
         coalesce(exists (select 1 from public.likes l where l.post_id = p.id and l.user_id = v_uid), false),
         coalesce(p.author_id = v_uid, false)
    from public.posts p
    join public.profiles u on u.id = p.author_id
    left join public.regions r on r.code = p.region_code
   where p.id = p_id
     and (p.status = 'active' or (v_uid is not null and (p.author_id = v_uid or public.is_admin())));
end $$;

create or replace function public.get_comments(p_post_id uuid)
returns table (
  id uuid, author_id uuid, nickname text, avatar jsonb, content text, created_at timestamptz, is_mine boolean
) language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
begin
  return query
  select c.id, c.author_id, u.nickname, u.avatar, c.content, c.created_at, coalesce(c.author_id = v_uid, false)
    from public.comments c
    join public.profiles u on u.id = c.author_id
    join public.posts p on p.id = c.post_id
   where c.post_id = p_post_id
     and (p.status = 'active' or (v_uid is not null and (p.author_id = v_uid or public.is_admin())))
     and (v_uid is null or not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = c.author_id))
   order by c.created_at
   limit 100;
end $$;

grant execute on function public.get_feed(text, text, text, text, int, timestamptz, int) to anon, authenticated;
grant execute on function public.get_post(uuid) to anon, authenticated;
grant execute on function public.get_comments(uuid) to anon, authenticated;

-- 2) 글 등록: 관리자는 포인트 차감·하루 10개 제한 없음 (관리자 여부는 DB 표시로만 판단) ----------
create or replace function public.get_post_quota()
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_points int;
  v_cost int := public.setting_int('post_cost', 100);
  v_admin boolean;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select points, is_admin into v_points, v_admin from public.profiles where id = v_uid;
  v_admin := coalesce(v_admin, false);
  return json_build_object('cost', case when v_admin then 0 else v_cost end, 'points', coalesce(v_points, 0),
                           'can_afford', v_admin or coalesce(v_points, 0) >= v_cost, 'unlimited', v_admin);
end $$;

create or replace function public.create_post(
  p_tab text, p_content text, p_category text, p_region_code text, p_image_paths text[],
  p_place_name text, p_lat double precision, p_lng double precision, p_reward_level int
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_cost int := public.setting_int('post_cost', 100);
  v_id uuid;
  v_img text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select * into v_me from public.profiles where id = v_uid for update;
  if not found or not v_me.onboarded then raise exception 'not_onboarded'; end if;

  if p_tab is null or p_tab not in ('personal', 'business', 'company', 'news') then raise exception 'invalid_tab'; end if;
  p_content := btrim(coalesce(p_content, ''));
  if char_length(p_content) not between 1 and 2000 then raise exception 'invalid_content'; end if;
  if p_category is not null and not exists (select 1 from public.categories where id = p_category) then
    raise exception 'invalid_category';
  end if;
  -- 노출 지역: 시/도, 구/군, 동 어느 단계든 OK (regions 표에 있는 코드면 됨)
  p_region_code := coalesce(p_region_code, v_me.region_code);
  if not exists (select 1 from public.regions where code = p_region_code) then raise exception 'invalid_region'; end if;
  p_image_paths := coalesce(p_image_paths, '{}');
  if cardinality(p_image_paths) > 5 then raise exception 'too_many_images'; end if;
  foreach v_img in array p_image_paths loop
    if v_img !~ ('^' || v_uid::text || '/[0-9a-fA-F-]{36}\.(webp|jpg)$') then raise exception 'invalid_image_path'; end if;
  end loop;
  if (p_lat is null) <> (p_lng is null) then raise exception 'invalid_location'; end if;
  if p_reward_level is null or p_reward_level not between 0 and 5 then raise exception 'invalid_reward_level'; end if;

  if not v_me.is_admin then
    -- 도배 방지: 24시간에 최대 10개 (관리자는 제외)
    if (select count(*) from public.posts where author_id = v_uid and created_at > now() - interval '24 hours') >= 10 then
      raise exception 'daily_post_limit';
    end if;
    -- 일반 회원은 글 1개당 포인트 차감 (관리자는 무료)
    if not public._add_points(v_uid, -v_cost, 'post_cost') then raise exception 'not_enough_points'; end if;
  end if;

  insert into public.posts (author_id, tab, content, category, region_code, image_paths, place_name, lat, lng, reward_level)
  values (v_uid, p_tab, p_content, p_category, p_region_code, p_image_paths,
          nullif(left(btrim(coalesce(p_place_name, '')), 80), ''), p_lat, p_lng, p_reward_level)
  returning id into v_id;
  return v_id;
end $$;

-- 3) 사진 순서 바꾸기: 내 글만, "같은 사진들을 순서만" 바꿀 수 있어요 (사진을 끼워 넣거나 지우는 건 불가) ----
create or replace function public.reorder_post_images(p_post_id uuid, p_paths text[])
returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_cur text[];
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select image_paths into v_cur from public.posts where id = p_post_id and author_id = v_uid for update;
  if not found then raise exception 'forbidden'; end if;
  if p_paths is null or cardinality(p_paths) <> cardinality(v_cur)
     or (select array_agg(x order by x) from unnest(p_paths) x) is distinct from (select array_agg(x order by x) from unnest(v_cur) x) then
    raise exception 'invalid_image_order';
  end if;
  update public.posts set image_paths = p_paths where id = p_post_id;
end $$;
revoke all on function public.reorder_post_images(uuid, text[]) from public, anon;
grant execute on function public.reorder_post_images(uuid, text[]) to authenticated;

-- 4) 관리자: 회원 목록 + 포인트 지급/회수 ------------------------------------------------------
create or replace function public.admin_list_users(p_query text default null, p_limit int default 30)
returns table (id uuid, nickname text, email text, member_type text, points int, is_admin boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = public, auth as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  select p.id, p.nickname, u.email::text, p.member_type, p.points, p.is_admin, p.created_at
    from public.profiles p
    join auth.users u on u.id = p.id
   where p.onboarded
     and (v_q is null or p.nickname ilike '%' || v_q || '%' or u.email ilike '%' || v_q || '%')
   order by p.created_at desc
   limit least(greatest(coalesce(p_limit, 30), 1), 100);
end $$;

create or replace function public.admin_grant_points(p_user uuid, p_delta int, p_memo text default null)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_new int;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_delta is null or p_delta = 0 or abs(p_delta) > 1000000 then raise exception 'invalid_amount'; end if;
  if not exists (select 1 from public.profiles where id = p_user) then raise exception 'user_not_found'; end if;
  if not public._add_points(p_user, p_delta, 'admin_grant') then raise exception 'not_enough_points'; end if;
  select points into v_new from public.profiles where id = p_user;
  return v_new;
end $$;

revoke all on function public.admin_list_users(text, int) from public, anon;
revoke all on function public.admin_grant_points(uuid, int, text) from public, anon;
grant execute on function public.admin_list_users(text, int) to authenticated;
grant execute on function public.admin_grant_points(uuid, int, text) to authenticated;
grant execute on function public.get_post_quota() to authenticated;
grant execute on function public.create_post(text, text, text, text, text[], text, double precision, double precision, int) to authenticated;

-- 5) 관리자 지정: stppcom@gmail.com (이미 가입/로그인한 적이 있어야 적용돼요. 아직이면 로그인 후 이 줄만 다시 실행)
update public.profiles
   set is_admin = true
 where id = (select id from auth.users where lower(email) = 'stppcom@gmail.com' limit 1);
