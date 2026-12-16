-- 026: 프로필 수정 확장 — 이름(실명, 필수) 수정 + 알림 설정 3가지
--  · 알림 3가지: ① 내 글에 댓글이 달렸을 때  ② 내 글이 공유됐을 때  ③ 내 글에 좋아요(하트)를 받았을 때
--  · 각각 켜고 끌 수 있어요. 기본은 "켜짐". 끄면 그 종류의 알림은 아예 만들어지지 않아요.
--  · 이름(실명)은 비공개예요. 다른 사람은 볼 수 없어요(프로필 공개 조회 권한에 name 이 없음).
--  · 알림 표는 이전처럼 잠겨 있어요(RLS). 본인도 직접 못 건드리고 함수로만 읽고 읽음 처리해요.
-- 여러 번 실행해도 안전해요. (025 다음에 실행)

-- 1) 알림 설정 칸 3개 (기본 켜짐)
alter table public.profiles add column if not exists notify_comment boolean not null default true;
alter table public.profiles add column if not exists notify_share   boolean not null default true;
alter table public.profiles add column if not exists notify_like    boolean not null default true;

-- 2) 알림 종류에 댓글·공유 추가
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in ('like', 'comment', 'share'));

-- 3) 하트 알림: 받는 사람이 꺼 두었으면 알림을 만들지 않아요 (하트 자체는 그대로 동작)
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
  if v_author <> v_uid
     and not exists (select 1 from public.blocks where blocker_id = v_author and blocked_id = v_uid) then
    insert into public.like_notified (post_id, user_id) values (p_post_id, v_uid) on conflict do nothing;
    if found
       and exists (select 1 from public.profiles where id = v_author and notify_like) then
      insert into public.notifications (user_id, kind, post_id) values (v_author, 'like', p_post_id)
      on conflict (user_id, kind, post_id) where read_at is null
      do update set count = public.notifications.count + 1, updated_at = now();
    end if;
  end if;
  return true;
end $$;
revoke all on function public.toggle_like(uuid) from public, anon, authenticated;
grant execute on function public.toggle_like(uuid) to authenticated;

-- 4) 댓글 알림: 댓글이 달리면 글쓴이에게 (본인 댓글·차단한 사람·알림 끈 경우는 제외). 읽기 전까지는 1줄로 묶어요
create or replace function public.notify_on_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_author uuid;
begin
  select author_id into v_author from public.posts where id = new.post_id and status = 'active';
  if v_author is null or v_author = new.author_id then return null; end if;
  if exists (select 1 from public.blocks where blocker_id = v_author and blocked_id = new.author_id) then return null; end if;
  if not exists (select 1 from public.profiles where id = v_author and notify_comment) then return null; end if;
  insert into public.notifications (user_id, kind, post_id) values (v_author, 'comment', new.post_id)
  on conflict (user_id, kind, post_id) where read_at is null
  do update set count = public.notifications.count + 1, updated_at = now();
  return null;
end $$;
revoke all on function public.notify_on_comment() from public, anon, authenticated;

drop trigger if exists comments_notify on public.comments;
create trigger comments_notify after insert on public.comments
  for each row execute function public.notify_on_comment();

-- 5) 공유 알림: 앱에서 공유 버튼을 누르면 호출. 같은 사람이 같은 글을 여러 번 공유해도 알림은 1번만 세요(도배 방지)
create table if not exists public.share_notified (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  primary key (post_id, user_id)
);
alter table public.share_notified enable row level security;
revoke all on public.share_notified from anon, authenticated;

create or replace function public.notify_share(p_post_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_author uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select author_id into v_author from public.posts where id = p_post_id and status = 'active';
  if v_author is null or v_author = v_uid then return; end if;
  if exists (select 1 from public.blocks where blocker_id = v_author and blocked_id = v_uid) then return; end if;
  insert into public.share_notified (post_id, user_id) values (p_post_id, v_uid) on conflict do nothing;
  if not found then return; end if;
  if not exists (select 1 from public.profiles where id = v_author and notify_share) then return; end if;
  insert into public.notifications (user_id, kind, post_id) values (v_author, 'share', p_post_id)
  on conflict (user_id, kind, post_id) where read_at is null
  do update set count = public.notifications.count + 1, updated_at = now();
end $$;
revoke all on function public.notify_share(uuid) from public, anon, authenticated;
grant execute on function public.notify_share(uuid) to authenticated;

-- 6) 프로필 수정: 이름(실명)·알림 설정 3개 추가. 바뀐 칸만 보내요
drop function if exists public.update_profile(text, text, text[], text, text, text);
create or replace function public.update_profile(
  p_nickname text default null, p_region_code text default null, p_interests text[] default null,
  p_gender text default null, p_age_group text default null, p_industry text default null,
  p_name text default null,
  p_notify_comment boolean default null, p_notify_share boolean default null, p_notify_like boolean default null
) returns void language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_name is not null then
    p_name := btrim(p_name);
    if char_length(p_name) < 1 or char_length(p_name) > 30 then raise exception 'invalid_name'; end if;   -- 실명은 비울 수 없어요
  end if;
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
    name           = coalesce(p_name, name),
    nickname       = coalesce(p_nickname, nickname),
    region_code    = coalesce(p_region_code, region_code),
    interests      = coalesce(p_interests, interests),
    gender         = coalesce(p_gender, gender),
    age_group      = coalesce(p_age_group, age_group),
    industry       = coalesce(p_industry, industry),
    notify_comment = coalesce(p_notify_comment, notify_comment),
    notify_share   = coalesce(p_notify_share, notify_share),
    notify_like    = coalesce(p_notify_like, notify_like)
  where id = v_uid and onboarded;
  perform public._check_profile_complete(v_uid);
end $$;
revoke all on function public.update_profile(text, text, text[], text, text, text, text, boolean, boolean, boolean) from public, anon, authenticated;
grant execute on function public.update_profile(text, text, text[], text, text, text, text, boolean, boolean, boolean) to authenticated;
