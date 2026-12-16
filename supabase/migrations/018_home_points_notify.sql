-- ============================================================
-- 018: 개인/소상공인/기업/소식 개념 삭제 + 포인트 정책 2차 + 하트 알림
--  1) 글의 "탭"(개인/소상공인/기업/소식), 회원 유형 개념 삭제 (칸은 남기되 더는 쓰지 않아요 → 옛 글은 그대로 보여요)
--  2) 끌어올리기 = 150P (24시간 1회, 최상단 노출)
--  3) 출석 랜덤 보너스: 기본 보너스에 +30P(1/60), 아주 드물게 +100P(1/500)
--  4) 내 광고에 하트가 오면 앱 안 알림 (같은 글의 하트는 한 줄로 묶음 → 알림 폭탄 방지)
--  5) 포인트 만료: 적립 14일 뒤 소멸 (곧 사라지는 포인트부터 먼저 사용) / 최대 보유 1,500P
-- 여러 번 실행해도 안전해요. (017 다음에 실행)
-- ============================================================

-- 0) 정책 숫자 (코드 수정 없이 값만 바꾸면 돼요)
insert into public.app_settings (key, value) values
  ('bump_cost', '150'),
  ('lucky_small_odds', '60'),        -- 출석 랜덤 +30P : 1/60
  ('point_cap', '1500'),             -- 최대 보유 포인트
  ('point_expire_days', '14'),       -- 적립 후 소멸까지 일수
  ('point_expire_warn_days', '3')    -- 소멸 며칠 전부터 안내할지
on conflict (key) do update set value = excluded.value;

-- 1) 포인트 "묶음"(적립 건) 정보: 얼마가 남았고 언제 사라지는지
alter table public.point_ledger add column if not exists remaining  integer not null default 0;
alter table public.point_ledger add column if not exists expires_at timestamptz;
create index if not exists point_ledger_lots_idx on public.point_ledger (user_id, expires_at) where remaining > 0;

-- 기존 회원: 지금 가진 포인트를 "이월 포인트" 1건으로 묶어서 14일 뒤부터 소멸 시작 (딱 1번만 실행됨)
do $$
begin
  if not exists (select 1 from public.app_settings where key = 'lots_migrated') then
    insert into public.point_ledger (user_id, delta, reason, remaining, expires_at)
    select id, 0, 'carryover', points, now() + make_interval(days => public.setting_int('point_expire_days', 14))
      from public.profiles where points > 0 and not is_admin;
    insert into public.app_settings (key, value) values ('lots_migrated', '1');
  end if;
end $$;

-- 2) 한도 안에서 더 받을 수 있는 포인트 (관리자는 무제한)
create or replace function public._cap_room(p_user uuid)
returns int language sql stable security definer set search_path = public as $$
  select case when is_admin then 1000000000
              else greatest(public.setting_int('point_cap', 1500) - points, 0) end
    from public.profiles where id = p_user;
$$;

-- 3) 만료된 포인트 소멸 (관리자 제외). 여러 번 불러도 안전
create or replace function public._expire_points(p_user uuid)
returns int language plpgsql security definer set search_path = public as $$
declare v_sum int;
begin
  if exists (select 1 from public.profiles where id = p_user and is_admin) then return 0; end if;
  perform 1 from public.profiles where id = p_user for update;
  select coalesce(sum(remaining), 0) into v_sum from public.point_ledger
   where user_id = p_user and remaining > 0 and expires_at <= now();
  if v_sum <= 0 then return 0; end if;
  update public.point_ledger set remaining = 0 where user_id = p_user and remaining > 0 and expires_at <= now();
  update public.profiles set points = greatest(points - v_sum, 0) where id = p_user;
  insert into public.point_ledger (user_id, delta, reason) values (p_user, -v_sum, 'point_expired');
  return v_sum;
end $$;

