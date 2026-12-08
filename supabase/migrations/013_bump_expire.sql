-- ============================================================
-- 013: 끌어올리기(24시간 뒤 목록 맨 위로) + 노출 기간 10일
-- (여러 번 실행해도 안전해요)
-- ============================================================
alter table public.posts add column if not exists bumped_at timestamptz;
update public.posts set bumped_at = created_at where bumped_at is null;
alter table public.posts alter column bumped_at set default now();
create index if not exists posts_feed_bump_idx on public.posts (status, bumped_at desc);

insert into public.app_settings(key, value) values ('post_expire_days', '10'), ('bump_hours', '24')
  on conflict (key) do nothing;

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
   where p_cursor_rank is null
      or b.rk > p_cursor_rank
      or (b.rk = p_cursor_rank and b.sort_at < p_cursor_at)
   order by b.rk, b.sort_at desc
   limit v_lim;
end $$;


drop function if exists public.get_post(uuid);
create or replace function public.get_post(p_id uuid)
returns table (
  id uuid, author_id uuid, nickname text, avatar jsonb, tab text, category text,
  region_code text, region_name text, content text, image_paths text[], place_name text,
  lat double precision, lng double precision, reward_level smallint,
  view_count int, like_count int, comment_count int, created_at timestamptz,
  liked boolean, is_mine boolean, bumped_at timestamptz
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
         coalesce(p.author_id = v_uid, false), coalesce(p.bumped_at, p.created_at)
    from public.posts p
    join public.profiles u on u.id = p.author_id
    left join public.regions r on r.code = p.region_code
   where p.id = p_id
     and (p.status = 'active' or (v_uid is not null and (p.author_id = v_uid or public.is_admin())));
end $$;


grant execute on function public.get_feed(text, text, text, text, int, timestamptz, int) to anon, authenticated;
grant execute on function public.get_post(uuid) to anon, authenticated;

-- 끌어올리기: 내 글만, 마지막 올림(또는 등록) 후 24시간이 지났을 때만. 올리면 노출 기간도 새로 10일
create or replace function public.bump_post(p_post_id uuid)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_last timestamptz;
  v_hours int := public.setting_int('bump_hours', 24);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select coalesce(bumped_at, created_at) into v_last from public.posts
   where id = p_post_id and author_id = v_uid and status = 'active' for update;
  if not found then raise exception 'forbidden'; end if;
  if now() - v_last < make_interval(hours => v_hours) then raise exception 'bump_too_soon'; end if;
  update public.posts set bumped_at = now() where id = p_post_id;
  return now();
end $$;
revoke all on function public.bump_post(uuid) from public, anon;
grant execute on function public.bump_post(uuid) to authenticated;
