-- 022: 출석체크 포인트 = 기본 50P, 아주 가끔 70P, 아주아주 가끔 100P (하루 합계. 더해지는 게 아니라 그 날의 총액)
-- 여러 번 실행해도 안전해요. (021 다음에 실행)
insert into public.app_settings (key, value) values
  ('lucky_small_bonus', '70'), ('lucky_small_odds', '100'),
  ('lucky_big_bonus', '100'),  ('lucky_big_odds', '500')
on conflict (key) do update set value = excluded.value;

create or replace function public.claim_login_bonus()
returns json language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_today date := public.kst_today();
  v_base int := public.setting_int('login_bonus', 50);
  v_days int := greatest(public.setting_int('streak_days', 7), 1);
  v_sbonus int := public.setting_int('streak_bonus', 60);
  v_mid int := greatest(public.setting_int('lucky_small_bonus', 70), v_base);
  v_mid_odds int := greatest(public.setting_int('lucky_small_odds', 100), 1);
  v_big int := greatest(public.setting_int('lucky_big_bonus', 100), v_base);
  v_big_odds int := greatest(public.setting_int('lucky_big_odds', 500), 1);
  v_streak int;
  v_prize int; v_b int; v_sb int := 0; v_lucky int;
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

  -- 오늘의 출석 포인트 추첨 (서버에서만): 1/500 → 100P, 1/100 → 70P, 나머지 → 기본 50P
  u := random();
  v_prize := case when u < 1.0 / v_big_odds then v_big
                  when u < 1.0 / v_big_odds + 1.0 / v_mid_odds then v_mid
                  else v_base end;

  v_b := least(v_prize, public._cap_room(v_uid));
  v_lucky := greatest(v_b - v_base, 0);                    -- 기본보다 더 받은 만큼 (팝업 표시용)
  if v_b > 0 then
    perform public._add_points(v_uid, least(v_b, v_base), 'login_bonus');
    if v_lucky > 0 then perform public._add_points(v_uid, v_lucky, 'login_lucky'); end if;
  end if;
  v_b := least(v_b, v_base);

  if v_streak % v_days = 0 then
    v_sb := least(v_sbonus, public._cap_room(v_uid));
    if v_sb > 0 then perform public._add_points(v_uid, v_sb, 'login_streak'); end if;
  end if;

  return json_build_object('claimed', true, 'base', v_b, 'streak', v_streak,
    'streak_bonus', v_sb, 'lucky', v_lucky, 'total', v_b + v_sb + v_lucky,
    'capped', public._cap_room(v_uid) = 0 and not v_me.is_admin);
end $$;
revoke execute on function public.claim_login_bonus() from public, anon;
grant execute on function public.claim_login_bonus() to authenticated;