-- 4) 포인트 가감 (소멸·한도·임박 우선 차감 반영). 관리자의 차감 면제는 그대로
drop function if exists public._add_points(uuid, int, text, uuid);
drop function if exists public._add_points(uuid, int, text, uuid, jsonb);
create or replace function public._add_points(
  p_user uuid, p_delta int, p_reason text, p_ref uuid default null, p_meta jsonb default null, p_ignore_cap boolean default false
) returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_me public.profiles;
  v_give int; v_need int; v_take int; v_lot record;
begin
  select * into v_me from public.profiles where id = p_user for update;
  if not found then return false; end if;
  if p_delta = 0 then return true; end if;

  if v_me.is_admin then                       -- 관리자: 한도·소멸·차감 없음
    if p_delta < 0 then return true; end if;
    update public.profiles set points = points + p_delta where id = p_user;
    insert into public.point_ledger (user_id, delta, reason, ref_id, meta) values (p_user, p_delta, p_reason, p_ref, p_meta);
    return true;
  end if;

  perform public._expire_points(p_user);      -- 먼저 만료된 포인트 정리
  select points into v_me.points from public.profiles where id = p_user;

  if p_delta > 0 then
    v_give := case when p_ignore_cap then p_delta
                   else least(p_delta, greatest(public.setting_int('point_cap', 1500) - v_me.points, 0)) end;
    if v_give <= 0 then return true; end if;  -- 한도 도달: 더 받지 못해요 (화면에서 안내)
    update public.profiles set points = points + v_give where id = p_user;
    insert into public.point_ledger (user_id, delta, reason, ref_id, meta, remaining, expires_at)
    values (p_user, v_give, p_reason, p_ref, p_meta, v_give,
            case when coalesce(p_meta ->> 'paid', '') = 'true' then null   -- 유료 충전 포인트는 소멸 없음(확장용)
                 else now() + make_interval(days => public.setting_int('point_expire_days', 14)) end);
    return true;
  end if;

  -- 차감: 곧 사라질 포인트부터 먼저 사용
  if v_me.points + p_delta < 0 then return false; end if;
  v_need := -p_delta;
  for v_lot in select id, remaining from public.point_ledger
                where user_id = p_user and remaining > 0
                order by expires_at asc nulls last, id for update loop
    exit when v_need <= 0;
    v_take := least(v_lot.remaining, v_need);
    update public.point_ledger set remaining = remaining - v_take where id = v_lot.id;
    v_need := v_need - v_take;
  end loop;
  update public.profiles set points = points + p_delta where id = p_user;
  insert into public.point_ledger (user_id, delta, reason, ref_id, meta) values (p_user, p_delta, p_reason, p_ref, p_meta);
  return true;
end $$;
revoke all on function public._add_points(uuid, int, text, uuid, jsonb, boolean) from public, anon, authenticated;
revoke all on function public._cap_room(uuid) from public, anon, authenticated;
revoke all on function public._expire_points(uuid) from public, anon, authenticated;

-- 관리자 지급/회수는 한도에 걸리지 않게
create or replace function public.admin_grant_points(p_user uuid, p_delta int, p_memo text default null)
returns int language plpgsql security definer set search_path = public as $$
declare v_new int;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_delta is null or p_delta = 0 or abs(p_delta) > 1000000 then raise exception 'invalid_amount'; end if;
  if not exists (select 1 from public.profiles where id = p_user) then raise exception 'user_not_found'; end if;
  if not public._add_points(p_user, p_delta, 'admin_grant', null, null, true) then raise exception 'not_enough_points'; end if;
  select points into v_new from public.profiles where id = p_user;
  return v_new;
end $$;

-- 내 정보를 불러올 때마다 만료 포인트를 정리해서 화면 숫자가 항상 맞게
create or replace function public.get_my_profile()
returns setof public.profiles language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  perform public._ensure_profile(auth.uid());
  perform public._expire_points(auth.uid());
  return query select * from public.profiles where id = auth.uid();
end $$;

