-- ============================================================
-- 003_functions.sql  :  서버 안에서만 돌아가는 "기능 버튼"(RPC)
--
-- 포인트 지급·글 등록·친구 추천처럼 "조작되면 안 되는 일"은 전부 여기서 처리해요.
-- 앱(프론트)은 이 버튼을 "눌러 달라"고 요청만 하고, 계산과 검사는 서버가 해요.
-- ============================================================

-- 공통 도우미 ---------------------------------------------------------------
create or replace function public.kst_today()
returns date language sql stable as $$ select (now() at time zone 'Asia/Seoul')::date $$;

create or replace function public.setting_int(p_key text, p_default int)
returns int language sql stable security definer set search_path = public as $$
  select coalesce((select value::int from public.app_settings where key = p_key), p_default)
$$;

-- 포인트 더하기/빼기 (잔액이 0 미만이 되면 실패하고 false) + 내역 기록
create or replace function public._add_points(p_user uuid, p_delta int, p_reason text, p_ref uuid default null)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set points = points + p_delta
   where id = p_user and points + p_delta >= 0;
  if not found then
    return false;
  end if;
  insert into public.point_ledger (user_id, delta, reason, ref_id) values (p_user, p_delta, p_reason, p_ref);
  return true;
end $$;

-- 아바타 검사: 허용된 항목만, 잠긴 유료 아이템은 못 씀 -----------------------------------
create or replace function public._check_avatar(p_user uuid, p_avatar jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_key text;
begin
  if p_avatar is null or jsonb_typeof(p_avatar) <> 'object' or length(p_avatar::text) > 400 then
    raise exception 'invalid_avatar';
  end if;
  for r in select key, value from jsonb_each_text(p_avatar) loop
    if r.key not in ('face','skin','hair','hairColor','brow','eye','mouth','blush','top','topColor','cap','glasses','bag') then
      raise exception 'invalid_avatar';
    end if;
    if r.key in ('cap', 'glasses', 'bag') then
      if r.value not in ('true', 'false') then raise exception 'invalid_avatar'; end if;
      v_key := case when r.value = 'true' then r.key || ':1' else null end;
    else
      if r.value !~ '^[0-9]{1,2}$' then raise exception 'invalid_avatar'; end if;
      v_key := r.key || ':' || (r.value::int)::text;
    end if;
    if v_key is not null then
      if not exists (select 1 from public.avatar_items i where i.key = v_key and i.active) then
        raise exception 'invalid_avatar';
      end if;
      if exists (
        select 1 from public.avatar_items i
         where i.key = v_key and i.is_premium
           and not exists (select 1 from public.user_items u where u.user_id = p_user and u.item_key = v_key)
      ) then
        raise exception 'premium_item_locked';
      end if;
    end if;
  end loop;
end $$;

-- 내 프로필(전체 칸) 가져오기 -------------------------------------------------------------
create or replace function public.get_my_profile()
returns setof public.profiles language sql stable security definer set search_path = public as $$
  select * from public.profiles where id = auth.uid()
$$;

-- 하루 한 번 로그인 보너스 (KST 기준 날짜) --------------------------------------------------
create or replace function public.claim_login_bonus()
returns int language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_bonus int := public.setting_int('login_bonus', 50);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  update public.profiles set last_login_bonus = public.kst_today()
   where id = v_uid and onboarded
     and (last_login_bonus is null or last_login_bonus < public.kst_today());
  if not found then return 0; end if;
  perform public._add_points(v_uid, v_bonus, 'login_bonus');
  return v_bonus;
end $$;

-- 가입 완료(이름·닉네임·회원유형·지역·관심분야·아바타·추천코드) ------------------------------------
create or replace function public.complete_onboarding(
  p_name text, p_nickname text, p_member_type text, p_region_code text,
  p_interests text[], p_avatar jsonb, p_referral_code text default null
) returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_ref public.profiles;
  v_bonus int := public.setting_int('referral_bonus', 200);
  v_max int := public.setting_int('referral_max', 30);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select * into v_me from public.profiles where id = v_uid for update;
  if not found then raise exception 'no_profile'; end if;
  if v_me.onboarded then raise exception 'already_onboarded'; end if;

  p_name := btrim(coalesce(p_name, ''));
  p_nickname := btrim(coalesce(p_nickname, ''));
  if char_length(p_name) not between 1 and 30 then raise exception 'invalid_name'; end if;
  if p_nickname !~ '^[0-9A-Za-z가-힣_]{2,12}$' then raise exception 'invalid_nickname'; end if;
  if exists (select 1 from public.profiles where lower(nickname) = lower(p_nickname) and id <> v_uid) then
    raise exception 'nickname_taken';
  end if;
  if p_member_type is null or p_member_type not in ('personal', 'business', 'company') then
    raise exception 'invalid_member_type';
  end if;
  if not exists (select 1 from public.regions where code = p_region_code and level >= 2) then
    raise exception 'invalid_region';
  end if;
  p_interests := coalesce(p_interests, '{}');
  if cardinality(p_interests) > 8
     or exists (select 1 from unnest(p_interests) i where i not in (select id from public.categories)) then
    raise exception 'invalid_interests';
  end if;
  perform public._check_avatar(v_uid, p_avatar);

  update public.profiles
     set name = p_name, nickname = p_nickname, member_type = p_member_type,
         region_code = p_region_code, interests = p_interests, avatar = p_avatar, onboarded = true
   where id = v_uid;

  -- 친구 추천: 한 번만, 본인 코드 불가, 추천인당 최대 v_max 명
  if p_referral_code is not null and btrim(p_referral_code) <> '' then
    select * into v_ref from public.profiles where referral_code = lower(btrim(p_referral_code));
    if found and v_ref.id <> v_uid and v_ref.onboarded
       and (select count(*) from public.referrals where referrer_id = v_ref.id) < v_max then
      insert into public.referrals (referred_id, referrer_id) values (v_uid, v_ref.id);
      update public.profiles set referred_by = v_ref.id where id = v_uid;
      perform public._add_points(v_ref.id, v_bonus, 'referral_referrer', v_uid);
      perform public._add_points(v_uid, v_bonus, 'referral_welcome', v_ref.id);
    end if;
  end if;
end $$;

-- 프로필 일부만 수정 (넘긴 칸만 바뀜 = "부분 저장") -----------------------------------------------
create or replace function public.update_profile(
  p_nickname text default null, p_member_type text default null,
  p_region_code text default null, p_interests text[] default null
) returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_nickname is not null then
    p_nickname := btrim(p_nickname);
    if p_nickname !~ '^[0-9A-Za-z가-힣_]{2,12}$' then raise exception 'invalid_nickname'; end if;
    if exists (select 1 from public.profiles where lower(nickname) = lower(p_nickname) and id <> v_uid) then
      raise exception 'nickname_taken';
    end if;
  end if;
  if p_member_type is not null and p_member_type not in ('personal', 'business', 'company') then
    raise exception 'invalid_member_type';
  end if;
  if p_region_code is not null
     and not exists (select 1 from public.regions where code = p_region_code and level >= 2) then
    raise exception 'invalid_region';
  end if;
  if p_interests is not null
     and (cardinality(p_interests) > 8
          or exists (select 1 from unnest(p_interests) i where i not in (select id from public.categories))) then
    raise exception 'invalid_interests';
  end if;
  update public.profiles set
    nickname    = coalesce(p_nickname, nickname),
    member_type = coalesce(p_member_type, member_type),
    region_code = coalesce(p_region_code, region_code),
    interests   = coalesce(p_interests, interests)
  where id = v_uid and onboarded;
end $$;

-- 아바타 변경 (가입 후에는 포인트 차감) ---------------------------------------------------------
create or replace function public.change_avatar(p_avatar jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_cost int := public.setting_int('avatar_change_cost', 150);
  v_points int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  perform public._check_avatar(v_uid, p_avatar);
  if not public._add_points(v_uid, -v_cost, 'avatar_change') then
    raise exception 'not_enough_points';
  end if;
  update public.profiles set avatar = p_avatar where id = v_uid returning points into v_points;
  return v_points;
end $$;

-- 무료 등록 가능 여부 -------------------------------------------------------------------------
create or replace function public.get_post_quota()
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_last timestamptz;
  v_points int;
  v_cd int := public.setting_int('ad_cooldown_hours', 24);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select last_free_post_at, points into v_last, v_points from public.profiles where id = v_uid;
  return json_build_object(
    'free_available', v_last is null or v_last + make_interval(hours => v_cd) <= now(),
    'next_free_at', case when v_last is null then null else v_last + make_interval(hours => v_cd) end,
    'extra_cost', public.setting_int('extra_post_cost', 100),
    'points', coalesce(v_points, 0)
  );
end $$;

-- 글 등록: 주기마다 1번은 무료, 그 외에는 포인트 차감. 검사는 전부 서버에서 ----------------------------------
create or replace function public.create_post(
  p_tab text, p_content text, p_category text, p_region_code text, p_image_paths text[],
  p_place_name text, p_lat double precision, p_lng double precision, p_reward_level int
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_cd int := public.setting_int('ad_cooldown_hours', 24);
  v_cost int := public.setting_int('extra_post_cost', 100);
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
  p_region_code := coalesce(p_region_code, v_me.region_code);
  if not exists (select 1 from public.regions where code = p_region_code) then raise exception 'invalid_region'; end if;
  p_image_paths := coalesce(p_image_paths, '{}');
  if cardinality(p_image_paths) > 5 then raise exception 'too_many_images'; end if;
  foreach v_img in array p_image_paths loop
    if v_img !~ ('^' || v_uid::text || '/[0-9a-fA-F-]{36}\.(webp|jpg)$') then raise exception 'invalid_image_path'; end if;
  end loop;
  if (p_lat is null) <> (p_lng is null) then raise exception 'invalid_location'; end if;
  if p_reward_level is null or p_reward_level not between 0 and 5 then raise exception 'invalid_reward_level'; end if;

  -- 도배 방지: 24시간에 최대 10개
  if (select count(*) from public.posts where author_id = v_uid and created_at > now() - interval '24 hours') >= 10 then
    raise exception 'daily_post_limit';
  end if;

  if v_me.last_free_post_at is null or v_me.last_free_post_at + make_interval(hours => v_cd) <= now() then
    update public.profiles set last_free_post_at = now() where id = v_uid;
  else
    if not public._add_points(v_uid, -v_cost, 'extra_post') then raise exception 'not_enough_points'; end if;
  end if;

  insert into public.posts (author_id, tab, content, category, region_code, image_paths, place_name, lat, lng, reward_level)
  values (v_uid, p_tab, p_content, p_category, p_region_code, p_image_paths,
          nullif(left(btrim(coalesce(p_place_name, '')), 80), ''), p_lat, p_lng, p_reward_level)
  returning id into v_id;
  return v_id;
end $$;

-- 피드(목록): 필요한 칸만, 20개씩. 내 지역 글이 먼저 ---------------------------------------------------------
-- 정렬 순서: 같은 동(0) → 같은 구(1) → 같은 시/도(2) → 그 외(3), 같은 단계 안에서는 최신순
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
  v_uid uuid := auth.uid();
  v_rc text;
  v_lim int := least(greatest(coalesce(p_limit, 20), 1), 30);
  v_q text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select pr.region_code into v_rc from public.profiles pr where pr.id = v_uid;
  if p_region is not null and p_region !~ '^[A-Za-z0-9-]{1,20}$' then p_region := null; end if;
  v_q := nullif(btrim(coalesce(p_query, '')), '');
  if v_q is not null then
    v_q := replace(replace(replace(left(v_q, 30), '\', '\\'), '%', '\%'), '_', '\_');
  end if;

  return query
  with base as (
    select p.*,
      (case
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
      and not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = p.author_id)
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

-- 글 한 개 자세히 ---------------------------------------------------------------------------------------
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
  if v_uid is null then raise exception 'not_authenticated'; end if;
  return query
  select p.id, p.author_id, u.nickname, u.avatar, p.tab, p.category, p.region_code, r.name,
         p.content, p.image_paths, p.place_name, p.lat, p.lng, p.reward_level,
         p.view_count, p.like_count, p.comment_count, p.created_at,
         exists (select 1 from public.likes l where l.post_id = p.id and l.user_id = v_uid),
         p.author_id = v_uid
    from public.posts p
    join public.profiles u on u.id = p.author_id
    left join public.regions r on r.code = p.region_code
   where p.id = p_id
     and (p.status = 'active' or p.author_id = v_uid or public.is_admin());
end $$;

-- 댓글 목록 -------------------------------------------------------------------------------------------------
create or replace function public.get_comments(p_post_id uuid)
returns table (
  id uuid, author_id uuid, nickname text, avatar jsonb, content text, created_at timestamptz, is_mine boolean
) language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  return query
  select c.id, c.author_id, u.nickname, u.avatar, c.content, c.created_at, c.author_id = v_uid
    from public.comments c
    join public.profiles u on u.id = c.author_id
    join public.posts p on p.id = c.post_id
   where c.post_id = p_post_id
     and (p.status = 'active' or p.author_id = v_uid or public.is_admin())
     and not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = c.author_id)
   order by c.created_at
   limit 100;
end $$;

-- 좋아요 켜기/끄기 ---------------------------------------------------------------------------------------------
create or replace function public.toggle_like(p_post_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  delete from public.likes where post_id = p_post_id and user_id = v_uid;
  if found then return false; end if;
  insert into public.likes (post_id, user_id)
  select p_post_id, v_uid from public.posts where id = p_post_id and status = 'active'
  on conflict do nothing;
  return true;
end $$;

-- 글 열람 + 열람 보상 --------------------------------------------------------------------------------------------
-- 규칙: ① 내 글은 보상 없음 ② 같은 글은 평생 1번 ③ 하루 보상 횟수 제한
--       ④ 보상 포인트는 "글쓴이가 정한 단계(1~5) x 10P" 이고, 글쓴이 포인트에서 빠져나감 (잔액 부족이면 보상 0)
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
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select author_id, reward_level into v_author, v_level
    from public.posts where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;
  if v_author = v_uid then return 0; end if;

  insert into public.post_views (user_id, post_id) values (v_uid, p_post_id) on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return 0; end if;          -- 이미 본 글

  update public.posts set view_count = view_count + 1 where id = p_post_id;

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

-- ============================================================
-- 관리자 전용 기능 (함수 안에서 매번 "진짜 관리자인지" 서버가 확인)
-- 관리자 지정 방법: Supabase SQL Editor 에서
--   update public.profiles set is_admin = true where id = '내 user id';
-- ============================================================
create or replace function public.admin_stats()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return json_build_object(
    'users', (select count(*) from public.profiles where onboarded),
    'posts', (select count(*) from public.posts where status = 'active'),
    'hidden_posts', (select count(*) from public.posts where status = 'hidden'),
    'open_reports', (select count(*) from public.reports where not handled)
  );
end $$;

create or replace function public.admin_list_reports(p_limit int default 50)
returns table (
  report_id uuid, post_id uuid, reason text, detail text, handled boolean, created_at timestamptz,
  post_preview text, post_status text, post_author text, reporter text
) language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return query
  select rp.id, rp.post_id, rp.reason, rp.detail, rp.handled, rp.created_at,
         left(p.content, 120), p.status, au.nickname, rt.nickname
    from public.reports rp
    join public.posts p on p.id = rp.post_id
    join public.profiles au on au.id = p.author_id
    join public.profiles rt on rt.id = rp.reporter_id
   order by rp.handled, rp.created_at desc
   limit least(greatest(coalesce(p_limit, 50), 1), 200);
end $$;

create or replace function public.admin_set_post_status(p_post_id uuid, p_status text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_status not in ('active', 'hidden') then raise exception 'invalid_status'; end if;
  update public.posts set status = p_status where id = p_post_id;
end $$;

create or replace function public.admin_mark_report_handled(p_report_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  update public.reports set handled = true where id = p_report_id;
end $$;

-- ============================================================
-- 함수 실행 권한: 기본은 전부 금지 → 필요한 것만 "로그인한 사용자"에게 허용
-- ============================================================
revoke execute on all functions in schema public from public, anon, authenticated;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;

grant execute on function public.is_admin() to authenticated;
grant execute on function public.get_my_profile() to authenticated;
grant execute on function public.claim_login_bonus() to authenticated;
grant execute on function public.complete_onboarding(text, text, text, text, text[], jsonb, text) to authenticated;
grant execute on function public.update_profile(text, text, text, text[]) to authenticated;
grant execute on function public.change_avatar(jsonb) to authenticated;
grant execute on function public.get_post_quota() to authenticated;
grant execute on function public.create_post(text, text, text, text, text[], text, double precision, double precision, int) to authenticated;
grant execute on function public.get_feed(text, text, text, text, int, timestamptz, int) to authenticated;
grant execute on function public.get_post(uuid) to authenticated;
grant execute on function public.get_comments(uuid) to authenticated;
grant execute on function public.toggle_like(uuid) to authenticated;
grant execute on function public.view_post(uuid) to authenticated;
grant execute on function public.admin_stats() to authenticated;
grant execute on function public.admin_list_reports(int) to authenticated;
grant execute on function public.admin_set_post_status(uuid, text) to authenticated;
grant execute on function public.admin_mark_report_handled(uuid) to authenticated;
