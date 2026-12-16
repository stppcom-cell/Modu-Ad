-- ============================================================
-- 020: 가입 정책 변경 + 프로필 추가 정보(성별·연령대·업종)
--  1) 가입할 때 관심분야 최소 1개 필수
--  2) 가입 즉시 "프로필 완성 +100P" 지급은 없어짐
--  3) 프로필 수정에서 성별·연령대·업종을 모두 입력하면 +100P (평생 1번)
--     → 추천인 보상(+1000P)은 "피추천인이 이 프로필 추가 정보를 입력하거나 첫 광고를 올릴 때" 지급
--  4) 성별·연령대·업종은 비공개: 본인만 볼 수 있고 다른 회원·비회원은 못 봐요 (profiles 는 공개 칸만 열려 있음)
-- 여러 번 실행해도 안전해요. (019 다음에 실행)
-- ============================================================
alter table public.profiles add column if not exists gender          text;
alter table public.profiles add column if not exists age_group       text;
alter table public.profiles add column if not exists industry        text;
alter table public.profiles add column if not exists extra_bonus_at  timestamptz;   -- 추가 정보 보너스 지급 시각(1번만)

alter table public.profiles drop constraint if exists profiles_gender_chk;
alter table public.profiles add  constraint profiles_gender_chk check (gender is null or gender in ('male', 'female', 'none'));
alter table public.profiles drop constraint if exists profiles_age_group_chk;
alter table public.profiles add  constraint profiles_age_group_chk check (age_group is null or age_group in ('10s', '20s', '30s', '40s', '50s', '60s'));
alter table public.profiles drop constraint if exists profiles_industry_chk;
alter table public.profiles add  constraint profiles_industry_chk check (industry is null or industry in
  ('food', 'cafe', 'beauty', 'fashion', 'edu', 'health', 'retail', 'service', 'etc', 'none'));

-- 보너스 조건: 성별 + 연령대 + 업종을 모두 입력 (평생 1번). 추천인 보상도 이때 함께 확인
create or replace function public._check_profile_complete(p_uid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v public.profiles;
begin
  select * into v from public.profiles where id = p_uid for update;
  if not found or not v.onboarded or v.extra_bonus_at is not null then return; end if;
  if v.gender is null or v.age_group is null or v.industry is null then return; end if;
  update public.profiles set extra_bonus_at = now() where id = p_uid;
  perform public._add_points(p_uid, public.setting_int('profile_bonus', 100), 'profile_bonus');
  perform public._pay_referrer(p_uid);
end $$;
revoke all on function public._check_profile_complete(uuid) from public, anon, authenticated;

-- 가입: 관심분야 1개 이상 필수. 가입해도 프로필 보너스는 바로 주지 않아요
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
  if cardinality(p_interests) < 1 then raise exception 'interests_required'; end if;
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
end $$;

-- 프로필 수정: 바뀐 칸만 보냄. 회원 유형은 삭제, 성별·연령대·업종 추가
drop function if exists public.update_profile(text, text, text, text[]);
create or replace function public.update_profile(
  p_nickname text default null, p_region_code text default null, p_interests text[] default null,
  p_gender text default null, p_age_group text default null, p_industry text default null
) returns void language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_nickname is not null then
    p_nickname := btrim(p_nickname);
    if p_nickname !~ '^[0-9A-Za-z가-힣_]{2,12}$' then raise exception 'invalid_nickname'; end if;
    if exists (select 1 from public.profiles where lower(nickname) = lower(p_nickname) and id <> v_uid) then
      raise exception 'nickname_taken';
    end if;
  end if;
  if p_region_code is not null
     and not exists (select 1 from public.regions where code = p_region_code and level >= 2) then
    raise exception 'invalid_region';
  end if;
  if p_interests is not null then
    if cardinality(p_interests) < 1 then raise exception 'interests_required'; end if;
    if cardinality(p_interests) > 8
       or exists (select 1 from unnest(p_interests) i where i not in (select id from public.categories)) then
      raise exception 'invalid_interests';
    end if;
  end if;
  if p_gender is not null and p_gender not in ('male', 'female', 'none') then raise exception 'invalid_profile_extra'; end if;
  if p_age_group is not null and p_age_group not in ('10s', '20s', '30s', '40s', '50s', '60s') then raise exception 'invalid_profile_extra'; end if;
  if p_industry is not null and p_industry not in ('food', 'cafe', 'beauty', 'fashion', 'edu', 'health', 'retail', 'service', 'etc', 'none') then
    raise exception 'invalid_profile_extra';
  end if;
  update public.profiles set
    nickname    = coalesce(p_nickname, nickname),
    region_code = coalesce(p_region_code, region_code),
    interests   = coalesce(p_interests, interests),
    gender      = coalesce(p_gender, gender),
    age_group   = coalesce(p_age_group, age_group),
    industry    = coalesce(p_industry, industry)
  where id = v_uid and onboarded;
  perform public._check_profile_complete(v_uid);   -- 성별·연령대·업종을 모두 채우면 +100P (1번)
end $$;
revoke all on function public.update_profile(text, text, text[], text, text, text) from public, anon, authenticated;
grant execute on function public.update_profile(text, text, text[], text, text, text) to authenticated;
