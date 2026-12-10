-- ============================================================
-- 017: 포인트 정책 개편
--  가입 +200 / 프로필완성 +100 / 출석 +50 / 7일연속 +60 / 랜덤출석 현행 / 광고등록 -300
--  추천인 +1000 (피추천인 프로필완성 또는 첫 광고 때) / 추천가입인 +500 (가입 즉시)
--  글 열람 포인트 버튼 +4P (글당 1번, 하루 최대 20P, 글 진입 3초 뒤부터)
--  별(열람 보상 단계) 제도 폐지 → 다른 회원의 포인트를 깎거나 가져오는 기능 없음
--  유료 부스트·충전 확장용 자리(point_products, bump_cost, ledger.meta) 포함
-- 여러 번 실행해도 안전해요. (016 다음에 실행)
-- ============================================================

-- 1) 정책 숫자는 전부 app_settings (코드 수정 없이 값만 바꾸면 됨)
insert into public.app_settings (key, value) values
  ('signup_bonus', '200'), ('profile_bonus', '100'),
  ('login_bonus', '50'), ('streak_days', '7'), ('streak_bonus', '60'),
  ('referral_referrer_bonus', '1000'), ('referral_new_bonus', '500'),
  ('view_click_reward', '4'), ('view_click_daily_cap', '20'), ('view_click_delay_sec', '3'),
  ('post_cost', '300'), ('bump_cost', '0')
on conflict (key) do update set value = excluded.value;
delete from public.app_settings where key in ('view_reward_unit', 'daily_view_reward_cap');

-- 2) 칸 추가
alter table public.profiles   add column if not exists profile_bonus_at timestamptz;   -- 프로필 완성 보너스 지급 시각(1번만)
alter table public.referrals  add column if not exists rewarded_at timestamptz;         -- 추천인 보상 지급 시각(1번만)
alter table public.post_views add column if not exists seen_at timestamptz not null default now();  -- 글을 연 시각(버튼 활성 대기)
alter table public.point_ledger add column if not exists meta jsonb;                    -- 내역 부가정보(상품 등 확장용)
update public.profiles  set profile_bonus_at = now() where onboarded and profile_bonus_at is null;   -- 기존 회원 소급 지급 없음
update public.referrals set rewarded_at = created_at where rewarded_at is null;                       -- 기존 추천은 이미 지급됨

-- 3) 별 제도 폐지
update public.posts set reward_level = 0 where reward_level <> 0;
revoke update (reward_level) on public.posts from authenticated;

-- 4) 확장용: 상품 목록 (지금은 모두 비활성. 나중에 유료 부스트·포인트 충전 때 사용)
create table if not exists public.point_products (
  id           text primary key,
  kind         text not null check (kind in ('boost', 'charge')),
  name         text not null,
  price_points int check (price_points >= 0),
  price_krw    int check (price_krw >= 0),
  params       jsonb not null default '{}'::jsonb,
  active       boolean not null default false,
  sort         int not null default 0
);
alter table public.point_products enable row level security;
grant select on public.point_products to anon, authenticated;
drop policy if exists point_products_read on public.point_products;
create policy point_products_read on public.point_products for select to anon, authenticated using (active);
insert into public.point_products (id, kind, name, price_points, price_krw, params, sort) values
  ('boost_top_24h', 'boost',  '상단 부스트 24시간', 500,  null, '{"hours":24}', 1),
  ('charge_1000',   'charge', '1,000P 충전',        null, 1000, '{"points":1000}', 2)
on conflict (id) do nothing;

-- 5) 포인트 가감 (내역에 meta 추가). 관리자의 차감 면제는 그대로
drop function if exists public._add_points(uuid, int, text, uuid);
create or replace function public._add_points(p_user uuid, p_delta int, p_reason text, p_ref uuid default null, p_meta jsonb default null)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if p_delta < 0 and exists (select 1 from public.profiles where id = p_user and is_admin) then
    return true;
  end if;
  update public.profiles set points = points + p_delta
   where id = p_user and points + p_delta >= 0;
  if not found then return false; end if;
  insert into public.point_ledger (user_id, delta, reason, ref_id, meta) values (p_user, p_delta, p_reason, p_ref, p_meta);
  return true;
