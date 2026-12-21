-- ============================================================
-- 042: 광고 만료 알림
--  · 노출 기간이 끝나기 3일 전에 "곧 만료돼요" 알림 (1번)
--  · 노출 기간이 끝나는 당일(끝난 뒤 처음 앱을 열 때)에 "끌어올리기로 다시 올릴 수 있어요" 알림 (1번)
--  · 끌어올리기로 다시 올리면 새 노출 기간이 시작되므로, 그 글의 안 읽은 만료 알림은 사라지고
--    다음 만료 때 다시 알림이 와요 (글 하나당 "노출 기간 한 번"에 알림 종류별 1번)
--  · 서버 비용 0: 따로 돌리는 프로그램이 없어요. 내가 앱을 열어 알림 개수를 불러올 때
--    "내 글"만 한 번 살펴보고 필요한 알림을 만들어요 (앱 안 알림이라 열어야 보이니 결과는 똑같아요)
--  · 알림 표는 이전처럼 잠겨 있어요(RLS). 남의 알림은 볼 수도 지울 수도 없어요
-- 여러 번 실행해도 안전해요. (041 다음, 026·018 이후에 실행)
-- ============================================================

-- 0) 설정값 (코드 수정 없이 값만 바꾸면 돼요)
insert into public.app_settings (key, value) values ('expire_warn_days', '3')
  on conflict (key) do nothing;

-- 1) 알림 종류에 만료 2가지 추가
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('like', 'comment', 'share', 'expire_soon', 'expire_today'));

-- 2) "이 노출 기간에는 이미 알림을 보냈다" 기록 (읽거나 지워도 같은 알림이 또 오지 않게)
create table if not exists public.post_expiry_notified (
  post_id  uuid not null references public.posts(id) on delete cascade,
  kind     text not null check (kind in ('expire_soon', 'expire_today')),
  cycle_at timestamptz not null,           -- 그 노출 기간의 시작 시각 (등록 또는 마지막 끌어올림)
  primary key (post_id, kind, cycle_at)
);
alter table public.post_expiry_notified enable row level security;
revoke all on public.post_expiry_notified from anon, authenticated;   -- 정책도 권한도 없음 = 직접 접근 전부 차단

-- 3) 내 글의 만료 알림 만들기 (내부 함수: 아무에게도 grant 안 함)
create or replace function public._make_expiry_notices(p_uid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_days int := greatest(public.setting_int('post_expire_days', 10), 1);
  v_warn int := least(greatest(public.setting_int('expire_warn_days', 3), 1), v_days);
  r record;
  v_kind text;
begin
  for r in
    select p.id, coalesce(p.bumped_at, p.created_at) as cycle_at
      from public.posts p
     where p.author_id = p_uid and p.status = 'active'
       -- 만료 3일 전 ~ 만료 후 7일까지만 대상 (아주 오래전에 끝난 글은 알리지 않아요)
       and coalesce(p.bumped_at, p.created_at) <= now() - make_interval(days => v_days - v_warn)
       and coalesce(p.bumped_at, p.created_at) >  now() - make_interval(days => v_days + 7)
     limit 50
  loop
    v_kind := case when r.cycle_at + make_interval(days => v_days) <= now() then 'expire_today' else 'expire_soon' end;
    insert into public.post_expiry_notified (post_id, kind, cycle_at) values (r.id, v_kind, r.cycle_at)
      on conflict do nothing;
    if found then   -- 이 노출 기간에 처음 만드는 알림일 때만
      insert into public.notifications (user_id, kind, post_id) values (p_uid, v_kind, r.id)
        on conflict (user_id, kind, post_id) where read_at is null
        do update set updated_at = now();
    end if;
  end loop;
end $$;
revoke all on function public._make_expiry_notices(uuid) from public, anon, authenticated;

-- 4) 끌어올려서 새 노출 기간이 시작되면, 그 글의 "안 읽은" 만료 알림은 필요 없으니 치워요
create or replace function public._trg_clear_expiry_notices()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from public.notifications
   where post_id = new.id and kind in ('expire_soon', 'expire_today') and read_at is null;
  return null;
end $$;
revoke all on function public._trg_clear_expiry_notices() from public, anon, authenticated;
drop trigger if exists posts_clear_expiry_notices on public.posts;
create trigger posts_clear_expiry_notices after update of bumped_at on public.posts
  for each row when (new.bumped_at is distinct from old.bumped_at)
  execute function public._trg_clear_expiry_notices();

-- 5) 알림 목록: 부르기 전에 만료 알림을 먼저 만들고, 화면에 "언제 끝나는지"도 같이 보내요
create or replace function public.get_notifications(p_limit int default 30)
returns json language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_days int := greatest(public.setting_int('post_expire_days', 10), 1);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  perform public._make_expiry_notices(v_uid);
  if random() < 0.05 then   -- 읽은 지 30일 지난 알림은 가끔 정리 (저장공간 절약)
    delete from public.notifications where user_id = v_uid and read_at is not null and read_at < now() - interval '30 days';
  end if;
  return json_build_object(
    'unread', (select coalesce(sum(1), 0) from public.notifications where user_id = v_uid and read_at is null),
    'items', coalesce((select json_agg(x) from (
        select n.id, n.kind, n.post_id, n.count, n.updated_at, (n.read_at is not null) as read, left(p.content, 80) as content,
               coalesce(p.bumped_at, p.created_at) + make_interval(days => v_days) as expires_at
          from public.notifications n join public.posts p on p.id = n.post_id
         where n.user_id = v_uid
         order by n.updated_at desc limit least(greatest(coalesce(p_limit, 30), 1), 50)) x), '[]'::json));
end $$;
revoke all on function public.get_notifications(int) from public, anon, authenticated;
grant execute on function public.get_notifications(int) to authenticated;