-- 화면용 포인트 상태: 한도·곧 사라질 포인트
create or replace function public.get_point_status()
returns json language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_warn int := public.setting_int('point_expire_warn_days', 3);
  v_soon int; v_next timestamptz;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  perform public._expire_points(v_uid);
  select * into v_me from public.profiles where id = v_uid;
  if not found then raise exception 'no_profile'; end if;
  select coalesce(sum(remaining), 0), min(expires_at) into v_soon, v_next from public.point_ledger
   where user_id = v_uid and remaining > 0 and expires_at <= now() + make_interval(days => v_warn);
  return json_build_object(
    'points', v_me.points, 'cap', public.setting_int('point_cap', 1500),
    'at_cap', (not v_me.is_admin) and v_me.points >= public.setting_int('point_cap', 1500),
    'expire_days', public.setting_int('point_expire_days', 14),
    'expiring', case when v_me.is_admin then 0 else v_soon end,
    'expiring_at', case when v_me.is_admin or v_soon = 0 then null else v_next end);
end $$;
revoke all on function public.get_point_status() from public, anon, authenticated;
grant execute on function public.get_point_status() to authenticated;

-- 5) 출석체크: 기본 보너스 + (연속 보너스) + 랜덤 보너스. 한도에 걸리면 받은 만큼만 지급하고 알려 줘요
create or replace function public.claim_login_bonus()
returns json language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_today date := public.kst_today();
  v_base int := public.setting_int('login_bonus', 50);
  v_days int := greatest(public.setting_int('streak_days', 7), 1);
  v_sbonus int := public.setting_int('streak_bonus', 60);
  v_small int := public.setting_int('lucky_small_bonus', 30);
  v_small_odds int := greatest(public.setting_int('lucky_small_odds', 60), 1);
  v_big int := public.setting_int('lucky_big_bonus', 100);
  v_big_odds int := greatest(public.setting_int('lucky_big_odds', 500), 1);
  v_streak int;
  v_b int; v_sb int := 0; v_lucky int := 0;
  u double precision;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select * into v_me from public.profiles where id = v_uid and onboarded for update;
  if not found then return json_build_object('claimed', false, 'total', 0, 'streak', 0); end if;
  if v_me.last_login_bonus is not null and v_me.last_login_bonus >= v_today then
    return json_build_object('claimed', false, 'total', 0, 'streak', v_me.login_streak);
  end if;

  perform public._expire_points(v_uid);
  v_streak := case when v_me.last_login_bonus = v_today - 1 then v_me.login_streak + 1 else 1 end;
  update public.profiles set last_login_bonus = v_today, login_streak = v_streak where id = v_uid;

  v_b := least(v_base, public._cap_room(v_uid));
  if v_b > 0 then perform public._add_points(v_uid, v_b, 'login_bonus'); end if;
  if v_streak % v_days = 0 then
    v_sb := least(v_sbonus, public._cap_room(v_uid));
    if v_sb > 0 then perform public._add_points(v_uid, v_sb, 'login_streak'); end if;
  end if;

  -- 랜덤 추첨 (하루 1번, 기본 보너스에 더해서): 큰 상 1/500 → +100P, 작은 상 1/60 → +30P
  u := random();
  if u < 1.0 / v_big_odds then v_lucky := v_big;
  elsif u < 1.0 / v_big_odds + 1.0 / v_small_odds then v_lucky := v_small;
  end if;
  v_lucky := least(v_lucky, public._cap_room(v_uid));
  if v_lucky > 0 then perform public._add_points(v_uid, v_lucky, 'login_lucky'); end if;

  return json_build_object('claimed', true, 'base', v_b, 'streak', v_streak,
    'streak_bonus', v_sb, 'lucky', v_lucky, 'total', v_b + v_sb + v_lucky,
    'capped', public._cap_room(v_uid) = 0 and not v_me.is_admin);
end $$;
revoke execute on function public.claim_login_bonus() from public, anon;
grant execute on function public.claim_login_bonus() to authenticated;