end $$;

-- 6) 추천인 보상: 피추천인의 "프로필 완성" 또는 "첫 광고" 중 먼저 오는 때 1번만
create or replace function public._pay_referrer(p_referred uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_ref uuid;
begin
  update public.referrals set rewarded_at = now()
   where referred_id = p_referred and rewarded_at is null
  returning referrer_id into v_ref;
  if v_ref is not null then
    perform public._add_points(v_ref, public.setting_int('referral_referrer_bonus', 1000), 'referral_referrer', p_referred);
  end if;
end $$;

-- 7) 프로필 완성 보너스: 닉네임·지역·회원유형(가입 때 필수) + 관심분야 1개 이상, 평생 1번
create or replace function public._check_profile_complete(p_uid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.profiles;
begin
  select * into v from public.profiles where id = p_uid for update;
  if not found or not v.onboarded or v.profile_bonus_at is not null then return; end if;
  if coalesce(btrim(v.nickname), '') = '' or v.region_code is null or v.member_type is null
     or cardinality(coalesce(v.interests, '{}')) < 1 then return; end if;
  update public.profiles set profile_bonus_at = now() where id = p_uid;
  perform public._add_points(p_uid, public.setting_int('profile_bonus', 100), 'profile_bonus');
  perform public._pay_referrer(p_uid);
end $$;
revoke all on function public._add_points(uuid, int, text, uuid, jsonb) from public, anon, authenticated;
revoke all on function public._pay_referrer(uuid) from public, anon, authenticated;
revoke all on function public._check_profile_complete(uuid) from public, anon, authenticated;

-- 8) 가입 완료 (+200, 추천가입 +500 즉시, 프로필 완성 시 +100 / 추천인 +1000)
create or replace function public.complete_onboarding(
  p_name text, p_nickname text, p_member_type text, p_region_code text,
  p_interests text[], p_avatar jsonb, p_referral_code text default null
) returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_ref public.profiles;
  v_new_bonus int := public.setting_int('referral_new_bonus', 500);         -- 추천코드로 가입한 사람
  v_max int := public.setting_int('referral_max', 30);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  perform public._ensure_profile(v_uid);   -- 회원 정보 행이 없으면 지금 만들어 줘요 (SQL 실행 전에 로그인한 사람 구제)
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

  -- 가입 축하 포인트 (기본 100P) - 가입 완료는 한 번만 되므로 한 번만 지급돼요
  perform public._add_points(v_uid, public.setting_int('signup_bonus', 200), 'signup_bonus');

  -- 친구 추천: 한 번만, 본인 코드 불가, 추천인당 최대 v_max 명
  -- 추천 가입인(나)은 지금 바로 v_new_bonus, 추천인은 "내 프로필 완성 또는 첫 광고" 때 지급(_pay_referrer)
  if p_referral_code is not null and btrim(p_referral_code) <> '' then
    select * into v_ref from public.profiles where referral_code = lower(btrim(p_referral_code));
    if found and v_ref.id <> v_uid and v_ref.onboarded
       and (select count(*) from public.referrals where referrer_id = v_ref.id) < v_max then
      insert into public.referrals (referred_id, referrer_id) values (v_uid, v_ref.id);
      update public.profiles set referred_by = v_ref.id where id = v_uid;
      perform public._add_points(v_uid, v_new_bonus, 'referral_welcome', v_ref.id);
    end if;
  end if;

  -- 프로필 완성 보너스 (관심분야까지 골랐다면 가입과 동시에 지급 → 추천인 보상도 같이)
  perform public._check_profile_complete(v_uid);
end $$;

-- 9) 프로필 수정 (나중에 관심분야를 골라도 프로필 완성 보너스)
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
  perform public._check_profile_complete(v_uid);   -- 관심분야를 나중에 골라도 프로필 완성 보너스
end $$;

-- 10) 광고 등록 (-300P, 별 제도 없음, 첫 광고면 추천인 보상)
create or replace function public.get_post_quota()
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_points int;
  v_cost int := public.setting_int('post_cost', 300);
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
  v_cost int := public.setting_int('post_cost', 300);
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
          nullif(left(btrim(coalesce(p_place_name, '')), 80), ''), p_lat, p_lng, 0)   -- 별(열람 보상 단계) 제도 폐지: 항상 0
  returning id into v_id;
  perform public._pay_referrer(v_uid);   -- 내 첫 광고 → 나를 추천한 사람에게 보상(1번만)
  return v_id;
