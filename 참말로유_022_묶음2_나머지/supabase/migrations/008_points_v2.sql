-- ============================================================
-- 008_points_v2.sql : 새 포인트 규칙
--   가입 100P · 글 등록 100P · 매일 로그인 10P · 7일 연속 +50P
--   로그인 랜덤 보너스: 1/55 확률 30P, 1/500 확률 100P  (하루 1번 추첨)
-- 숫자는 app_settings 에서 바꿀 수 있어요. 추첨은 서버가 하므로 앱을 조작해도 바꿀 수 없어요.
-- ============================================================

alter table public.profiles add column if not exists login_streak int not null default 0;

-- 하루 한 번 로그인 보너스 (KST 기준). 결과를 JSON 으로 돌려줘요.
drop function if exists public.claim_login_bonus();
create or replace function public.claim_login_bonus()
returns json language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_today date := public.kst_today();
  v_base int := public.setting_int('login_bonus', 10);
  v_days int := greatest(public.setting_int('streak_days', 7), 1);
  v_sbonus int := public.setting_int('streak_bonus', 50);
  v_small int := public.setting_int('lucky_small_bonus', 30);
  v_small_odds int := greatest(public.setting_int('lucky_small_odds', 55), 1);
  v_big int := public.setting_int('lucky_big_bonus', 100);
  v_big_odds int := greatest(public.setting_int('lucky_big_odds', 500), 1);
  v_streak int;
  v_streak_bonus int := 0;
  v_lucky int := 0;
  u double precision;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select * into v_me from public.profiles where id = v_uid and onboarded for update;
  if not found then return json_build_object('claimed', false, 'total', 0, 'streak', 0); end if;
  if v_me.last_login_bonus is not null and v_me.last_login_bonus >= v_today then
    return json_build_object('claimed', false, 'total', 0, 'streak', v_me.login_streak);
  end if;

  v_streak := case when v_me.last_login_bonus = v_today - 1 then v_me.login_streak + 1 else 1 end;
  update public.profiles set last_login_bonus = v_today, login_streak = v_streak where id = v_uid;

  perform public._add_points(v_uid, v_base, 'login_bonus');
  if v_streak % v_days = 0 then
    v_streak_bonus := v_sbonus;
    perform public._add_points(v_uid, v_streak_bonus, 'login_streak');
  end if;

  -- 랜덤 추첨 (하루 1번): 큰 상 1/500 → 100P, 작은 상 1/55 → 30P
  u := random();
  if u < 1.0 / v_big_odds then v_lucky := v_big;
  elsif u < 1.0 / v_big_odds + 1.0 / v_small_odds then v_lucky := v_small;
  end if;
  if v_lucky > 0 then perform public._add_points(v_uid, v_lucky, 'login_lucky'); end if;

  return json_build_object('claimed', true, 'base', v_base, 'streak', v_streak,
    'streak_bonus', v_streak_bonus, 'lucky', v_lucky, 'total', v_base + v_streak_bonus + v_lucky);
end $$;

revoke execute on function public.claim_login_bonus() from public, anon;
grant execute on function public.claim_login_bonus() to authenticated;