-- 글 열람 포인트: 한도에 도달했으면 받을 수 없어요 (버튼은 눌려도 "받지 않음" 처리 → 나중에 포인트를 쓰고 다시 받을 수 있어요)
create or replace function public.claim_view_reward(p_post_id uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_author uuid;
  v_reward int := public.setting_int('view_click_reward', 4);
  v_cap int := public.setting_int('view_click_daily_cap', 20);
  v_delay int := public.setting_int('view_click_delay_sec', 3);
  v_seen timestamptz; v_done boolean; v_today int; v_room int;
begin
  if v_uid is null then raise exception 'login_required'; end if;
  select author_id into v_author from public.posts where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;
  if v_author = v_uid then raise exception 'own_post'; end if;
  perform 1 from public.profiles where id = v_uid for update;      -- 같은 회원의 동시 클릭을 한 줄로 세움
  perform public._expire_points(v_uid);
  select seen_at, rewarded into v_seen, v_done from public.post_views
   where user_id = v_uid and post_id = p_post_id for update;
  if not found then raise exception 'too_early'; end if;
  if v_done then raise exception 'already_claimed'; end if;
  if now() - v_seen < make_interval(secs => v_delay) then raise exception 'too_early'; end if;
  v_room := public._cap_room(v_uid);
  if v_room <= 0 then raise exception 'point_cap'; end if;
  select coalesce(sum(delta), 0) into v_today from public.point_ledger
   where user_id = v_uid and reason = 'view_click' and created_at >= (public.kst_today())::timestamp at time zone 'Asia/Seoul';
  if v_today + v_reward > v_cap then raise exception 'daily_cap'; end if;
  v_reward := least(v_reward, v_room);
  update public.post_views set rewarded = true, viewed_on = public.kst_today() where user_id = v_uid and post_id = p_post_id;
  perform public._add_points(v_uid, v_reward, 'view_click', p_post_id);
  return v_reward;
end $$;

-- 6) 개인/소상공인/기업/소식 개념 삭제
-- 6-1) 프로필 완성 = 닉네임 + 지역 + 관심분야 1개 이상 (회원 유형은 더 이상 안 물어봐요)
create or replace function public._check_profile_complete(p_uid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.profiles;
begin
  select * into v from public.profiles where id = p_uid for update;
  if not found or not v.onboarded or v.profile_bonus_at is not null then return; end if;
  if coalesce(btrim(v.nickname), '') = '' or v.region_code is null
     or cardinality(coalesce(v.interests, '{}')) < 1 then return; end if;
  update public.profiles set profile_bonus_at = now() where id = p_uid;
  perform public._add_points(p_uid, public.setting_int('profile_bonus', 100), 'profile_bonus');
  perform public._pay_referrer(p_uid);
end $$;
revoke all on function public._check_profile_complete(uuid) from public, anon, authenticated;

-- 6-2) 가입: 회원 유형 없이 (예전 앱이 값을 보내도 무시)
create or replace function public.complete_onboarding(
  p_name text, p_nickname text, p_member_type text, p_region_code text,
  p_interests text[], p_avatar jsonb, p_referral_code text default null
) returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_ref public.profiles;
  v_new_bonus int := public.setting_int('referral_new_bonus', 500);
  v_max int := public.setting_int('referral_max', 30);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  perform public._ensure_profile(v_uid);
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
     set name = p_name, nickname = p_nickname,
         region_code = p_region_code, interests = p_interests, avatar = p_avatar, onboarded = true
   where id = v_uid;

  perform public._add_points(v_uid, public.setting_int('signup_bonus', 200), 'signup_bonus');

  if p_referral_code is not null and btrim(p_referral_code) <> '' then
    select * into v_ref from public.profiles where referral_code = lower(btrim(p_referral_code));
    if found and v_ref.id <> v_uid and v_ref.onboarded
       and (select count(*) from public.referrals where referrer_id = v_ref.id) < v_max then
      insert into public.referrals (referred_id, referrer_id) values (v_uid, v_ref.id);
      update public.profiles set referred_by = v_ref.id where id = v_uid;
      perform public._add_points(v_uid, v_new_bonus, 'referral_welcome', v_ref.id);
    end if;
  end if;

  perform public._check_profile_complete(v_uid);