end $$;

-- 11) 글 열기: 조회수 +1, 로그인 회원은 "열린 시각" 기록 (보상 버튼 대기시간 판정용)
create or replace function public.view_post(p_post_id uuid)
returns int language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  update public.posts set view_count = view_count + 1 where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;
  if v_uid is not null then
    insert into public.post_views (user_id, post_id) values (v_uid, p_post_id)
    on conflict (user_id, post_id) do update set seen_at = now();
  end if;
  return 0;
end $$;

-- 12) 글 열람 포인트 버튼: 글당 1번 · 하루 최대 · 열고 N초 뒤 · 내 글 제외 · 다른 회원 포인트는 안 깎음(운영 지급)
create or replace function public.claim_view_reward(p_post_id uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_author uuid;
  v_reward int := public.setting_int('view_click_reward', 4);
  v_cap int := public.setting_int('view_click_daily_cap', 20);
  v_delay int := public.setting_int('view_click_delay_sec', 3);
  v_seen timestamptz; v_done boolean; v_today int;
begin
  if v_uid is null then raise exception 'login_required'; end if;
  select author_id into v_author from public.posts where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;
  if v_author = v_uid then raise exception 'own_post'; end if;
  perform 1 from public.profiles where id = v_uid for update;      -- 같은 회원의 동시 클릭을 한 줄로 세움
  select seen_at, rewarded into v_seen, v_done from public.post_views
   where user_id = v_uid and post_id = p_post_id for update;
  if not found then raise exception 'too_early'; end if;             -- 글을 연 기록이 없음
  if v_done then raise exception 'already_claimed'; end if;
  if now() - v_seen < make_interval(secs => v_delay) then raise exception 'too_early'; end if;
  select coalesce(sum(delta), 0) into v_today from public.point_ledger
   where user_id = v_uid and reason = 'view_click' and created_at >= (public.kst_today())::timestamp at time zone 'Asia/Seoul';
  if v_today + v_reward > v_cap then raise exception 'daily_cap'; end if;
  update public.post_views set rewarded = true, viewed_on = public.kst_today() where user_id = v_uid and post_id = p_post_id;
  perform public._add_points(v_uid, v_reward, 'view_click', p_post_id);
  return v_reward;
end $$;

-- 화면용: 이 글에서 받았는지 + 오늘 받은 합계 + 정책 숫자
create or replace function public.get_view_reward_status(p_post_id uuid)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'claimed', exists (select 1 from public.post_views where user_id = auth.uid() and post_id = p_post_id and rewarded),
    'today', coalesce((select sum(delta) from public.point_ledger where user_id = auth.uid() and reason = 'view_click'
                        and created_at >= (public.kst_today())::timestamp at time zone 'Asia/Seoul'), 0),
    'reward', public.setting_int('view_click_reward', 4),
    'cap', public.setting_int('view_click_daily_cap', 20),
    'delay', public.setting_int('view_click_delay_sec', 3));
$$;
revoke all on function public.get_view_reward_status(uuid) from public, anon, authenticated;
grant execute on function public.get_view_reward_status(uuid) to authenticated;

-- 13) 끌어올리기(갱신): 24시간마다 최상단 (현재 무료. 나중에 bump_cost 값만 올리면 유료)
create or replace function public.bump_post(p_post_id uuid)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_last timestamptz;
  v_hours int := public.setting_int('bump_hours', 24);
  v_cost int := public.setting_int('bump_cost', 0);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select coalesce(bumped_at, created_at) into v_last from public.posts
   where id = p_post_id and author_id = v_uid and status = 'active' for update;
  if not found then raise exception 'forbidden'; end if;
  if now() - v_last < make_interval(hours => v_hours) then raise exception 'bump_too_soon'; end if;
  if v_cost > 0 and not public._add_points(v_uid, -v_cost, 'bump_cost', p_post_id) then raise exception 'not_enough_points'; end if;
  update public.posts set bumped_at = now() where id = p_post_id;
  return now();
end $$;
