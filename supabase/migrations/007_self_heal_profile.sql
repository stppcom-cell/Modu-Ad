-- ============================================================
-- 007_self_heal_profile.sql : "가입완료가 안 되는 문제" 수정
--
-- 원인: SQL(자동 회원정보 생성 장치)을 실행하기 "전에" 구글/카카오로 로그인한 사람은
--       회원 정보 행이 없어서 가입을 완료할 수 없었어요.
-- 해결: ① 이미 로그인했던 사람들의 빠진 행을 지금 채우고
--       ② 앞으로는 내 정보를 불러오거나 가입을 완료할 때 행이 없으면 자동으로 만들어요.
-- 여러 번 실행해도 안전해요.
-- ============================================================

-- 이름칸 기본값 찾기 (구글: full_name/name, 카카오: nickname 등)
create or replace function public._ensure_profile(p_uid uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, name, referral_code)
  select u.id,
         left(coalesce(nullif(u.raw_user_meta_data ->> 'full_name', ''), nullif(u.raw_user_meta_data ->> 'name', ''),
                       nullif(u.raw_user_meta_data ->> 'nickname', ''), nullif(u.raw_user_meta_data ->> 'preferred_username', ''), ''), 30),
         substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)
    from auth.users u
   where u.id = p_uid
  on conflict (id) do nothing;
end $$;
revoke all on function public._ensure_profile(uuid) from public, anon, authenticated;

-- ① 이미 가입(로그인)했지만 회원 정보 행이 없는 사람들 채우기
do $$
declare r record;
begin
  for r in select u.id from auth.users u where not exists (select 1 from public.profiles p where p.id = u.id) loop
    perform public._ensure_profile(r.id);
  end loop;
end $$;

-- ② 내 정보 불러오기: 행이 없으면 만들고 돌려줌
create or replace function public.get_my_profile()
returns setof public.profiles language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  perform public._ensure_profile(auth.uid());
  return query select * from public.profiles where id = auth.uid();
end $$;

-- ③ 가입 완료 (위 행 자동 생성 포함)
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
  perform public._add_points(v_uid, public.setting_int('signup_bonus', 100), 'signup_bonus');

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