end $$;

-- 6-3) 광고 등록: 탭 없이 (예전 앱이 탭 값을 보내도 무시). 칸은 호환용으로 'personal' 고정
create or replace function public.create_post(
  p_tab text, p_content text, p_category text, p_region_code text, p_image_paths text[],
  p_place_name text, p_lat double precision, p_lng double precision, p_reward_level int
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_cost int := public.setting_int('post_cost', 300);
  v_id uuid;
  v_img text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select * into v_me from public.profiles where id = v_uid for update;
  if not found or not v_me.onboarded then raise exception 'not_onboarded'; end if;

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

  if not v_me.is_admin then
    if (select count(*) from public.posts where author_id = v_uid and created_at > now() - interval '24 hours') >= 10 then
      raise exception 'daily_post_limit';
    end if;
    if not public._add_points(v_uid, -v_cost, 'post_cost') then raise exception 'not_enough_points'; end if;
  end if;

  insert into public.posts (author_id, tab, content, category, region_code, image_paths, place_name, lat, lng, reward_level)
  values (v_uid, 'personal', p_content, p_category, p_region_code, p_image_paths,
          nullif(left(btrim(coalesce(p_place_name, '')), 80), ''), p_lat, p_lng, 0)
  returning id into v_id;
  perform public._pay_referrer(v_uid);
  return v_id;
end $$;

-- 6-4) 홈 섹션: "새로 올라온 광고" 가로줄 삭제 (아래 전체 광고가 그 역할) → 서버 응답도 가벼워져요
create or replace function public.get_home_sections()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_days int := public.setting_int('post_expire_days', 10);
  v_rc text; v_gu text; v_gname text; v_cnt int := 0;
  v_near jsonb := null;
  v_res jsonb;
begin
  if v_uid is not null then
    select region_code into v_rc from public.profiles where id = v_uid;
  end if;
  if v_rc is not null and v_rc <> '' then
    v_gu := coalesce(substring(v_rc from '^[^-]+-[^-]+'), v_rc);
    select name into v_gname from public.regions where code = v_gu;
    select count(*) into v_cnt from public.posts p
     where p.status = 'active' and p.region_code like v_gu || '%'
       and coalesce(p.bumped_at, p.created_at) > now() - make_interval(days => v_days);
    v_near := jsonb_build_object('code', v_gu, 'name', coalesce(v_gname, ''), 'count', v_cnt);
  end if;

  with vis as (
    select p.id, p.category, left(p.content, 120) as content, p.image_paths[1:1] as image_paths,
           p.region_code, r.name as region_name, p.view_count, p.like_count, p.comment_count,
           coalesce(p.bumped_at, p.created_at) as sort_at,
           (p.view_count + p.like_count * 5 + p.comment_count * 3) as score
      from public.posts p
      left join public.regions r on r.code = p.region_code
     where p.status = 'active'
       and coalesce(p.bumped_at, p.created_at) > now() - make_interval(days => v_days)
       and (v_uid is null or not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = p.author_id))
  )
  select jsonb_build_object(
    'hot', coalesce((select jsonb_agg(to_jsonb(x) order by x.score desc, x.sort_at desc)
                       from (select * from vis order by score desc, sort_at desc limit 5) x), '[]'::jsonb),
    'discover', (select to_jsonb(x) from (select * from vis where cardinality(image_paths) > 0
                  order by md5(id::text || public.kst_today()::text) limit 1) x),
    'top_views', coalesce((select jsonb_agg(to_jsonb(x) order by x.view_count desc, x.sort_at desc)
                             from (select * from vis order by view_count desc, sort_at desc limit 5) x), '[]'::jsonb),
    'top_event', coalesce((select jsonb_agg(to_jsonb(x) order by x.score desc, x.sort_at desc)
                             from (select * from vis where category = 'event' order by score desc, sort_at desc limit 5) x), '[]'::jsonb),
    'searches', coalesce((select jsonb_agg(x.term order by x.c desc, x.term)
                            from (select term, sum(cnt) as c from public.search_terms
                                   where day >= public.kst_today() - 6 group by term order by c desc, term limit 8) x), '[]'::jsonb),
    'nearby', v_near
  ) into v_res from (select 1) one;
  return v_res;
end $$;
revoke all on function public.get_home_sections() from public, anon, authenticated;
grant execute on function public.get_home_sections() to anon, authenticated;

-- 7) 앱 안 알림 (하트) --------------------------------------------------------------------
-- 규칙: ① 같은 글에 하트가 여러 개 와도 "읽기 전"까지는 알림 1줄로 묶고 개수만 올려요
--       ② 같은 사람이 하트를 껐다 켜도 한 번만 세요  ③ 내 글에 내가 누른 하트·내가 차단한 사람의 하트는 알림 없음
--       ④ 알림 표는 잠겨 있어서(RLS) 본인도 직접 못 건드리고, 아래 함수로만 읽고 "읽음" 처리해요 → 남의 알림은 볼 수도 지울 수도 없어요
create table if not exists public.notifications (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  kind       text not null check (kind in ('like')),
  post_id    uuid not null references public.posts(id) on delete cascade,
  count      int not null default 1 check (count >= 1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  read_at    timestamptz
);
create unique index if not exists notifications_open_uidx on public.notifications (user_id, kind, post_id) where read_at is null;
create index if not exists notifications_user_idx on public.notifications (user_id, updated_at desc);
alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;     -- 정책(policy)도 권한도 없음 = 직접 접근 전부 차단

create table if not exists public.like_notified (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  primary key (post_id, user_id)
);
alter table public.like_notified enable row level security;
revoke all on public.like_notified from anon, authenticated;

create or replace function public.toggle_like(p_post_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_author uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  delete from public.likes where post_id = p_post_id and user_id = v_uid;
  if found then return false; end if;
  select author_id into v_author from public.posts where id = p_post_id and status = 'active';
  if not found then return true; end if;
  insert into public.likes (post_id, user_id) values (p_post_id, v_uid) on conflict do nothing;
  if v_author <> v_uid and not exists (select 1 from public.blocks where blocker_id = v_author and blocked_id = v_uid) then
    insert into public.like_notified (post_id, user_id) values (p_post_id, v_uid) on conflict do nothing;
    if found then   -- 이 사람이 이 글에 처음 누른 하트일 때만 알림에 반영
      insert into public.notifications (user_id, kind, post_id) values (v_author, 'like', p_post_id)
      on conflict (user_id, kind, post_id) where read_at is null
      do update set count = public.notifications.count + 1, updated_at = now();
    end if;
  end if;
  return true;
end $$;

create or replace function public.get_notifications(p_limit int default 30)
returns json language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if random() < 0.05 then   -- 읽은 지 30일 지난 알림은 가끔 정리 (저장공간 절약)
    delete from public.notifications where user_id = v_uid and read_at is not null and read_at < now() - interval '30 days';
  end if;
  return json_build_object(
    'unread', (select coalesce(sum(1), 0) from public.notifications where user_id = v_uid and read_at is null),
    'items', coalesce((select json_agg(x) from (
        select n.id, n.kind, n.post_id, n.count, n.updated_at, (n.read_at is not null) as read, left(p.content, 80) as content
          from public.notifications n join public.posts p on p.id = n.post_id
         where n.user_id = v_uid
         order by n.updated_at desc limit least(greatest(coalesce(p_limit, 30), 1), 50)) x), '[]'::json));
end $$;

create or replace function public.mark_notifications_read()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  update public.notifications set read_at = now() where user_id = auth.uid() and read_at is null;
end $$;

revoke all on function public.get_notifications(int) from public, anon, authenticated;
revoke all on function public.mark_notifications_read() from public, anon, authenticated;
grant execute on function public.get_notifications(int) to authenticated;
grant execute on function public.mark_notifications_read() to authenticated;
