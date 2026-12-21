-- ============================================================
-- 001_schema.sql  :  "참말로유" 데이터 테이블(표) 만들기
-- 비유: 엑셀 시트를 만드는 단계예요. (회원 시트, 글 시트, 댓글 시트 ...)
-- 실행 위치: Supabase 대시보드 → SQL Editor
-- ============================================================

create extension if not exists pgcrypto;

-- 운영 중 숫자만 바꾸면 되는 설정값 (포인트 금액 등) ------------------------
create table if not exists public.app_settings (
  key   text primary key,
  value text not null
);

-- 지역: 1=시/도, 2=구/군, 3=동 ---------------------------------------------
create table if not exists public.regions (
  code        text primary key,
  parent_code text references public.regions(code) on delete cascade,
  level       smallint not null check (level in (1, 2, 3)),
  name        text not null
);
create index if not exists regions_parent_idx on public.regions(parent_code);

-- 관심분야(카테고리) ---------------------------------------------------------
create table if not exists public.categories (
  id    text primary key,
  name  text not null,
  color text not null default '#ff7a59',
  sort  smallint not null default 0
);

-- 회원 정보 (구글 로그인 계정과 1:1) -------------------------------------------
create table if not exists public.profiles (
  id                uuid primary key references auth.users(id) on delete cascade,
  name              text not null default '' check (char_length(name) <= 30),
  nickname          text check (nickname ~ '^[0-9A-Za-z가-힣_]{2,12}$'),
  member_type       text check (member_type in ('personal', 'business', 'company')),
  region_code       text references public.regions(code),
  interests         text[] not null default '{}',
  avatar            jsonb not null default '{}'::jsonb,
  points            integer not null default 0 check (points >= 0),
  referral_code     text not null unique,
  referred_by       uuid references public.profiles(id) on delete set null,
  is_admin          boolean not null default false,
  onboarded         boolean not null default false,
  last_login_bonus  date,
  last_free_post_at timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
create unique index if not exists profiles_nickname_lower_uq
  on public.profiles (lower(nickname)) where nickname is not null;

-- 광고/홍보 글 ---------------------------------------------------------------
create table if not exists public.posts (
  id            uuid primary key default gen_random_uuid(),
  author_id     uuid not null references public.profiles(id) on delete cascade,
  tab           text not null check (tab in ('personal', 'business', 'company', 'news')),
  content       text not null check (char_length(content) between 1 and 2000),
  category      text references public.categories(id),
  region_code   text references public.regions(code),
  image_paths   text[] not null default '{}' check (cardinality(image_paths) <= 5),
  place_name    text check (char_length(place_name) <= 80),
  lat           double precision check (lat between -90 and 90),
  lng           double precision check (lng between -180 and 180),
  reward_level  smallint not null default 3 check (reward_level between 0 and 5),
  status        text not null default 'active' check (status in ('active', 'hidden')),
  view_count    integer not null default 0,
  like_count    integer not null default 0,
  comment_count integer not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check ((lat is null) = (lng is null))
);
create index if not exists posts_feed_idx   on public.posts (status, created_at desc);
create index if not exists posts_region_idx on public.posts (region_code text_pattern_ops, created_at desc);
create index if not exists posts_author_idx on public.posts (author_id);

create table if not exists public.likes (
  post_id    uuid not null references public.posts(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create table if not exists public.comments (
  id         uuid primary key default gen_random_uuid(),
  post_id    uuid not null references public.posts(id) on delete cascade,
  author_id  uuid not null references public.profiles(id) on delete cascade,
  content    text not null check (char_length(content) between 1 and 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists comments_post_idx on public.comments (post_id, created_at);

-- 글 열람 기록 (같은 글로 포인트를 두 번 못 받게 하는 장부) -----------------------------
create table if not exists public.post_views (
  user_id   uuid not null references public.profiles(id) on delete cascade,
  post_id   uuid not null references public.posts(id) on delete cascade,
  viewed_on date not null default ((now() at time zone 'Asia/Seoul')::date),
  rewarded  boolean not null default false,
  primary key (user_id, post_id)
);
create index if not exists post_views_daily_idx on public.post_views (user_id, viewed_on) where rewarded;

-- 포인트 내역(가계부) --------------------------------------------------------------
create table if not exists public.point_ledger (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  delta      integer not null,
  reason     text not null,
  ref_id     uuid,
  created_at timestamptz not null default now()
);
create index if not exists point_ledger_user_idx on public.point_ledger (user_id, created_at desc);

-- 친구 추천 (한 사람은 한 번만 추천받을 수 있음) -------------------------------------------
create table if not exists public.referrals (
  referred_id uuid primary key references public.profiles(id) on delete cascade,
  referrer_id uuid not null references public.profiles(id) on delete cascade,
  created_at  timestamptz not null default now()
);
create index if not exists referrals_referrer_idx on public.referrals (referrer_id);

-- 신고 / 차단 (구글 플레이 "사용자 생성 콘텐츠" 정책에 필요) -----------------------------------
create table if not exists public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  post_id     uuid not null references public.posts(id) on delete cascade,
  reason      text not null check (reason in ('spam', 'illegal', 'abuse', 'fraud', 'other')),
  detail      text check (char_length(detail) <= 300),
  handled     boolean not null default false,
  created_at  timestamptz not null default now(),
  unique (reporter_id, post_id)
);

create table if not exists public.blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

-- 아바타 아이템 (나중에 유료 아이템을 붙이기 쉬운 구조) ------------------------------------------
-- key 예: 'hair:5', 'eye:3', 'cap:1'.  is_premium=true 로 바꾸고 price 를 넣으면 유료 아이템이 됩니다.
create table if not exists public.avatar_items (
  key          text primary key,
  kind         text not null,
  price_points integer not null default 0 check (price_points >= 0),
  price_won    integer not null default 0 check (price_won >= 0),
  is_premium   boolean not null default false,
  active       boolean not null default true
);

create table if not exists public.user_items (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  item_key    text not null references public.avatar_items(key) on delete cascade,
  acquired_at timestamptz not null default now(),
  primary key (user_id, item_key)
);

-- ------------------------------------------------------------
-- 자동 처리(트리거)
-- ------------------------------------------------------------

-- 구글로 처음 가입하면 빈 프로필을 자동으로 만들어 줌
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, name, referral_code)
  values (
    new.id,
    left(coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''), 30),
    substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users for each row execute function public.handle_new_user();

-- 수정 시각 자동 갱신 (바뀐 칸만 저장하는 "부분 수정"을 쓰기 때문에 시각만 갱신)
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists posts_touch on public.posts;
create trigger posts_touch before update on public.posts
  for each row execute function public.touch_updated_at();
drop trigger if exists comments_touch on public.comments;
create trigger comments_touch before update on public.comments
  for each row execute function public.touch_updated_at();
drop trigger if exists profiles_touch on public.profiles;
create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

-- 좋아요 수 / 댓글 수는 숫자 하나만 +1, -1 (전체를 다시 세지 않음 = 빠르고 저렴)
create or replace function public.bump_like_count()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    update posts set like_count = like_count + 1 where id = new.post_id;
  else
    update posts set like_count = greatest(like_count - 1, 0) where id = old.post_id;
  end if;
  return null;
end $$;

drop trigger if exists likes_count on public.likes;
create trigger likes_count after insert or delete on public.likes
  for each row execute function public.bump_like_count();

create or replace function public.bump_comment_count()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    update posts set comment_count = comment_count + 1 where id = new.post_id;
  else
    update posts set comment_count = greatest(comment_count - 1, 0) where id = old.post_id;
  end if;
  return null;
end $$;

drop trigger if exists comments_count on public.comments;
create trigger comments_count after insert or delete on public.comments
  for each row execute function public.bump_comment_count();

-- 서로 다른 3명이 신고하면 글을 자동으로 숨김 (관리자가 검토 후 복구/삭제)
create or replace function public.auto_hide_reported()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from reports where post_id = new.post_id) >= 3 then
    update posts set status = 'hidden' where id = new.post_id and status = 'active';
  end if;
  return null;
end $$;

drop trigger if exists reports_auto_hide on public.reports;
create trigger reports_auto_hide after insert on public.reports
  for each row execute function public.auto_hide_reported();
-- ============================================================
-- 002_rls_security.sql  :  "누가 무엇을 볼 수 있고 고칠 수 있는지" 규칙(RLS) 걸기
--
-- 비유: 건물 전체를 "기본 출입금지"로 잠근 뒤, 꼭 필요한 문만 하나씩 열어 주는 단계예요.
-- 핵심 규칙(코딩 몰라도 이해되는 설명은 docs/보안_쉬운설명.md 에 있어요)
--   1) 남이 쓴 글/댓글은 다른 사람이 고치거나 지울 수 없다  (작성자 본인만 가능)
--   2) 포인트·관리자 권한·회원 정보의 중요한 칸은 앱에서 직접 못 바꾼다 (서버 함수만 가능)
--   3) 로그인하지 않은 사람은 글/회원 정보를 볼 수 없다
--   4) 내 포인트 내역, 내 좋아요, 내 차단 목록은 나만 볼 수 있다
-- ============================================================

-- 0) 관리자 확인 함수 (관리자 여부는 DB 안의 표시로만 판단 - 앱 코드에는 비밀번호가 없음)
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- 1) 모든 표에 RLS(행 단위 보안) 켜기
alter table public.app_settings  enable row level security;
alter table public.regions       enable row level security;
alter table public.categories    enable row level security;
alter table public.profiles      enable row level security;
alter table public.posts         enable row level security;
alter table public.likes         enable row level security;
alter table public.comments      enable row level security;
alter table public.post_views    enable row level security;
alter table public.point_ledger  enable row level security;
alter table public.referrals     enable row level security;
alter table public.reports       enable row level security;
alter table public.blocks        enable row level security;
alter table public.avatar_items  enable row level security;
alter table public.user_items    enable row level security;

-- 2) 기본 권한을 전부 회수(= 기본 출입금지) 후, 필요한 것만 다시 열기
revoke all on all tables in schema public from anon, authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;

-- 누구나(로그인 전에도) 읽기: 지역/카테고리/설정/아바타 아이템 목록
grant select on public.regions, public.categories, public.app_settings, public.avatar_items
  to anon, authenticated;
drop policy if exists regions_read on public.regions;
create policy regions_read on public.regions for select using (true);
drop policy if exists categories_read on public.categories;
create policy categories_read on public.categories for select using (true);
drop policy if exists settings_read on public.app_settings;
create policy settings_read on public.app_settings for select using (true);
drop policy if exists avatar_items_read on public.avatar_items;
create policy avatar_items_read on public.avatar_items for select using (active);

-- 회원(profiles): 로그인한 사람은 "공개 칸"만 읽기 가능 (이름·이메일·포인트·추천코드는 비공개)
-- 쓰기(추가/수정/삭제)는 아예 열지 않음 → 서버 함수(RPC)로만 변경
grant select (id, nickname, avatar, member_type, region_code, created_at) on public.profiles to authenticated;
drop policy if exists profiles_public_read on public.profiles;
create policy profiles_public_read on public.profiles for select to authenticated using (true);

-- 글(posts): 읽기 = 공개 중인 글 + 내 글(+관리자), 새 글은 함수로만, 수정/삭제 = 작성자 본인만
grant select on public.posts to authenticated;
grant update (content, category, place_name, lat, lng, reward_level) on public.posts to authenticated;
grant delete on public.posts to authenticated;
drop policy if exists posts_read on public.posts;
create policy posts_read on public.posts for select to authenticated
  using (status = 'active' or author_id = auth.uid() or public.is_admin());
drop policy if exists posts_update_own on public.posts;
create policy posts_update_own on public.posts for update to authenticated
  using (author_id = auth.uid() and status = 'active')
  with check (author_id = auth.uid());
drop policy if exists posts_delete_own on public.posts;
create policy posts_delete_own on public.posts for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());

-- 좋아요: 내 것만 보고/넣고/빼기
grant select, insert, delete on public.likes to authenticated;
drop policy if exists likes_read_own on public.likes;
create policy likes_read_own on public.likes for select to authenticated using (user_id = auth.uid());
drop policy if exists likes_insert_own on public.likes;
create policy likes_insert_own on public.likes for insert to authenticated
  with check (user_id = auth.uid() and exists (select 1 from public.posts p where p.id = post_id and p.status = 'active'));
drop policy if exists likes_delete_own on public.likes;
create policy likes_delete_own on public.likes for delete to authenticated using (user_id = auth.uid());

-- 댓글(남이 쓴 댓글은 고치거나 지울 수 없음): 쓰기=내 이름으로만, 수정=작성자(내용 칸만), 삭제=작성자/관리자
grant select, insert, delete on public.comments to authenticated;
grant update (content) on public.comments to authenticated;
drop policy if exists comments_read on public.comments;
create policy comments_read on public.comments for select to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id and (p.status = 'active' or p.author_id = auth.uid() or public.is_admin())));
drop policy if exists comments_insert_own on public.comments;
create policy comments_insert_own on public.comments for insert to authenticated
  with check (author_id = auth.uid()
              and exists (select 1 from public.posts p where p.id = post_id and p.status = 'active'));
drop policy if exists comments_update_own on public.comments;
create policy comments_update_own on public.comments for update to authenticated
  using (author_id = auth.uid()) with check (author_id = auth.uid());
drop policy if exists comments_delete_own on public.comments;
create policy comments_delete_own on public.comments for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());

-- 포인트 내역: 내 것만 읽기 (쓰기 없음 - 서버 함수만 기록)
grant select on public.point_ledger to authenticated;
drop policy if exists ledger_read_own on public.point_ledger;
create policy ledger_read_own on public.point_ledger for select to authenticated using (user_id = auth.uid());

-- 열람 기록 / 추천 기록: 앱에서 직접 접근 불가 (정책 없음 = 전부 거부)

-- 신고: 넣기는 로그인한 누구나(내 이름으로만), 읽기는 관리자만
grant insert on public.reports to authenticated;
drop policy if exists reports_insert_own on public.reports;
create policy reports_insert_own on public.reports for insert to authenticated
  with check (reporter_id = auth.uid());

-- 차단: 내 차단 목록만 관리
grant select, insert, delete on public.blocks to authenticated;
drop policy if exists blocks_own on public.blocks;
create policy blocks_own on public.blocks for all to authenticated
  using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

-- 내가 가진 아바타 아이템: 읽기만
grant select on public.user_items to authenticated;
drop policy if exists user_items_read_own on public.user_items;
create policy user_items_read_own on public.user_items for select to authenticated using (user_id = auth.uid());

-- ============================================================
-- 사진 저장소(Storage) 규칙
--  - 업로드/삭제: 로그인한 사람이 "내 이름 폴더(내 id/)"에만 가능
--  - 크기 제한 500KB, webp/jpeg 만 허용 (앱이 올리기 전에 이미 줄여서 보냄)
--  - 읽기: 공개 버킷(글 사진은 누구나 볼 수 있어야 하므로)
-- ============================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('post-images', 'post-images', true, 512000, array['image/webp', 'image/jpeg'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "post_images_insert_own_folder" on storage.objects;
create policy "post_images_insert_own_folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'post-images' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "post_images_delete_own_folder" on storage.objects;
create policy "post_images_delete_own_folder" on storage.objects for delete to authenticated
  using (bucket_id = 'post-images' and (storage.foldername(name))[1] = auth.uid()::text);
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
drop function if exists public.claim_login_bonus();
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

-- 글 등록 비용/잔액 확인 (등록 화면 안내용. 실제 검사는 create_post 가 해요) -----------------------------
create or replace function public.get_post_quota()
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_points int;
  v_cost int := public.setting_int('post_cost', 100);
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select points into v_points from public.profiles where id = v_uid;
  return json_build_object('cost', v_cost, 'points', coalesce(v_points, 0), 'can_afford', coalesce(v_points, 0) >= v_cost);
end $$;

-- 글 등록: 매번 포인트(기본 100P) 차감. 검사는 전부 서버에서 ----------------------------------
create or replace function public.create_post(
  p_tab text, p_content text, p_category text, p_region_code text, p_image_paths text[],
  p_place_name text, p_lat double precision, p_lng double precision, p_reward_level int
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_cost int := public.setting_int('post_cost', 100);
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

  -- 글 등록은 항상 포인트가 들어요 (기본 100P, app_settings.post_cost). 잔액이 모자라면 등록 안 됨.
  if not public._add_points(v_uid, -v_cost, 'post_cost') then raise exception 'not_enough_points'; end if;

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
-- ============================================================
-- 004_seed_basic.sql : 기본 설정값 / 관심분야 / 아바타 아이템 목록 넣기
-- 포인트 금액을 바꾸고 싶으면 이 숫자만 고치면 돼요 (SQL Editor 에서 update 해도 됨).
-- ============================================================

insert into public.app_settings (key, value) values
  ('signup_bonus', '100'),          -- 가입 완료 시 1번 지급
  ('post_cost', '100'),             -- 글 1개 올릴 때 드는 포인트
  ('login_bonus', '10'),            -- 하루 1번 로그인 보상
  ('streak_days', '7'),             -- 연속 로그인 보너스 기준 일수
  ('streak_bonus', '50'),           -- 연속 로그인 달성 시 추가 포인트
  ('lucky_small_bonus', '30'),      -- 로그인 랜덤 당첨(작은 상) 포인트
  ('lucky_small_odds', '55'),       -- 1/55 확률
  ('lucky_big_bonus', '100'),       -- 로그인 랜덤 당첨(큰 상) 포인트
  ('lucky_big_odds', '500'),        -- 1/500 확률
  ('referral_bonus', '200'),        -- 친구 추천 시 추천인/가입자 각각
  ('referral_max', '30'),           -- 한 사람이 추천으로 받을 수 있는 최대 인원
  ('view_reward_unit', '10'),       -- 열람 보상 1단계당 포인트 (3단계 = 30P)
  ('daily_view_reward_cap', '10'),  -- 하루에 열람 보상을 받을 수 있는 글 수
  ('avatar_change_cost', '150')     -- 가입 후 아바타 변경 비용
on conflict (key) do update set value = excluded.value;

-- 예전 무료 주기 설정은 더 이상 쓰지 않아요
delete from public.app_settings where key in ('ad_cooldown_hours', 'extra_post_cost');

insert into public.categories (id, name, color, sort) values
  ('food',    '맛집',        '#ff7a59', 1),
  ('town',    '우리동네',    '#6f93e8', 2),
  ('event',   '이벤트',      '#5fcfbf', 3),
  ('flea',    '벼룩시장',    '#ff8a65', 4),
  ('job',     '구인구직',    '#9b84e6', 5),
  ('realty',  '부동산',      '#4f8ef7', 6),
  ('car',     '자동차',      '#5b7cfa', 7),
  ('hobby',   '취미/여가',   '#f06292', 8),
  ('pet',     '반려동물',    '#f2a65a', 9),
  ('life',    '생활용품',    '#f59f45', 10),
  ('beauty',  '뷰티/미용',   '#ec7fb0', 11),
  ('edu',     '교육/과외',   '#7e8ce0', 12),
  ('health',  '운동/건강',   '#4cc38a', 13),
  ('shop',    '쇼핑',        '#e8836b', 14),
  ('service', '서비스',      '#3b82f6', 15),
  ('etc',     '기타',        '#94a3b8', 16)
on conflict (id) do update set name = excluded.name, color = excluded.color, sort = excluded.sort;

-- 아바타 부품 목록 (지금은 전부 무료. 유료로 바꾸려면 is_premium=true, price_points/price_won 설정)
do $$
declare
  r record;
  i int;
begin
  for r in select * from (values
    ('face', 5), ('skin', 10), ('hair', 12), ('hairColor', 6), ('brow', 8), ('eye', 16),
    ('mouth', 6), ('blush', 7), ('top', 3), ('topColor', 6)
  ) as t(kind, n) loop
    for i in 0 .. r.n - 1 loop
      insert into public.avatar_items (key, kind) values (r.kind || ':' || i, r.kind)
      on conflict (key) do nothing;
    end loop;
  end loop;
  insert into public.avatar_items (key, kind) values ('cap:1', 'cap'), ('glasses:1', 'glasses'), ('bag:1', 'bag')
  on conflict (key) do nothing;
end $$;
-- 005_seed_regions.sql : 지역 목록 (tools/generate-regions.mjs 가 자동 생성한 파일)
-- 여러 번 실행해도 안전해요. (이미 있는 지역은 이름만 갱신)
insert into public.regions (code, parent_code, level, name) values
  ('SE', null, 1, '서울특별시'),
  ('SE-01', 'SE', 2, '강남구'),
  ('SE-01-01', 'SE-01', 3, '개포동'),
  ('SE-01-02', 'SE-01', 3, '논현동'),
  ('SE-01-03', 'SE-01', 3, '대치동'),
  ('SE-01-04', 'SE-01', 3, '도곡동'),
  ('SE-01-05', 'SE-01', 3, '삼성동'),
  ('SE-01-06', 'SE-01', 3, '세곡동'),
  ('SE-01-07', 'SE-01', 3, '수서동'),
  ('SE-01-08', 'SE-01', 3, '신사동'),
  ('SE-01-09', 'SE-01', 3, '압구정동'),
  ('SE-01-10', 'SE-01', 3, '역삼동'),
  ('SE-01-11', 'SE-01', 3, '일원동'),
  ('SE-01-12', 'SE-01', 3, '자곡동'),
  ('SE-01-13', 'SE-01', 3, '청담동'),
  ('SE-02', 'SE', 2, '서초구'),
  ('SE-02-01', 'SE-02', 3, '내곡동'),
  ('SE-02-02', 'SE-02', 3, '반포동'),
  ('SE-02-03', 'SE-02', 3, '방배동'),
  ('SE-02-04', 'SE-02', 3, '서초동'),
  ('SE-02-05', 'SE-02', 3, '양재동'),
  ('SE-02-06', 'SE-02', 3, '우면동'),
  ('SE-02-07', 'SE-02', 3, '잠원동'),
  ('SE-03', 'SE', 2, '송파구'),
  ('SE-03-01', 'SE-03', 3, '가락동'),
  ('SE-03-02', 'SE-03', 3, '거여동'),
  ('SE-03-03', 'SE-03', 3, '마천동'),
  ('SE-03-04', 'SE-03', 3, '문정동'),
  ('SE-03-05', 'SE-03', 3, '방이동'),
  ('SE-03-06', 'SE-03', 3, '삼전동'),
  ('SE-03-07', 'SE-03', 3, '석촌동'),
  ('SE-03-08', 'SE-03', 3, '송파동'),
  ('SE-03-09', 'SE-03', 3, '신천동'),
  ('SE-03-10', 'SE-03', 3, '오금동'),
  ('SE-03-11', 'SE-03', 3, '잠실동'),
  ('SE-03-12', 'SE-03', 3, '장지동'),
  ('SE-03-13', 'SE-03', 3, '풍납동'),
  ('SE-04', 'SE', 2, '마포구'),
  ('SE-04-01', 'SE-04', 3, '공덕동'),
  ('SE-04-02', 'SE-04', 3, '대흥동'),
  ('SE-04-03', 'SE-04', 3, '도화동'),
  ('SE-04-04', 'SE-04', 3, '망원동'),
  ('SE-04-05', 'SE-04', 3, '상암동'),
  ('SE-04-06', 'SE-04', 3, '서교동'),
  ('SE-04-07', 'SE-04', 3, '성산동'),
  ('SE-04-08', 'SE-04', 3, '신수동'),
  ('SE-04-09', 'SE-04', 3, '아현동'),
  ('SE-04-10', 'SE-04', 3, '연남동'),
  ('SE-04-11', 'SE-04', 3, '염리동'),
  ('SE-04-12', 'SE-04', 3, '용강동'),
  ('SE-04-13', 'SE-04', 3, '합정동'),
  ('SE-05', 'SE', 2, '종로구'),
  ('SE-06', 'SE', 2, '중구'),
  ('SE-07', 'SE', 2, '용산구'),
  ('SE-08', 'SE', 2, '성동구'),
  ('SE-09', 'SE', 2, '광진구'),
  ('SE-10', 'SE', 2, '동대문구'),
  ('SE-11', 'SE', 2, '중랑구'),
  ('SE-12', 'SE', 2, '성북구'),
  ('SE-13', 'SE', 2, '강북구'),
  ('SE-14', 'SE', 2, '도봉구'),
  ('SE-15', 'SE', 2, '노원구'),
  ('SE-16', 'SE', 2, '은평구'),
  ('SE-17', 'SE', 2, '서대문구'),
  ('SE-18', 'SE', 2, '양천구'),
  ('SE-19', 'SE', 2, '강서구'),
  ('SE-20', 'SE', 2, '구로구'),
  ('SE-21', 'SE', 2, '금천구'),
  ('SE-22', 'SE', 2, '영등포구'),
  ('SE-23', 'SE', 2, '동작구'),
  ('SE-24', 'SE', 2, '관악구'),
  ('SE-25', 'SE', 2, '강동구'),
  ('BS', null, 1, '부산광역시'),
  ('BS-01', 'BS', 2, '해운대구'),
  ('BS-01-01', 'BS-01', 3, '우동'),
  ('BS-01-02', 'BS-01', 3, '중동'),
  ('BS-01-03', 'BS-01', 3, '좌동'),
  ('BS-01-04', 'BS-01', 3, '송정동'),
  ('BS-01-05', 'BS-01', 3, '재송동'),
  ('BS-01-06', 'BS-01', 3, '반여동'),
  ('BS-01-07', 'BS-01', 3, '반송동'),
  ('BS-01-08', 'BS-01', 3, '석대동'),
  ('BS-02', 'BS', 2, '수영구'),
  ('BS-02-01', 'BS-02', 3, '남천동'),
  ('BS-02-02', 'BS-02', 3, '수영동'),
  ('BS-02-03', 'BS-02', 3, '망미동'),
  ('BS-02-04', 'BS-02', 3, '광안동'),
  ('BS-02-05', 'BS-02', 3, '민락동'),
  ('BS-03', 'BS', 2, '부산진구'),
  ('BS-03-01', 'BS-03', 3, '부전동'),
  ('BS-03-02', 'BS-03', 3, '전포동'),
  ('BS-03-03', 'BS-03', 3, '양정동'),
  ('BS-03-04', 'BS-03', 3, '범천동'),
  ('BS-03-05', 'BS-03', 3, '가야동'),
  ('BS-03-06', 'BS-03', 3, '당감동'),
  ('BS-03-07', 'BS-03', 3, '개금동'),
  ('BS-03-08', 'BS-03', 3, '초읍동'),
  ('BS-03-09', 'BS-03', 3, '부암동'),
  ('BS-03-10', 'BS-03', 3, '연지동'),
  ('BS-04', 'BS', 2, '남구'),
  ('BS-04-01', 'BS-04', 3, '대연동'),
  ('BS-04-02', 'BS-04', 3, '용호동'),
  ('BS-04-03', 'BS-04', 3, '용당동'),
  ('BS-04-04', 'BS-04', 3, '문현동'),
  ('BS-04-05', 'BS-04', 3, '우암동'),
  ('BS-04-06', 'BS-04', 3, '감만동'),
  ('BS-05', 'BS', 2, '동래구'),
  ('BS-05-01', 'BS-05', 3, '온천동'),
  ('BS-05-02', 'BS-05', 3, '명륜동'),
  ('BS-05-03', 'BS-05', 3, '사직동'),
  ('BS-05-04', 'BS-05', 3, '안락동'),
  ('BS-05-05', 'BS-05', 3, '명장동'),
  ('BS-05-06', 'BS-05', 3, '복천동'),
  ('BS-06', 'BS', 2, '연제구'),
  ('BS-06-01', 'BS-06', 3, '연산동'),
  ('BS-06-02', 'BS-06', 3, '거제동'),
  ('BS-07', 'BS', 2, '중구'),
  ('BS-08', 'BS', 2, '서구'),
  ('BS-09', 'BS', 2, '동구'),
  ('BS-10', 'BS', 2, '영도구'),
  ('BS-11', 'BS', 2, '북구'),
  ('BS-12', 'BS', 2, '사하구'),
  ('BS-13', 'BS', 2, '금정구'),
  ('BS-14', 'BS', 2, '강서구'),
  ('BS-15', 'BS', 2, '사상구'),
  ('BS-16', 'BS', 2, '기장군'),
  ('DG', null, 1, '대구광역시'),
  ('DG-01', 'DG', 2, '수성구'),
  ('DG-01-01', 'DG-01', 3, '범어동'),
  ('DG-01-02', 'DG-01', 3, '만촌동'),
  ('DG-01-03', 'DG-01', 3, '수성동'),
  ('DG-01-04', 'DG-01', 3, '두산동'),
  ('DG-01-05', 'DG-01', 3, '황금동'),
  ('DG-01-06', 'DG-01', 3, '지산동'),
  ('DG-01-07', 'DG-01', 3, '신매동'),
  ('DG-01-08', 'DG-01', 3, '고산동'),
  ('DG-02', 'DG', 2, '중구'),
  ('DG-03', 'DG', 2, '동구'),
  ('DG-04', 'DG', 2, '서구'),
  ('DG-05', 'DG', 2, '남구'),
  ('DG-06', 'DG', 2, '북구'),
  ('DG-07', 'DG', 2, '달서구'),
  ('DG-08', 'DG', 2, '달성군'),
  ('DG-09', 'DG', 2, '군위군'),
  ('IC', null, 1, '인천광역시'),
  ('IC-01', 'IC', 2, '연수구'),
  ('IC-01-01', 'IC-01', 3, '송도동'),
  ('IC-01-02', 'IC-01', 3, '연수동'),
  ('IC-01-03', 'IC-01', 3, '동춘동'),
  ('IC-01-04', 'IC-01', 3, '옥련동'),
  ('IC-01-05', 'IC-01', 3, '청학동'),
  ('IC-01-06', 'IC-01', 3, '선학동'),
  ('IC-02', 'IC', 2, '중구'),
  ('IC-03', 'IC', 2, '동구'),
  ('IC-04', 'IC', 2, '미추홀구'),
  ('IC-05', 'IC', 2, '남동구'),
  ('IC-06', 'IC', 2, '부평구'),
  ('IC-07', 'IC', 2, '계양구'),
  ('IC-08', 'IC', 2, '서구'),
  ('IC-09', 'IC', 2, '강화군'),
  ('IC-10', 'IC', 2, '옹진군'),
  ('GJ', null, 1, '광주광역시'),
  ('GJ-01', 'GJ', 2, '동구'),
  ('GJ-02', 'GJ', 2, '서구'),
  ('GJ-03', 'GJ', 2, '남구'),
  ('GJ-04', 'GJ', 2, '북구'),
  ('GJ-05', 'GJ', 2, '광산구'),
  ('DJ', null, 1, '대전광역시'),
  ('DJ-01', 'DJ', 2, '유성구'),
  ('DJ-01-01', 'DJ-01', 3, '봉명동'),
  ('DJ-01-02', 'DJ-01', 3, '어은동'),
  ('DJ-01-03', 'DJ-01', 3, '도룡동'),
  ('DJ-01-04', 'DJ-01', 3, '노은동'),
  ('DJ-01-05', 'DJ-01', 3, '관평동'),
  ('DJ-02', 'DJ', 2, '동구'),
  ('DJ-03', 'DJ', 2, '중구'),
  ('DJ-04', 'DJ', 2, '서구'),
  ('DJ-05', 'DJ', 2, '대덕구'),
  ('US', null, 1, '울산광역시'),
  ('US-01', 'US', 2, '중구'),
  ('US-02', 'US', 2, '남구'),
  ('US-03', 'US', 2, '동구'),
  ('US-04', 'US', 2, '북구'),
  ('US-05', 'US', 2, '울주군'),
  ('SJ', null, 1, '세종특별자치시'),
  ('SJ-01', 'SJ', 2, '세종시'),
  ('GG', null, 1, '경기도'),
  ('GG-01', 'GG', 2, '수원시'),
  ('GG-02', 'GG', 2, '성남시'),
  ('GG-03', 'GG', 2, '고양시'),
  ('GG-04', 'GG', 2, '용인시'),
  ('GG-05', 'GG', 2, '부천시'),
  ('GG-06', 'GG', 2, '안산시'),
  ('GG-07', 'GG', 2, '안양시'),
  ('GG-08', 'GG', 2, '남양주시'),
  ('GG-09', 'GG', 2, '화성시'),
  ('GG-10', 'GG', 2, '평택시'),
  ('GG-11', 'GG', 2, '의정부시'),
  ('GG-12', 'GG', 2, '시흥시'),
  ('GG-13', 'GG', 2, '파주시'),
  ('GG-14', 'GG', 2, '김포시'),
  ('GG-15', 'GG', 2, '광명시'),
  ('GG-16', 'GG', 2, '광주시'),
  ('GG-17', 'GG', 2, '군포시'),
  ('GG-18', 'GG', 2, '하남시'),
  ('GG-19', 'GG', 2, '오산시'),
  ('GG-20', 'GG', 2, '이천시'),
  ('GG-21', 'GG', 2, '양주시'),
  ('GG-22', 'GG', 2, '구리시'),
  ('GG-23', 'GG', 2, '안성시'),
  ('GG-24', 'GG', 2, '의왕시'),
  ('GG-25', 'GG', 2, '포천시'),
  ('GG-26', 'GG', 2, '여주시'),
  ('GG-27', 'GG', 2, '동두천시'),
  ('GG-28', 'GG', 2, '과천시'),
  ('GG-29', 'GG', 2, '양평군'),
  ('GG-30', 'GG', 2, '가평군'),
  ('GG-31', 'GG', 2, '연천군'),
  ('GW', null, 1, '강원특별자치도'),
  ('GW-01', 'GW', 2, '춘천시'),
  ('GW-02', 'GW', 2, '원주시'),
  ('GW-03', 'GW', 2, '강릉시'),
  ('GW-04', 'GW', 2, '동해시'),
  ('GW-05', 'GW', 2, '태백시'),
  ('GW-06', 'GW', 2, '속초시'),
  ('GW-07', 'GW', 2, '삼척시'),
  ('GW-08', 'GW', 2, '홍천군'),
  ('GW-09', 'GW', 2, '횡성군'),
  ('GW-10', 'GW', 2, '영월군'),
  ('GW-11', 'GW', 2, '평창군'),
  ('GW-12', 'GW', 2, '정선군'),
  ('GW-13', 'GW', 2, '철원군'),
  ('GW-14', 'GW', 2, '화천군'),
  ('GW-15', 'GW', 2, '양구군'),
  ('GW-16', 'GW', 2, '인제군'),
  ('GW-17', 'GW', 2, '고성군'),
  ('GW-18', 'GW', 2, '양양군'),
  ('CB', null, 1, '충청북도'),
  ('CB-01', 'CB', 2, '청주시'),
  ('CB-02', 'CB', 2, '충주시'),
  ('CB-03', 'CB', 2, '제천시'),
  ('CB-04', 'CB', 2, '보은군'),
  ('CB-05', 'CB', 2, '옥천군'),
  ('CB-06', 'CB', 2, '영동군'),
  ('CB-07', 'CB', 2, '증평군'),
  ('CB-08', 'CB', 2, '진천군'),
  ('CB-09', 'CB', 2, '괴산군'),
  ('CB-10', 'CB', 2, '음성군'),
  ('CB-11', 'CB', 2, '단양군'),
  ('CN', null, 1, '충청남도'),
  ('CN-01', 'CN', 2, '천안시'),
  ('CN-02', 'CN', 2, '공주시'),
  ('CN-03', 'CN', 2, '보령시'),
  ('CN-04', 'CN', 2, '아산시'),
  ('CN-05', 'CN', 2, '서산시'),
  ('CN-06', 'CN', 2, '논산시'),
  ('CN-07', 'CN', 2, '계룡시'),
  ('CN-08', 'CN', 2, '당진시'),
  ('CN-09', 'CN', 2, '금산군'),
  ('CN-10', 'CN', 2, '부여군'),
  ('CN-11', 'CN', 2, '서천군'),
  ('CN-12', 'CN', 2, '청양군'),
  ('CN-13', 'CN', 2, '홍성군'),
  ('CN-14', 'CN', 2, '예산군'),
  ('CN-15', 'CN', 2, '태안군'),
  ('JB', null, 1, '전북특별자치도'),
  ('JB-01', 'JB', 2, '전주시'),
  ('JB-02', 'JB', 2, '군산시'),
  ('JB-03', 'JB', 2, '익산시'),
  ('JB-04', 'JB', 2, '정읍시'),
  ('JB-05', 'JB', 2, '남원시'),
  ('JB-06', 'JB', 2, '김제시'),
  ('JB-07', 'JB', 2, '완주군'),
  ('JB-08', 'JB', 2, '진안군'),
  ('JB-09', 'JB', 2, '무주군'),
  ('JB-10', 'JB', 2, '장수군'),
  ('JB-11', 'JB', 2, '임실군'),
  ('JB-12', 'JB', 2, '순창군'),
  ('JB-13', 'JB', 2, '고창군'),
  ('JB-14', 'JB', 2, '부안군'),
  ('JN', null, 1, '전라남도'),
  ('JN-01', 'JN', 2, '목포시'),
  ('JN-02', 'JN', 2, '여수시'),
  ('JN-03', 'JN', 2, '순천시'),
  ('JN-04', 'JN', 2, '나주시'),
  ('JN-05', 'JN', 2, '광양시'),
  ('JN-06', 'JN', 2, '담양군'),
  ('JN-07', 'JN', 2, '곡성군'),
  ('JN-08', 'JN', 2, '구례군'),
  ('JN-09', 'JN', 2, '고흥군'),
  ('JN-10', 'JN', 2, '보성군'),
  ('JN-11', 'JN', 2, '화순군'),
  ('JN-12', 'JN', 2, '장흥군'),
  ('JN-13', 'JN', 2, '강진군'),
  ('JN-14', 'JN', 2, '해남군'),
  ('JN-15', 'JN', 2, '영암군'),
  ('JN-16', 'JN', 2, '무안군'),
  ('JN-17', 'JN', 2, '함평군'),
  ('JN-18', 'JN', 2, '영광군'),
  ('JN-19', 'JN', 2, '장성군'),
  ('JN-20', 'JN', 2, '완도군'),
  ('JN-21', 'JN', 2, '진도군'),
  ('JN-22', 'JN', 2, '신안군'),
  ('GB', null, 1, '경상북도'),
  ('GB-01', 'GB', 2, '포항시'),
  ('GB-02', 'GB', 2, '경주시'),
  ('GB-03', 'GB', 2, '김천시'),
  ('GB-04', 'GB', 2, '안동시'),
  ('GB-05', 'GB', 2, '구미시'),
  ('GB-06', 'GB', 2, '영주시'),
  ('GB-07', 'GB', 2, '영천시'),
  ('GB-08', 'GB', 2, '상주시'),
  ('GB-09', 'GB', 2, '문경시'),
  ('GB-10', 'GB', 2, '경산시'),
  ('GB-11', 'GB', 2, '의성군'),
  ('GB-12', 'GB', 2, '청송군'),
  ('GB-13', 'GB', 2, '영양군'),
  ('GB-14', 'GB', 2, '영덕군'),
  ('GB-15', 'GB', 2, '청도군'),
  ('GB-16', 'GB', 2, '고령군'),
  ('GB-17', 'GB', 2, '성주군'),
  ('GB-18', 'GB', 2, '칠곡군'),
  ('GB-19', 'GB', 2, '예천군'),
  ('GB-20', 'GB', 2, '봉화군'),
  ('GB-21', 'GB', 2, '울진군'),
  ('GB-22', 'GB', 2, '울릉군'),
  ('GN', null, 1, '경상남도'),
  ('GN-01', 'GN', 2, '창원시'),
  ('GN-02', 'GN', 2, '진주시'),
  ('GN-03', 'GN', 2, '통영시'),
  ('GN-04', 'GN', 2, '사천시'),
  ('GN-05', 'GN', 2, '김해시'),
  ('GN-06', 'GN', 2, '밀양시'),
  ('GN-07', 'GN', 2, '거제시'),
  ('GN-08', 'GN', 2, '양산시'),
  ('GN-09', 'GN', 2, '의령군'),
  ('GN-10', 'GN', 2, '함안군'),
  ('GN-11', 'GN', 2, '창녕군'),
  ('GN-12', 'GN', 2, '고성군'),
  ('GN-13', 'GN', 2, '남해군'),
  ('GN-14', 'GN', 2, '하동군'),
  ('GN-15', 'GN', 2, '산청군'),
  ('GN-16', 'GN', 2, '함양군'),
  ('GN-17', 'GN', 2, '거창군'),
  ('GN-18', 'GN', 2, '합천군'),
  ('JJ', null, 1, '제주특별자치도'),
  ('JJ-01', 'JJ', 2, '제주시'),
  ('JJ-01-01', 'JJ-01', 3, '연동'),
  ('JJ-01-02', 'JJ-01', 3, '노형동'),
  ('JJ-01-03', 'JJ-01', 3, '이도동'),
  ('JJ-01-04', 'JJ-01', 3, '아라동'),
  ('JJ-01-05', 'JJ-01', 3, '일도동'),
  ('JJ-01-06', 'JJ-01', 3, '삼도동'),
  ('JJ-01-07', 'JJ-01', 3, '용담동'),
  ('JJ-01-08', 'JJ-01', 3, '화북동'),
  ('JJ-02', 'JJ', 2, '서귀포시')
on conflict (code) do update set name = excluded.name;
-- ============================================================
-- 006_social_login_names.sql : 구글 + 카카오 로그인 지원
-- 카카오는 이름 대신 "닉네임"을 주기 때문에, 가입 시 이름칸 기본값을 여러 후보에서 찾아 채워요.
-- (비밀번호/이메일은 이 표에 저장하지 않아요. 이메일은 Supabase 로그인 시스템 안에만 있어요.)
-- 여러 번 실행해도 안전해요.
-- ============================================================
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_name text;
begin
  v_name := coalesce(
    nullif(new.raw_user_meta_data ->> 'full_name', ''),
    nullif(new.raw_user_meta_data ->> 'name', ''),
    nullif(new.raw_user_meta_data ->> 'nickname', ''),
    nullif(new.raw_user_meta_data ->> 'preferred_username', ''),
    nullif(new.raw_user_meta_data ->> 'user_name', ''),
    ''
  );
  insert into public.profiles (id, name, referral_code)
  values (new.id, left(v_name, 30), substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))
  on conflict (id) do nothing;
  return new;
end $$;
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
-- ============================================================
-- 009_referral_points.sql : 친구 추천 포인트 변경
--   추천해 준 사람 1000P / 추천코드로 가입한 사람 500P
--   금액은 app_settings 의 referral_referrer_bonus / referral_new_bonus 만 고치면 바뀌어요.
-- 여러 번 실행해도 안전해요.
-- ============================================================
insert into public.app_settings (key, value) values
  ('referral_referrer_bonus', '1000'),
  ('referral_new_bonus', '500')
on conflict (key) do update set value = excluded.value;
delete from public.app_settings where key = 'referral_bonus';

-- 가입 완료 (추천인 1000P / 가입자 500P 로 변경된 버전)
create or replace function public.complete_onboarding(
  p_name text, p_nickname text, p_member_type text, p_region_code text,
  p_interests text[], p_avatar jsonb, p_referral_code text default null
) returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_me public.profiles;
  v_ref public.profiles;
  v_ref_bonus int := public.setting_int('referral_referrer_bonus', 1000);   -- 추천해 준 사람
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
  perform public._add_points(v_uid, public.setting_int('signup_bonus', 100), 'signup_bonus');

  -- 친구 추천: 한 번만, 본인 코드 불가, 추천인당 최대 v_max 명
  if p_referral_code is not null and btrim(p_referral_code) <> '' then
    select * into v_ref from public.profiles where referral_code = lower(btrim(p_referral_code));
    if found and v_ref.id <> v_uid and v_ref.onboarded
       and (select count(*) from public.referrals where referrer_id = v_ref.id) < v_max then
      insert into public.referrals (referred_id, referrer_id) values (v_uid, v_ref.id);
      update public.profiles set referred_by = v_ref.id where id = v_uid;
      perform public._add_points(v_ref.id, v_ref_bonus, 'referral_referrer', v_uid);
      perform public._add_points(v_uid, v_new_bonus, 'referral_welcome', v_ref.id);
    end if;
  end if;
end $$;

-- ============================================================
-- 011_categories_five.sql : 카테고리를 5개만 남기기
--   소상공인 / 할인 이벤트 / 내 주변 / 기타 / 서비스   (나머지는 모두 삭제)
-- 안전하게 바꾸는 순서 (여러 번 실행해도 안전해요)
--   1) 새 5개를 넣어요 (이미 있는 event·town·etc·service 는 이름/순서만 바뀌어요)
--   2) 지워질 카테고리에 있던 글은 '기타'로 옮겨요 (글은 지워지지 않아요)
--   3) 회원의 관심분야에서도 지워질 항목만 빼요 (안 빼면 나중에 '프로필 저장'이 막혀요)
--   4) 마지막에 나머지 카테고리를 삭제해요
-- ============================================================

-- 1) 새 카테고리 5개 (보여지는 순서: 소상공인, 할인 이벤트, 내 주변, 기타, 서비스)
insert into public.categories (id, name, color, sort) values
  ('biz',     '소상공인',    '#2fbf8f', 1),
  ('event',   '할인 이벤트', '#ff7a59', 2),
  ('town',    '내 주변',     '#6f93e8', 3),
  ('etc',     '기타',        '#94a3b8', 4),
  ('service', '서비스',      '#3b82f6', 5)
on conflict (id) do update set name = excluded.name, color = excluded.color, sort = excluded.sort;

-- 2) 지워질 카테고리의 글 → '기타'
update public.posts
   set category = 'etc'
 where category is not null
   and category not in ('biz', 'event', 'town', 'etc', 'service');

-- 3) 회원 관심분야에서 지워질 항목만 제거 (남는 항목의 순서는 그대로)
update public.profiles p
   set interests = array(
         select t.i from unnest(p.interests) with ordinality as t(i, n)
          where t.i in ('biz', 'event', 'town', 'etc', 'service')
          order by t.n)
 where exists (
         select 1 from unnest(p.interests) as t(i)
          where t.i not in ('biz', 'event', 'town', 'etc', 'service'));

-- 4) 나머지 카테고리 삭제
delete from public.categories
 where id not in ('biz', 'event', 'town', 'etc', 'service');
-- ============================================================
-- 012: 비회원 둘러보기 · 관리자 무제한 글쓰기 · 사진 순서 변경 · 관리자 포인트 지급
-- (여러 번 실행해도 안전해요)
-- ============================================================

-- 1) 비회원(로그인 전)도 "글 목록/글 보기/댓글 보기"만 가능 -------------------------------
--    쓰기(좋아요·댓글·글쓰기 등)는 여전히 로그인 필요. 직접 표(posts) 읽기는 계속 막혀 있어요.
-- (이미 있는 옛 버전의 반환 형태가 달라도 에러 나지 않도록, 먼저 지우고 다시 만들어요. 지워지는 건 함수 "껍데기"뿐이고 데이터는 그대로예요)
drop function if exists public.get_feed(text, text, text, text, int, timestamptz, int);
drop function if exists public.get_post(uuid);
drop function if exists public.get_comments(uuid);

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
    select p.*,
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
      and (p_tab is null or p.tab = p_tab)
      and (p_category is null or p.category = p_category)
      and (p_region is null or p.region_code like p_region || '%')
      and (v_q is null or p.content ilike '%' || v_q || '%')
      and (v_uid is null or not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = p.author_id))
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
  return query
  select p.id, p.author_id, u.nickname, u.avatar, p.tab, p.category, p.region_code, r.name,
         p.content, p.image_paths, p.place_name, p.lat, p.lng, p.reward_level,
         p.view_count, p.like_count, p.comment_count, p.created_at,
         coalesce(exists (select 1 from public.likes l where l.post_id = p.id and l.user_id = v_uid), false),
         coalesce(p.author_id = v_uid, false)
    from public.posts p
    join public.profiles u on u.id = p.author_id
    left join public.regions r on r.code = p.region_code
   where p.id = p_id
     and (p.status = 'active' or (v_uid is not null and (p.author_id = v_uid or public.is_admin())));
end $$;

create or replace function public.get_comments(p_post_id uuid)
returns table (
  id uuid, author_id uuid, nickname text, avatar jsonb, content text, created_at timestamptz, is_mine boolean
) language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
begin
  return query
  select c.id, c.author_id, u.nickname, u.avatar, c.content, c.created_at, coalesce(c.author_id = v_uid, false)
    from public.comments c
    join public.profiles u on u.id = c.author_id
    join public.posts p on p.id = c.post_id
   where c.post_id = p_post_id
     and (p.status = 'active' or (v_uid is not null and (p.author_id = v_uid or public.is_admin())))
     and (v_uid is null or not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = c.author_id))
   order by c.created_at
   limit 100;
end $$;

grant execute on function public.get_feed(text, text, text, text, int, timestamptz, int) to anon, authenticated;
grant execute on function public.get_post(uuid) to anon, authenticated;
grant execute on function public.get_comments(uuid) to anon, authenticated;

-- 2) 글 등록: 관리자는 포인트 차감·하루 10개 제한 없음 (관리자 여부는 DB 표시로만 판단) ----------
create or replace function public.get_post_quota()
returns json language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_points int;
  v_cost int := public.setting_int('post_cost', 100);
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
  v_cost int := public.setting_int('post_cost', 100);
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
  if p_reward_level is null or p_reward_level not between 0 and 5 then raise exception 'invalid_reward_level'; end if;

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
          nullif(left(btrim(coalesce(p_place_name, '')), 80), ''), p_lat, p_lng, p_reward_level)
  returning id into v_id;
  return v_id;
end $$;

-- 3) 사진 순서 바꾸기: 내 글만, "같은 사진들을 순서만" 바꿀 수 있어요 (사진을 끼워 넣거나 지우는 건 불가) ----
create or replace function public.reorder_post_images(p_post_id uuid, p_paths text[])
returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_cur text[];
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select image_paths into v_cur from public.posts where id = p_post_id and author_id = v_uid for update;
  if not found then raise exception 'forbidden'; end if;
  if p_paths is null or cardinality(p_paths) <> cardinality(v_cur)
     or (select array_agg(x order by x) from unnest(p_paths) x) is distinct from (select array_agg(x order by x) from unnest(v_cur) x) then
    raise exception 'invalid_image_order';
  end if;
  update public.posts set image_paths = p_paths where id = p_post_id;
end $$;
revoke all on function public.reorder_post_images(uuid, text[]) from public, anon;
grant execute on function public.reorder_post_images(uuid, text[]) to authenticated;

-- 4) 관리자: 회원 목록 + 포인트 지급/회수 ------------------------------------------------------
create or replace function public.admin_list_users(p_query text default null, p_limit int default 30)
returns table (id uuid, nickname text, email text, member_type text, points int, is_admin boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = public, auth as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  select p.id, p.nickname, u.email::text, p.member_type, p.points, p.is_admin, p.created_at
    from public.profiles p
    join auth.users u on u.id = p.id
   where p.onboarded
     and (v_q is null or p.nickname ilike '%' || v_q || '%' or u.email ilike '%' || v_q || '%')
   order by p.created_at desc
   limit least(greatest(coalesce(p_limit, 30), 1), 100);
end $$;

create or replace function public.admin_grant_points(p_user uuid, p_delta int, p_memo text default null)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_new int;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_delta is null or p_delta = 0 or abs(p_delta) > 1000000 then raise exception 'invalid_amount'; end if;
  if not exists (select 1 from public.profiles where id = p_user) then raise exception 'user_not_found'; end if;
  if not public._add_points(p_user, p_delta, 'admin_grant') then raise exception 'not_enough_points'; end if;
  select points into v_new from public.profiles where id = p_user;
  return v_new;
end $$;

revoke all on function public.admin_list_users(text, int) from public, anon;
revoke all on function public.admin_grant_points(uuid, int, text) from public, anon;
grant execute on function public.admin_list_users(text, int) to authenticated;
grant execute on function public.admin_grant_points(uuid, int, text) to authenticated;
grant execute on function public.get_post_quota() to authenticated;
grant execute on function public.create_post(text, text, text, text, text[], text, double precision, double precision, int) to authenticated;

-- 5) 관리자 지정: stppcom@gmail.com (이미 가입/로그인한 적이 있어야 적용돼요. 아직이면 로그인 후 이 줄만 다시 실행)
update public.profiles
   set is_admin = true
 where id = (select id from auth.users where lower(email) = 'stppcom@gmail.com' limit 1);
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
-- ============================================================
-- 014: 새 글이 항상 맨 위 · 조회수 정확히 세기 · 관리자 포인트 무제한 · 글쓴이 프로필 보기
-- (여러 번 실행해도 안전해요)
-- ============================================================

-- 1) 목록: 지역 우선순위 없이 "가장 최근(끌어올린 시각)" 글이 맨 위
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
   where p_cursor_at is null
      or b.sort_at < p_cursor_at
   order by b.sort_at desc
   limit v_lim;
end $$;



grant execute on function public.get_feed(text, text, text, text, int, timestamptz, int) to anon, authenticated;

-- 2) 관리자는 포인트가 줄지 않음 (글 등록·아바타·열람 보상 지급 등 모든 차감이 면제)
create or replace function public._add_points(p_user uuid, p_delta int, p_reason text, p_ref uuid default null)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if p_delta < 0 and exists (select 1 from public.profiles where id = p_user and is_admin) then
    return true;
  end if;
  update public.profiles set points = points + p_delta
   where id = p_user and points + p_delta >= 0;
  if not found then
    return false;
  end if;
  insert into public.point_ledger (user_id, delta, reason, ref_id) values (p_user, p_delta, p_reason, p_ref);
  return true;
end $$;

-- 3) 조회수: 글을 열 때마다 1씩 (비회원·글쓴이 포함). 열람 보상은 로그인 회원이 글당 1번만 (글쓴이 본인 제외)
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
  select author_id, reward_level into v_author, v_level
    from public.posts where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;

  update public.posts set view_count = view_count + 1 where id = p_post_id;

  if v_uid is null or v_author = v_uid then return 0; end if;

  insert into public.post_views (user_id, post_id) values (v_uid, p_post_id) on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return 0; end if;          -- 이미 보상 확인한 글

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
revoke all on function public.view_post(uuid) from public;
grant execute on function public.view_post(uuid) to anon, authenticated;

-- 4) 글쓴이 프로필 보기 (공개해도 되는 것만: 닉네임·아바타·회원유형·지역·가입일·글 수)
create or replace function public.get_public_profile(p_user uuid)
returns table (id uuid, nickname text, avatar jsonb, member_type text, region_name text, created_at timestamptz, post_count int)
language sql stable security definer set search_path = public as $$
  select p.id, p.nickname, p.avatar, p.member_type, r.name, p.created_at,
         (select count(*)::int from public.posts x where x.author_id = p.id and x.status = 'active')
    from public.profiles p
    left join public.regions r on r.code = p.region_code
   where p.id = p_user and p.onboarded;
$$;
revoke all on function public.get_public_profile(uuid) from public;
grant execute on function public.get_public_profile(uuid) to anon, authenticated;


-- ===== 015 =====
-- 015: 열람 보상은 "보상 받기" 버튼을 눌러야만 / 한 사람이 한 글에 1번만 / 관리자는 남의 글·댓글·사진 삭제 가능
-- 여러 번 실행해도 안전해요. (014 다음에 실행)

-- 1) 글을 열 때: 조회수만 +1 (보상은 이제 여기서 주지 않아요)
drop function if exists public.view_post(uuid);
create or replace function public.view_post(p_post_id uuid)
returns int language plpgsql security definer set search_path = public as $$
begin
  update public.posts set view_count = view_count + 1 where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;
  return 0;
end $$;
revoke all on function public.view_post(uuid) from public, anon, authenticated;
grant execute on function public.view_post(uuid) to anon, authenticated;

-- 2) 보상 받기 버튼: 로그인 회원 / 글당 1번 / 내 글 제외 / 하루 한도
create or replace function public.claim_view_reward(p_post_id uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_author uuid;
  v_level int;
  v_unit int := public.setting_int('view_reward_unit', 10);
  v_cap int := public.setting_int('daily_view_reward_cap', 10);
  v_n int;
  v_today int;
  v_reward int;
begin
  if v_uid is null then raise exception 'login_required'; end if;
  select author_id, reward_level into v_author, v_level
    from public.posts where id = p_post_id and status = 'active';
  if not found then raise exception 'post_not_found'; end if;
  if v_author = v_uid then raise exception 'own_post'; end if;
  v_reward := coalesce(v_level, 0) * v_unit;
  if v_reward <= 0 then return 0; end if;

  -- 이미 받았는지 확인 (동시에 두 번 눌러도 1번만 통과)
  insert into public.post_views (user_id, post_id) values (v_uid, p_post_id) on conflict do nothing;
  update public.post_views set rewarded = true, viewed_on = public.kst_today()
   where user_id = v_uid and post_id = p_post_id and rewarded = false;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'already_claimed'; end if;

  select count(*) into v_today from public.post_views
   where user_id = v_uid and viewed_on = public.kst_today() and rewarded;
  if v_today > v_cap then
    update public.post_views set rewarded = false where user_id = v_uid and post_id = p_post_id;
    raise exception 'daily_cap';
  end if;

  if public._add_points(v_author, -v_reward, 'view_reward_paid', p_post_id) then
    perform public._add_points(v_uid, v_reward, 'view_reward', p_post_id);
    return v_reward;
  end if;
  -- 글쓴이 포인트 부족: 받은 것으로 치지 않아요
  update public.post_views set rewarded = false where user_id = v_uid and post_id = p_post_id;
  raise exception 'author_no_points';
end $$;
revoke all on function public.claim_view_reward(uuid) from public, anon, authenticated;
grant execute on function public.claim_view_reward(uuid) to authenticated;

-- 3) 이 글의 보상을 이미 받았는지 (버튼 모양을 정하는 데 사용)
create or replace function public.has_claimed_view_reward(p_post_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.post_views
                  where user_id = auth.uid() and post_id = p_post_id and rewarded);
$$;
revoke all on function public.has_claimed_view_reward(uuid) from public, anon, authenticated;
grant execute on function public.has_claimed_view_reward(uuid) to authenticated;

-- 4) 관리자: 모든 글·댓글 삭제 (이미 되어 있어도 다시 확실히 설정)
drop policy if exists posts_delete_own on public.posts;
create policy posts_delete_own on public.posts for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());
drop policy if exists comments_delete_own on public.comments;
create policy comments_delete_own on public.comments for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());

-- 5) 관리자: 남의 글 사진도 지울 수 있게 (글을 지울 때 사진이 저장소에 남지 않도록)
drop policy if exists "post_images_delete_admin" on storage.objects;
create policy "post_images_delete_admin" on storage.objects for delete to authenticated
  using (bucket_id = 'post-images' and public.is_admin());


-- ===== 016 =====
-- ============================================================
-- 016: 새 홈 화면용 (카테고리 6개 · 인기 검색어 · 홈 섹션 한 번에 불러오기)
--  1) 카테고리: 동네가게 / 할인이벤트 / 모임·행사 / 서비스 / 취미·재능 / 기타  ('내 주변'은 홈 아래쪽 카드로 이동)
--  2) 인기 검색어 저장 (날짜+검색어별 횟수만 저장, 누가 검색했는지는 저장 안 함)
--  3) get_home_sections(): 새로 올라온/핫한/오늘의 발견/인기 TOP5/할인 TOP5/인기 검색어/내 주변을 "1번 호출"로
-- 여러 번 실행해도 안전해요. (015 다음에 실행)
-- ============================================================

-- 1) 카테고리
insert into public.categories (id, name, color, sort) values
  ('biz',     '동네가게',  '#2fbf8f', 1),
  ('event',   '할인이벤트', '#ff7a59', 2),
  ('meet',    '모임·행사',  '#6f93e8', 3),
  ('service', '서비스',    '#3b82f6', 4),
  ('hobby',   '취미·재능',  '#c77dff', 5),
  ('etc',     '기타',      '#94a3b8', 6)
on conflict (id) do update set name = excluded.name, color = excluded.color, sort = excluded.sort;

-- 예전 '내 주변(town)' 글 → '모임·행사'로 옮김, 회원 관심분야도 같이 교체 (글은 지워지지 않아요)
update public.posts set category = 'meet' where category = 'town';
update public.profiles p
   set interests = array(
         select distinct case when i = 'town' then 'meet' else i end
           from unnest(p.interests) as i)
 where 'town' = any(p.interests);
delete from public.categories where id = 'town';

-- 2) 인기 검색어 (직접 접근 금지: 아래 함수로만)
create table if not exists public.search_terms (
  day  date not null default public.kst_today(),
  term text not null,
  cnt  int  not null default 1,
  primary key (day, term)
);
alter table public.search_terms enable row level security;
revoke all on public.search_terms from anon, authenticated;

create or replace function public.log_search(p_term text)
returns void language plpgsql security definer set search_path = public as $$
declare t text := lower(regexp_replace(btrim(coalesce(p_term, '')), '\s+', ' ', 'g'));
begin
  -- 한글/영문/숫자/띄어쓰기 2~20자만 (주소·특수문자·욕설 도배 방지용 최소 규칙)
  if t !~ '^[0-9a-z가-힣ㄱ-ㅎㅏ-ㅣ ]{2,20}$' then return; end if;
  insert into public.search_terms (day, term) values (public.kst_today(), t)
  on conflict (day, term) do update set cnt = public.search_terms.cnt + 1;
  if random() < 0.02 then delete from public.search_terms where day < public.kst_today() - 14; end if;
end $$;
revoke all on function public.log_search(text) from public, anon, authenticated;
grant execute on function public.log_search(text) to anon, authenticated;

-- 3) 홈 섹션 (1번 호출로 전부). 노출 기간(기본 10일) 안의 공개 글만, 내가 차단한 사람 글은 제외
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
    select p.id, p.tab, p.category, left(p.content, 120) as content, p.image_paths[1:1] as image_paths,
           p.region_code, r.name as region_name, p.view_count, p.like_count, p.comment_count, p.reward_level,
           coalesce(p.bumped_at, p.created_at) as sort_at,
           (p.view_count + p.like_count * 5 + p.comment_count * 3) as score
      from public.posts p
      left join public.regions r on r.code = p.region_code
     where p.status = 'active'
       and coalesce(p.bumped_at, p.created_at) > now() - make_interval(days => v_days)
       and (v_uid is null or not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = p.author_id))
  )
  select jsonb_build_object(
    'fresh', coalesce((select jsonb_agg(to_jsonb(x) order by x.sort_at desc)
                         from (select * from vis order by sort_at desc limit 10) x), '[]'::jsonb),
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


-- ===== 017 =====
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


-- ===== 018 =====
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


-- ===== 019 =====
-- ============================================================
-- 019: 회원 탈퇴 보강 — 서버 함수(Edge Function)가 없거나 실패해도 DB 에서 직접 탈퇴 처리
--  · 호출한 본인의 로그인 계정(auth.users)만 지워요 → 내 정보·글·댓글·좋아요·포인트·추천·알림이 연쇄 삭제
--  · 남의 계정은 지울 수 없어요 (함수에 대상 인자가 없고, 항상 "지금 로그인한 나"만 지움)
--  · 사진 파일은 앱이 먼저 지워요 (내 폴더 삭제 권한은 이미 있어요)
-- 여러 번 실행해도 안전해요. (018 다음에 실행)
-- ============================================================
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  delete from auth.users where id = v_uid;
end $$;
revoke all on function public.delete_my_account() from public, anon, authenticated;
grant execute on function public.delete_my_account() to authenticated;


-- ===== 020 =====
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


-- ===== 021 =====
-- ============================================================
-- 021: 가입 화면에서 닉네임이 이미 쓰이고 있는지 "다음" 누르기 전에 확인
--  · 돌려주는 값은 true/false 뿐이라 다른 사람의 정보는 하나도 새지 않아요
--  · 로그인한 회원만 호출 가능, 내 닉네임은 "사용 가능"으로 처리
-- 여러 번 실행해도 안전해요. (020 다음에 실행)
-- ============================================================
create or replace function public.is_nickname_available(p_nickname text)
returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  p_nickname := btrim(coalesce(p_nickname, ''));
  if p_nickname !~ '^[0-9A-Za-z가-힣_]{2,12}$' then return false; end if;
  return not exists (select 1 from public.profiles where lower(nickname) = lower(p_nickname) and id <> auth.uid());
end $$;
revoke all on function public.is_nickname_available(text) from public, anon, authenticated;
grant execute on function public.is_nickname_available(text) to authenticated;

-- ===== 022 =====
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

-- ===== 023 =====
-- 023: 글에 연락처(선택) 칸 추가 — 전화번호 / 카카오톡 ID 등 (최대 30자)
--  · 연락처는 로그인한 회원에게만 보여요 (비회원은 "로그인하면 볼 수 있어요")
--  · 내 글의 연락처만 내가 수정 가능 (기존 RLS 그대로)
--  · 기존 글은 연락처가 비어 있어요(null) → 그대로 잘 보여요
-- 여러 번 실행해도 안전해요. (022 다음에 실행)
alter table public.posts add column if not exists contact text;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'posts_contact_len') then
    alter table public.posts add constraint posts_contact_len check (contact is null or char_length(contact) <= 30);
  end if;
end $$;
grant update (contact) on public.posts to authenticated;

-- 글 1개 보기: 연락처 포함 (반환 모양이 바뀌어서 먼저 지우고 다시 만들어요)
drop function if exists public.get_post(uuid);
create or replace function public.get_post(p_id uuid)
returns table (
  id uuid, author_id uuid, nickname text, avatar jsonb, tab text, category text,
  region_code text, region_name text, content text, image_paths text[], place_name text,
  lat double precision, lng double precision, reward_level smallint,
  view_count int, like_count int, comment_count int, created_at timestamptz,
  liked boolean, is_mine boolean, bumped_at timestamptz, contact text, has_contact boolean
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
         coalesce(p.author_id = v_uid, false), coalesce(p.bumped_at, p.created_at),
         case when v_uid is not null then p.contact end,   -- 연락처는 로그인한 회원에게만 보여요 (비회원·크롤러 수집 방지)
         (p.contact is not null)
    from public.posts p
    join public.profiles u on u.id = p.author_id
    left join public.regions r on r.code = p.region_code
   where p.id = p_id
     and (p.status = 'active' or (v_uid is not null and (p.author_id = v_uid or public.is_admin())));
end $$;
revoke all on function public.get_post(uuid) from public;
grant execute on function public.get_post(uuid) to anon, authenticated;

-- 광고 등록: 연락처 인자 추가 (옛 함수는 지우고 새로 만들어요 — 두 개가 남으면 호출이 헷갈려요)
drop function if exists public.create_post(text, text, text, text, text[], text, double precision, double precision, int);
create or replace function public.create_post(
  p_tab text, p_content text, p_category text, p_region_code text, p_image_paths text[],
  p_place_name text, p_lat double precision, p_lng double precision, p_reward_level int,
  p_contact text default null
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

  insert into public.posts (author_id, tab, content, category, region_code, image_paths, place_name, lat, lng, reward_level, contact)
  values (v_uid, 'personal', p_content, p_category, p_region_code, p_image_paths,
          nullif(left(btrim(coalesce(p_place_name, '')), 80), ''), p_lat, p_lng, 0,
          nullif(left(btrim(coalesce(p_contact, '')), 30), ''))
  returning id into v_id;
  perform public._pay_referrer(v_uid);
  return v_id;
end $$;
revoke all on function public.create_post(text, text, text, text, text[], text, double precision, double precision, int, text) from public, anon;
grant execute on function public.create_post(text, text, text, text, text[], text, double precision, double precision, int, text) to authenticated;

-- ===== 024 =====
-- 024: 아바타 시스템 교체 (아바타 팩 적용)
--  · 옛 아바타(얼굴·피부·헤어 숫자 방식, 150P 변경권)를 완전히 없애고 새 아바타(아이템 구매 방식)로 바꿔요
--  · 아바타 팩의 avatar.sql 을 이 앱에 맞게 옮긴 것이에요
--      - 포인트: 팩의 wallets 표 대신 이 앱의 기존 포인트(profiles.points + 내역표)를 써요 → 포인트가 두 군데로 갈라지지 않아요
--      - 관리자: 팩의 admins 표 대신 이 앱의 기존 관리자 확인(is_admin)을 써요
--  · 모든 회원의 아바타는 새 아바타 기본 모양으로 처음부터 시작해요 (옛 아이템 구매 기록은 없어져요)
-- 여러 번 실행해도 안전해요. (023 다음에 실행)

-- 1) 옛 아바타 시스템 제거 (옛 모양일 때 딱 한 번만 실행돼요)
do $$ begin
  if exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'avatar_items' and column_name = 'key') then
    drop table if exists public.user_items cascade;
    drop table if exists public.avatar_items cascade;
    update public.profiles set avatar = '{}'::jsonb;
  end if;
end $$;
drop function if exists public.change_avatar(jsonb);
drop function if exists public._check_avatar(uuid, jsonb);

-- 2) 새 표
create table if not exists public.avatar_items (
  id    text primary key,
  price int not null check (price >= 0)
);
create table if not exists public.user_items (
  user_id uuid not null references public.profiles(id) on delete cascade,
  item_id text not null references public.avatar_items(id) on delete cascade,
  primary key (user_id, item_id)
);
create table if not exists public.user_avatars (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  state   jsonb not null
);

-- 3) 보안 규칙(RLS): 상품표는 누구나 읽기 / 내 보유 아이템·내 아바타는 나만 읽기 / 쓰기는 내 것만(구매는 함수로만)
alter table public.avatar_items enable row level security;
alter table public.user_items   enable row level security;
alter table public.user_avatars enable row level security;
grant select on public.avatar_items to anon, authenticated;
grant select on public.user_items to authenticated;
grant select, insert, update on public.user_avatars to authenticated;
drop policy if exists avatar_items_read on public.avatar_items;
create policy avatar_items_read on public.avatar_items for select using (true);
drop policy if exists user_items_read on public.user_items;
create policy user_items_read on public.user_items for select to authenticated using (auth.uid() = user_id);
drop policy if exists user_avatars_read on public.user_avatars;
create policy user_avatars_read on public.user_avatars for select to authenticated using (auth.uid() = user_id);
drop policy if exists user_avatars_insert on public.user_avatars;
create policy user_avatars_insert on public.user_avatars for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists user_avatars_update on public.user_avatars;
create policy user_avatars_update on public.user_avatars for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 4) 상품 목록 + 기본 가격 (팩 원본 그대로)
insert into public.avatar_items(id, price) values
('hair_short',0),
('hair_bob',0),
('hair_long',100),
('hair_twin',150),
('hair_bun',150),
('hair_pony',120),
('hair_curly',200),
('hair_spiky',100),
('top_tee',0),
('top_stripe',0),
('top_heart',80),
('top_star',80),
('top_hoodie',150),
('top_shirt',120),
('top_sailor',200),
('top_cardigan',150),
('top_puffer',250),
('top_apron',180),
('top_dress',300),
('top_party',400),
('bottom_shorts',0),
('bottom_pants',0),
('bottom_jeans',100),
('bottom_skirt',100),
('bottom_pleats',150),
('bottom_tutu',250),
('bottom_cargo',150),
('bottom_longskirt',180),
('shoes_sneaker',0),
('shoes_mary',100),
('shoes_boots',150),
('shoes_bunny',200),
('head_none',0),
('face_none',0),
('neck_none',0),
('hand_none',0),
('back_none',0),
('head_ribbon',100),
('head_cat',200),
('head_rabbit',200),
('head_crown',500),
('head_beret',150),
('head_flower',80),
('face_round',100),
('face_sun',150),
('face_heartg',200),
('neck_scarf',120),
('neck_pearl',200),
('neck_bell',100),
('hand_balloon',150),
('hand_ice',100),
('hand_bear',300),
('back_wings',400),
('back_bag',150),
('back_cape',350),
('eyes_shine',0),
('eyes_smile',0),
('eyes_wink',0),
('eyes_star',0),
('mouth_smile',0),
('mouth_open',0),
('mouth_cat',0),
('mouth_tongue',0),
('hair_wavy',150),
('hair_hime',200),
('hair_sidebraid',150),
('hair_braids',200),
('hair_cloud',200),
('hair_sidepony',120),
('hair_wolf',250),
('hair_pixie',100),
('top_tank',80),
('top_turtle',120),
('top_frill',150),
('top_vest',150),
('top_beart',150),
('top_cherry',150),
('top_rain',200),
('top_pajama',180),
('top_sundress',300),
('top_robe',400),
('bottom_bloomers',100),
('bottom_bell',150),
('bottom_gingham',150),
('bottom_denim',120),
('bottom_jogger',120),
('bottom_starleg',200),
('shoes_ribbonflat',120),
('shoes_red',200),
('shoes_starshoe',250),
('head_bearear',150),
('head_halo',250),
('head_witch',300),
('head_santa',250),
('head_tiara',350),
('head_clips',80),
('head_phones',200),
('head_cap',150),
('face_square',100),
('face_mask',80),
('face_whisker',60),
('face_freckle',60),
('face_starblush',100),
('neck_nribbon',100),
('neck_lei',200),
('neck_starneck',150),
('hand_umbrella',150),
('hand_flowers',150),
('hand_lolli',100),
('hand_wand',250),
('hand_gift',200),
('back_butterfly',350),
('back_foxtail',250),
('back_starbag',200),
('eyes_big',0),
('eyes_dot',0),
('eyes_heart',0),
('eyes_sleepy',0),
('eyes_cateye',0),
('eyes_lash',0),
('eyes_droop',0),
('mouth_smirk',0),
('mouth_teeth',0),
('mouth_oh',0),
('mouth_sad',0)
on conflict (id) do nothing;   -- 다시 실행해도 관리자가 바꾼 가격을 덮어쓰지 않아요

-- 5) 검사: 아바타 모양이 올바른지 + 사지 않은 유료 아이템은 못 입게 (회원가입 때도 같은 검사를 써요)
create or replace function public._check_avatar(p_user uuid, p_avatar jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_avatar is null or jsonb_typeof(p_avatar) <> 'object' or length(p_avatar::text) > 800 then
    raise exception 'invalid_avatar';
  end if;
  -- 숫자(색 번호)가 아닌 값은 반드시 상품표에 있는 아이템이어야 해요
  if exists (select 1 from jsonb_each_text(p_avatar) s
              where s.value !~ '^[0-9]{1,2}$' and not exists (select 1 from public.avatar_items i where i.id = s.value)) then
    raise exception 'invalid_avatar';
  end if;
  if exists (select 1 from jsonb_each_text(p_avatar) s
               join public.avatar_items i on i.id = s.value
              where i.price > 0
                and not exists (select 1 from public.user_items u where u.user_id = p_user and u.item_id = i.id)) then
    raise exception 'premium_item_locked';
  end if;
end $$;
revoke all on function public._check_avatar(uuid, jsonb) from public, anon, authenticated;

create or replace function public.trg_check_avatar() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public._check_avatar(new.user_id, new.state);
  return new;
end $$;
revoke all on function public.trg_check_avatar() from public, anon, authenticated;
drop trigger if exists check_avatar on public.user_avatars;
create trigger check_avatar before insert or update on public.user_avatars
  for each row execute function public.trg_check_avatar();

-- 저장한 아바타를 프로필(글·댓글에 보이는 얼굴)에도 자동으로 복사
create or replace function public.trg_sync_profile_avatar() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set avatar = new.state where id = new.user_id;
  return new;
end $$;
revoke all on function public.trg_sync_profile_avatar() from public, anon, authenticated;
drop trigger if exists sync_profile_avatar on public.user_avatars;
create trigger sync_profile_avatar after insert or update on public.user_avatars
  for each row execute function public.trg_sync_profile_avatar();

-- 6) 아이템 구매: 포인트 차감 + 보유 등록을 한 번에 (둘 다 되거나 둘 다 안 돼요). 관리자는 포인트가 차감되지 않아요
create or replace function public.buy_item(p_item text)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_price int;
  v_points int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select price into v_price from public.avatar_items where id = p_item;
  if v_price is null then raise exception 'no_item'; end if;
  if exists (select 1 from public.user_items where user_id = v_uid and item_id = p_item) then
    raise exception 'already_owned';
  end if;
  if v_price > 0 and not public._add_points(v_uid, -v_price, 'avatar_item') then
    raise exception 'not_enough_points';
  end if;
  insert into public.user_items (user_id, item_id) values (v_uid, p_item);
  select points into v_points from public.profiles where id = v_uid;
  return v_points;
end $$;
revoke all on function public.buy_item(text) from public, anon;
grant execute on function public.buy_item(text) to authenticated;

-- 7) 관리자 전용: 아이템 가격 변경 (관리자 확인은 서버가 해요)
create or replace function public.set_item_price(p_item text, p_price int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_price is null or p_price < 0 or p_price > 100000 then raise exception 'bad_price'; end if;
  update public.avatar_items set price = p_price where id = p_item;
  if not found then raise exception 'no_item'; end if;
end $$;
revoke all on function public.set_item_price(text, int) from public, anon;
grant execute on function public.set_item_price(text, int) to authenticated;


-- ===== 025 =====
-- 025: 글 수정에서 사진 추가·삭제·순서 변경
--  · 내 글만 가능, 사진은 최대 5장, 사진 경로는 반드시 "내 폴더(내 id/)" 안의 올바른 이름이어야 해요
--  · 기존 reorder_post_images(순서만 변경)는 그대로 두어요
-- 여러 번 실행해도 안전해요. (024 다음에 실행)
create or replace function public.set_post_images(p_post_id uuid, p_paths text[])
returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_img text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  p_paths := coalesce(p_paths, '{}');
  if cardinality(p_paths) > 5 then raise exception 'too_many_images'; end if;
  if (select count(distinct x) from unnest(p_paths) x) <> cardinality(p_paths) then raise exception 'invalid_image_path'; end if;
  foreach v_img in array p_paths loop
    if v_img !~ ('^' || v_uid::text || '/[0-9a-fA-F-]{36}\.(webp|jpg)$') then raise exception 'invalid_image_path'; end if;
  end loop;
  perform 1 from public.posts where id = p_post_id and author_id = v_uid for update;
  if not found then raise exception 'forbidden'; end if;
  update public.posts set image_paths = p_paths where id = p_post_id;
end $$;
revoke all on function public.set_post_images(uuid, text[]) from public, anon;
grant execute on function public.set_post_images(uuid, text[]) to authenticated;

-- ===== 026 =====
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

-- ===== 027 =====
-- ============================================================
-- 027: 인기 검색어를 관리자가 지울 수 있게 (부적절한 검색어 정리용)
--  - admin_delete_search_term(검색어): 관리자만 실행 가능(서버가 한 번 더 확인).
--    지운 검색어는 "금지 목록"에도 넣어서, 다른 사람이 또 검색해도 인기 검색어에 다시 나오지 않아요.
--  - log_search: 금지 목록에 있는 검색어는 기록하지 않아요.
-- 여러 번 실행해도 안전해요. (026 다음에 실행)
-- ============================================================

-- 1) 금지된 검색어 목록 (앱에서 직접 접근 금지: 아래 함수로만)
create table if not exists public.blocked_search_terms (
  term       text primary key,
  created_at timestamptz not null default now()
);
alter table public.blocked_search_terms enable row level security;
revoke all on public.blocked_search_terms from anon, authenticated;

-- 2) 검색어 기록 (016 과 같은 규칙 + 금지 목록은 건너뜀)
create or replace function public.log_search(p_term text)
returns void language plpgsql security definer set search_path = public as $$
declare t text := lower(regexp_replace(btrim(coalesce(p_term, '')), '\s+', ' ', 'g'));
begin
  if t !~ '^[0-9a-z가-힣ㄱ-ㅎㅏ-ㅣ ]{2,20}$' then return; end if;
  if exists (select 1 from public.blocked_search_terms b where b.term = t) then return; end if;
  insert into public.search_terms (day, term) values (public.kst_today(), t)
  on conflict (day, term) do update set cnt = public.search_terms.cnt + 1;
  if random() < 0.02 then delete from public.search_terms where day < public.kst_today() - 14; end if;
end $$;
revoke all on function public.log_search(text) from public, anon, authenticated;
grant execute on function public.log_search(text) to anon, authenticated;

-- 3) 관리자 전용: 인기 검색어 삭제
create or replace function public.admin_delete_search_term(p_term text)
returns void language plpgsql security definer set search_path = public as $$
declare t text := lower(regexp_replace(btrim(coalesce(p_term, '')), '\s+', ' ', 'g'));
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if t = '' or char_length(t) > 40 then return; end if;
  delete from public.search_terms where term = t;
  insert into public.blocked_search_terms (term) values (t) on conflict do nothing;
end $$;
revoke all on function public.admin_delete_search_term(text) from public, anon, authenticated;
grant execute on function public.admin_delete_search_term(text) to authenticated;

-- ===== 028 =====
-- ============================================================
-- 028: 글쓰기 "노출 지역"에 전국 추가
--  - 글의 지역(region_code)이 비어 있으면 "전국 노출" 이에요. 어느 지역으로 걸러 봐도 그 글이 나와요.
--  - create_post: 앱이 지역 코드에 'ALL' 을 보내면 전국으로 저장해요.
--  - get_feed: 지역 필터를 켜도 전국 글은 함께 보여 줘요.
-- 여러 번 실행해도 안전해요. (027 다음에 실행)
-- ============================================================

-- 1) 글 등록
create or replace function public.create_post(
  p_tab text, p_content text, p_category text, p_region_code text, p_image_paths text[],
  p_place_name text, p_lat double precision, p_lng double precision, p_reward_level int,
  p_contact text default null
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
  if p_region_code = 'ALL' then
    p_region_code := null;   -- 전국 노출: 지역 칸을 비워 두면 어느 지역에서 봐도 나와요
  else
    p_region_code := coalesce(p_region_code, v_me.region_code);
    if not exists (select 1 from public.regions where code = p_region_code) then raise exception 'invalid_region'; end if;
  end if;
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

  insert into public.posts (author_id, tab, content, category, region_code, image_paths, place_name, lat, lng, reward_level, contact)
  values (v_uid, 'personal', p_content, p_category, p_region_code, p_image_paths,
          nullif(left(btrim(coalesce(p_place_name, '')), 80), ''), p_lat, p_lng, 0,
          nullif(left(btrim(coalesce(p_contact, '')), 30), ''))
  returning id into v_id;
  perform public._pay_referrer(v_uid);
  return v_id;
end $$;
revoke all on function public.create_post(text, text, text, text, text[], text, double precision, double precision, int, text) from public, anon;
grant execute on function public.create_post(text, text, text, text, text[], text, double precision, double precision, int, text) to authenticated;

-- 2) 글 목록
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
      and (p_region is null or p.region_code is null or p.region_code like p_region || '%')   -- 전국 노출 글(region_code 비어 있음)은 어느 지역 필터에서도 보여요
      and (v_q is null or p.content ilike '%' || v_q || '%')
      and (v_uid is null or not exists (select 1 from public.blocks b where b.blocker_id = v_uid and b.blocked_id = p.author_id))
  )
  select b.id, b.author_id, u.nickname, u.avatar, b.tab, b.category,
         b.region_code, r.name, left(b.content, 200), b.image_paths, b.place_name,
         b.reward_level, b.view_count, b.like_count, b.comment_count, b.sort_at, b.rk
    from base b
    join public.profiles u on u.id = b.author_id
    left join public.regions r on r.code = b.region_code
   where p_cursor_at is null
      or b.sort_at < p_cursor_at
   order by b.sort_at desc
   limit v_lim;
end $$;



grant execute on function public.get_feed(text, text, text, text, int, timestamptz, int) to anon, authenticated;

-- ===== 029 =====
-- ============================================================
-- 029: 글 수정에서 "노출 지역"도 바꿀 수 있게
--  - set_post_region(글, 지역): 내 글만 바꿀 수 있어요. 지역 코드에 'ALL' 을 보내면 "전국 노출"이에요.
--  - (카테고리·내용·위치·연락처는 기존 권한으로 이미 수정 가능해서 SQL 변경이 없어요)
-- 여러 번 실행해도 안전해요. (028 다음에 실행)
-- ============================================================
create or replace function public.set_post_region(p_post_id uuid, p_region text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_code text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_region = 'ALL' then
    v_code := null;
  else
    if p_region is null or not exists (select 1 from public.regions where code = p_region) then
      raise exception 'invalid_region';
    end if;
    v_code := p_region;
  end if;
  update public.posts set region_code = v_code where id = p_post_id and author_id = v_uid;
  if not found then raise exception 'not_found'; end if;   -- 남의 글이거나 없는 글
end $$;
revoke all on function public.set_post_region(uuid, text) from public, anon, authenticated;
grant execute on function public.set_post_region(uuid, text) to authenticated;

-- ===== 030 =====
-- ============================================================
-- 030: 친구 추천 보상에 "아바타 파츠 랜덤 선물" 추가
--  - 친구가 프로필을 완성하거나 첫 광고를 올리면: 추천한 사람에게 포인트(기존) + 아직 없는 유료 파츠 1개를 랜덤 지급
--  - 지급된 파츠는 바로 "내 아이템"이 되고(아바타 꾸미기에서 사용 가능), 다음에 앱을 열 때 "선물 도착" 팝업이 떠요
--  - 이미 모든 유료 파츠를 가진 사람은 파츠 선물만 건너뛰어요 (포인트는 그대로 지급)
--  - profiles.pending_gifts: 아직 팝업으로 알려 주지 않은 선물 목록 (본인만 볼 수 있어요: get_my_profile 로만 읽힘)
-- 여러 번 실행해도 안전해요. (029 다음에 실행)
-- ============================================================

alter table public.profiles add column if not exists pending_gifts text[] not null default '{}';

-- 1) 랜덤 파츠 지급 (내부용 함수: 앱에서 직접 호출 불가)
create or replace function public._gift_random_part(p_user uuid)
returns text language plpgsql security definer set search_path = public as $$
declare v_item text;
begin
  select i.id into v_item
    from public.avatar_items i
   where i.price > 0
     and not exists (select 1 from public.user_items u where u.user_id = p_user and u.item_id = i.id)
   order by random()
   limit 1;
  if v_item is null then return null; end if;   -- 유료 파츠를 이미 다 가진 경우
  insert into public.user_items (user_id, item_id) values (p_user, v_item) on conflict do nothing;
  update public.profiles set pending_gifts = array_append(pending_gifts, v_item) where id = p_user;
  return v_item;
end $$;
revoke all on function public._gift_random_part(uuid) from public, anon, authenticated;

-- 2) 추천인 보상: 포인트 + 랜덤 파츠 (017 의 함수를 이어서 확장. 보상은 추천당 1번만)
create or replace function public._pay_referrer(p_referred uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_ref uuid;
begin
  update public.referrals set rewarded_at = now()
   where referred_id = p_referred and rewarded_at is null
  returning referrer_id into v_ref;
  if v_ref is not null then
    perform public._add_points(v_ref, public.setting_int('referral_referrer_bonus', 1000), 'referral_referrer', p_referred);
    perform public._gift_random_part(v_ref);
  end if;
end $$;
revoke all on function public._pay_referrer(uuid) from public, anon, authenticated;

-- 3) 선물 팝업을 보여 준 뒤 "알림 완료" 처리 (내 것만)
create or replace function public.ack_gifts()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  update public.profiles set pending_gifts = '{}' where id = auth.uid() and cardinality(pending_gifts) > 0;
end $$;
revoke all on function public.ack_gifts() from public, anon, authenticated;
grant execute on function public.ack_gifts() to authenticated;

-- ===== 031 =====
-- ============================================================
-- 031: 관리자 회원관리 — 실명 · 최종 방문 · 활동 현황 · 정렬
--  - profiles.last_seen_at: 회원이 앱을 연 가장 최근 시각. 앱을 켤 때 이미 부르는 get_my_profile 안에서
--    "10분에 한 번만" 기록해요 → 서버 호출이 늘지 않아요(비용 0). 이 SQL 이후에 방문한 때부터 기록돼요.
--  - admin_list_members: 관리자만 호출 가능(서버가 is_admin 확인). 실명·이메일·방문·글/댓글 수·신고받은 수를 한 번에 줘요.
--    정렬: seen(최근 방문) / joined(가입 최신) / joined_old(가입 오래된) / post(최신 글 쓴) / posts(글 많은) / points(포인트 많은)
-- 여러 번 실행해도 안전해요. (030 다음에 실행)
-- ============================================================

alter table public.profiles add column if not exists last_seen_at timestamptz;

-- 1) 내 정보 불러오기 (018 의 함수 + 최종 방문 시각 기록, 10분 간격)
create or replace function public.get_my_profile()
returns setof public.profiles language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  perform public._ensure_profile(auth.uid());
  perform public._expire_points(auth.uid());
  update public.profiles set last_seen_at = now()
   where id = auth.uid() and (last_seen_at is null or last_seen_at < now() - interval '10 minutes');
  return query select * from public.profiles where id = auth.uid();
end $$;
revoke all on function public.get_my_profile() from public, anon;
grant execute on function public.get_my_profile() to authenticated;

-- 2) 관리자 회원 목록
drop function if exists public.admin_list_members(text, text, int, int);
create function public.admin_list_members(
  p_query text default null, p_sort text default 'seen', p_limit int default 30, p_offset int default 0)
returns table (
  id uuid, nickname text, real_name text, email text, member_type text, points int, is_admin boolean,
  created_at timestamptz, last_seen_at timestamptz, login_streak int, last_login_bonus date,
  post_count bigint, comment_count bigint, last_post_at timestamptz, reported_count bigint, total_count bigint)
language plpgsql stable security definer set search_path = public, auth as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_sort text := case when p_sort in ('seen', 'joined', 'joined_old', 'post', 'posts', 'points') then p_sort else 'seen' end;
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  with m as (
    select p.id, p.nickname, p.name as real_name, u.email::text as email, p.member_type, p.points, p.is_admin,
           p.created_at, p.last_seen_at, p.login_streak, p.last_login_bonus,
           coalesce(pp.cnt, 0) as post_count, coalesce(cc.cnt, 0) as comment_count, pp.last_at as last_post_at,
           coalesce(rr.cnt, 0) as reported_count
      from public.profiles p
      join auth.users u on u.id = p.id
      left join (select author_id, count(*) cnt, max(created_at) last_at from public.posts group by author_id) pp on pp.author_id = p.id
      left join (select author_id, count(*) cnt from public.comments group by author_id) cc on cc.author_id = p.id
      left join (select po.author_id, count(*) cnt from public.reports r join public.posts po on po.id = r.post_id group by po.author_id) rr on rr.author_id = p.id
     where p.onboarded
       and (v_q is null or p.nickname ilike '%' || v_q || '%' or p.name ilike '%' || v_q || '%' or u.email ilike '%' || v_q || '%'))
  select m.id, m.nickname, m.real_name, m.email, m.member_type, m.points, m.is_admin, m.created_at, m.last_seen_at,
         m.login_streak, m.last_login_bonus, m.post_count, m.comment_count, m.last_post_at, m.reported_count,
         count(*) over () as total_count
    from m
   order by
     case when v_sort = 'seen' then m.last_seen_at end desc nulls last,
     case when v_sort = 'post' then m.last_post_at end desc nulls last,
     case when v_sort = 'posts' then m.post_count end desc,
     case when v_sort = 'points' then m.points end desc,
     case when v_sort = 'joined_old' then m.created_at end asc,
     m.created_at desc
   limit least(greatest(coalesce(p_limit, 30), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end $$;
revoke all on function public.admin_list_members(text, text, int, int) from public, anon, authenticated;
grant execute on function public.admin_list_members(text, text, int, int) to authenticated;

-- ===== 032 =====
-- 032: 관리자 회원관리 — 회원별 '좋아요 누른 개수' 표시 + 좋아요 많은 순 정렬
-- (031 을 먼저 실행한 뒤 실행. 여러 번 실행해도 안전)

-- 관리자 회원 목록 (좋아요 누른 개수 추가)
drop function if exists public.admin_list_members(text, text, int, int);
create function public.admin_list_members(
  p_query text default null, p_sort text default 'seen', p_limit int default 30, p_offset int default 0)
returns table (
  id uuid, nickname text, real_name text, email text, member_type text, points int, is_admin boolean,
  created_at timestamptz, last_seen_at timestamptz, login_streak int, last_login_bonus date,
  post_count bigint, comment_count bigint, like_count bigint, last_post_at timestamptz, reported_count bigint, total_count bigint)
language plpgsql stable security definer set search_path = public, auth as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_sort text := case when p_sort in ('seen', 'joined', 'joined_old', 'post', 'posts', 'likes', 'points') then p_sort else 'seen' end;
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  with m as (
    select p.id, p.nickname, p.name as real_name, u.email::text as email, p.member_type, p.points, p.is_admin,
           p.created_at, p.last_seen_at, p.login_streak, p.last_login_bonus,
           coalesce(pp.cnt, 0) as post_count, coalesce(cc.cnt, 0) as comment_count, coalesce(lk.cnt, 0) as like_count, pp.last_at as last_post_at,
           coalesce(rr.cnt, 0) as reported_count
      from public.profiles p
      join auth.users u on u.id = p.id
      left join (select author_id, count(*) cnt, max(created_at) last_at from public.posts group by author_id) pp on pp.author_id = p.id
      left join (select author_id, count(*) cnt from public.comments group by author_id) cc on cc.author_id = p.id
      left join (select user_id, count(*) cnt from public.likes group by user_id) lk on lk.user_id = p.id
      left join (select po.author_id, count(*) cnt from public.reports r join public.posts po on po.id = r.post_id group by po.author_id) rr on rr.author_id = p.id
     where p.onboarded
       and (v_q is null or p.nickname ilike '%' || v_q || '%' or p.name ilike '%' || v_q || '%' or u.email ilike '%' || v_q || '%'))
  select m.id, m.nickname, m.real_name, m.email, m.member_type, m.points, m.is_admin, m.created_at, m.last_seen_at,
         m.login_streak, m.last_login_bonus, m.post_count, m.comment_count, m.like_count, m.last_post_at, m.reported_count,
         count(*) over () as total_count
    from m
   order by
     case when v_sort = 'seen' then m.last_seen_at end desc nulls last,
     case when v_sort = 'post' then m.last_post_at end desc nulls last,
     case when v_sort = 'posts' then m.post_count end desc,
     case when v_sort = 'likes' then m.like_count end desc,
     case when v_sort = 'points' then m.points end desc,
     case when v_sort = 'joined_old' then m.created_at end asc,
     m.created_at desc
   limit least(greatest(coalesce(p_limit, 30), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end $$;
revoke all on function public.admin_list_members(text, text, int, int) from public, anon, authenticated;
grant execute on function public.admin_list_members(text, text, int, int) to authenticated;

-- ===== 033 =====
-- 033: 관리자 회원관리 — 회원 아바타(그림) 함께 내려주기
-- (032 를 먼저 실행한 뒤 실행. 여러 번 실행해도 안전)

-- 관리자 회원 목록 (아바타 추가)
drop function if exists public.admin_list_members(text, text, int, int);
create function public.admin_list_members(
  p_query text default null, p_sort text default 'seen', p_limit int default 30, p_offset int default 0)
returns table (
  id uuid, nickname text, real_name text, email text, member_type text, points int, is_admin boolean,
  created_at timestamptz, last_seen_at timestamptz, login_streak int, last_login_bonus date, avatar jsonb,
  post_count bigint, comment_count bigint, like_count bigint, last_post_at timestamptz, reported_count bigint, total_count bigint)
language plpgsql stable security definer set search_path = public, auth as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_sort text := case when p_sort in ('seen', 'joined', 'joined_old', 'post', 'posts', 'likes', 'points') then p_sort else 'seen' end;
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  with m as (
    select p.id, p.nickname, p.name as real_name, u.email::text as email, p.member_type, p.points, p.is_admin,
           p.created_at, p.last_seen_at, p.login_streak, p.last_login_bonus, p.avatar,
           coalesce(pp.cnt, 0) as post_count, coalesce(cc.cnt, 0) as comment_count, coalesce(lk.cnt, 0) as like_count, pp.last_at as last_post_at,
           coalesce(rr.cnt, 0) as reported_count
      from public.profiles p
      join auth.users u on u.id = p.id
      left join (select author_id, count(*) cnt, max(created_at) last_at from public.posts group by author_id) pp on pp.author_id = p.id
      left join (select author_id, count(*) cnt from public.comments group by author_id) cc on cc.author_id = p.id
      left join (select user_id, count(*) cnt from public.likes group by user_id) lk on lk.user_id = p.id
      left join (select po.author_id, count(*) cnt from public.reports r join public.posts po on po.id = r.post_id group by po.author_id) rr on rr.author_id = p.id
     where p.onboarded
       and (v_q is null or p.nickname ilike '%' || v_q || '%' or p.name ilike '%' || v_q || '%' or u.email ilike '%' || v_q || '%'))
  select m.id, m.nickname, m.real_name, m.email, m.member_type, m.points, m.is_admin, m.created_at, m.last_seen_at,
         m.login_streak, m.last_login_bonus, m.avatar, m.post_count, m.comment_count, m.like_count, m.last_post_at, m.reported_count,
         count(*) over () as total_count
    from m
   order by
     case when v_sort = 'seen' then m.last_seen_at end desc nulls last,
     case when v_sort = 'post' then m.last_post_at end desc nulls last,
     case when v_sort = 'posts' then m.post_count end desc,
     case when v_sort = 'likes' then m.like_count end desc,
     case when v_sort = 'points' then m.points end desc,
     case when v_sort = 'joined_old' then m.created_at end asc,
     m.created_at desc
   limit least(greatest(coalesce(p_limit, 30), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end $$;
revoke all on function public.admin_list_members(text, text, int, int) from public, anon, authenticated;
grant execute on function public.admin_list_members(text, text, int, int) to authenticated;

-- ===== 034 =====
-- 034: 관리자 회원관리 — ① 회원 추천 횟수 ② 최종 방문 기록이 없던 회원은 "다른 활동 기록"으로 추정해서 표시
-- (033 을 먼저 실행한 뒤 실행. 여러 번 실행해도 안전)

-- 관리자 회원 목록 (추천 횟수 · 방문 추정 추가)
drop function if exists public.admin_list_members(text, text, int, int);
create function public.admin_list_members(
  p_query text default null, p_sort text default 'seen', p_limit int default 30, p_offset int default 0)
returns table (
  id uuid, nickname text, real_name text, email text, member_type text, points int, is_admin boolean,
  created_at timestamptz, last_seen_at timestamptz, login_streak int, last_login_bonus date, avatar jsonb,
  post_count bigint, comment_count bigint, like_count bigint, last_post_at timestamptz, reported_count bigint,
  referral_count bigint, seen_estimated boolean, total_count bigint)
language plpgsql stable security definer set search_path = public, auth as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_sort text := case when p_sort in ('seen', 'joined', 'joined_old', 'post', 'posts', 'likes', 'refs', 'points') then p_sort else 'seen' end;
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  with m as (
    select p.id, p.nickname, p.name as real_name, u.email::text as email, p.member_type, p.points, p.is_admin,
           p.created_at,
           coalesce(p.last_seen_at, greatest((p.last_login_bonus::timestamp at time zone 'Asia/Seoul'), pp.last_at, cc.last_at, lk.last_at)) as last_seen_at,
           (p.last_seen_at is null) as seen_estimated,
           p.login_streak, p.last_login_bonus, p.avatar, coalesce(rf.cnt, 0) as referral_count,
           coalesce(pp.cnt, 0) as post_count, coalesce(cc.cnt, 0) as comment_count, coalesce(lk.cnt, 0) as like_count, pp.last_at as last_post_at,
           coalesce(rr.cnt, 0) as reported_count
      from public.profiles p
      join auth.users u on u.id = p.id
      left join (select author_id, count(*) cnt, max(created_at) last_at from public.posts group by author_id) pp on pp.author_id = p.id
      left join (select author_id, count(*) cnt, max(created_at) last_at from public.comments group by author_id) cc on cc.author_id = p.id
      left join (select user_id, count(*) cnt, max(created_at) last_at from public.likes group by user_id) lk on lk.user_id = p.id
      left join (select referrer_id, count(*) cnt from public.referrals group by referrer_id) rf on rf.referrer_id = p.id
      left join (select po.author_id, count(*) cnt from public.reports r join public.posts po on po.id = r.post_id group by po.author_id) rr on rr.author_id = p.id
     where p.onboarded
       and (v_q is null or p.nickname ilike '%' || v_q || '%' or p.name ilike '%' || v_q || '%' or u.email ilike '%' || v_q || '%'))
  select m.id, m.nickname, m.real_name, m.email, m.member_type, m.points, m.is_admin, m.created_at, m.last_seen_at,
         m.login_streak, m.last_login_bonus, m.avatar, m.post_count, m.comment_count, m.like_count, m.last_post_at, m.reported_count,
         m.referral_count, (m.seen_estimated and m.last_seen_at is not null) as seen_estimated,
         count(*) over () as total_count
    from m
   order by
     case when v_sort = 'seen' then m.last_seen_at end desc nulls last,
     case when v_sort = 'post' then m.last_post_at end desc nulls last,
     case when v_sort = 'posts' then m.post_count end desc,
     case when v_sort = 'likes' then m.like_count end desc,
     case when v_sort = 'refs' then m.referral_count end desc,
     case when v_sort = 'points' then m.points end desc,
     case when v_sort = 'joined_old' then m.created_at end asc,
     m.created_at desc
   limit least(greatest(coalesce(p_limit, 30), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end $$;
revoke all on function public.admin_list_members(text, text, int, int) from public, anon, authenticated;
grant execute on function public.admin_list_members(text, text, int, int) to authenticated;

-- ===== 035 =====
-- 035: 관리자 회원관리 — 아바타를 "꾸미기에서 저장한 아바타"(user_avatars) 우선으로, 없으면 프로필 아바타로 내려주기
-- (034 를 먼저 실행한 뒤 실행. 여러 번 실행해도 안전)

-- 관리자 회원 목록 (아바타 정확도 개선)
drop function if exists public.admin_list_members(text, text, int, int);
create function public.admin_list_members(
  p_query text default null, p_sort text default 'seen', p_limit int default 30, p_offset int default 0)
returns table (
  id uuid, nickname text, real_name text, email text, member_type text, points int, is_admin boolean,
  created_at timestamptz, last_seen_at timestamptz, login_streak int, last_login_bonus date, avatar jsonb,
  post_count bigint, comment_count bigint, like_count bigint, last_post_at timestamptz, reported_count bigint,
  referral_count bigint, seen_estimated boolean, total_count bigint)
language plpgsql stable security definer set search_path = public, auth as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_sort text := case when p_sort in ('seen', 'joined', 'joined_old', 'post', 'posts', 'likes', 'refs', 'points') then p_sort else 'seen' end;
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  with m as (
    select p.id, p.nickname, p.name as real_name, u.email::text as email, p.member_type, p.points, p.is_admin,
           p.created_at,
           coalesce(p.last_seen_at, greatest((p.last_login_bonus::timestamp at time zone 'Asia/Seoul'), pp.last_at, cc.last_at, lk.last_at)) as last_seen_at,
           (p.last_seen_at is null) as seen_estimated,
           p.login_streak, p.last_login_bonus, coalesce(ua.state, p.avatar) as avatar, coalesce(rf.cnt, 0) as referral_count,
           coalesce(pp.cnt, 0) as post_count, coalesce(cc.cnt, 0) as comment_count, coalesce(lk.cnt, 0) as like_count, pp.last_at as last_post_at,
           coalesce(rr.cnt, 0) as reported_count
      from public.profiles p
      join auth.users u on u.id = p.id
      left join (select author_id, count(*) cnt, max(created_at) last_at from public.posts group by author_id) pp on pp.author_id = p.id
      left join (select author_id, count(*) cnt, max(created_at) last_at from public.comments group by author_id) cc on cc.author_id = p.id
      left join (select user_id, count(*) cnt, max(created_at) last_at from public.likes group by user_id) lk on lk.user_id = p.id
      left join public.user_avatars ua on ua.user_id = p.id
      left join (select referrer_id, count(*) cnt from public.referrals group by referrer_id) rf on rf.referrer_id = p.id
      left join (select po.author_id, count(*) cnt from public.reports r join public.posts po on po.id = r.post_id group by po.author_id) rr on rr.author_id = p.id
     where p.onboarded
       and (v_q is null or p.nickname ilike '%' || v_q || '%' or p.name ilike '%' || v_q || '%' or u.email ilike '%' || v_q || '%'))
  select m.id, m.nickname, m.real_name, m.email, m.member_type, m.points, m.is_admin, m.created_at, m.last_seen_at,
         m.login_streak, m.last_login_bonus, m.avatar, m.post_count, m.comment_count, m.like_count, m.last_post_at, m.reported_count,
         m.referral_count, (m.seen_estimated and m.last_seen_at is not null) as seen_estimated,
         count(*) over () as total_count
    from m
   order by
     case when v_sort = 'seen' then m.last_seen_at end desc nulls last,
     case when v_sort = 'post' then m.last_post_at end desc nulls last,
     case when v_sort = 'posts' then m.post_count end desc,
     case when v_sort = 'likes' then m.like_count end desc,
     case when v_sort = 'refs' then m.referral_count end desc,
     case when v_sort = 'points' then m.points end desc,
     case when v_sort = 'joined_old' then m.created_at end asc,
     m.created_at desc
   limit least(greatest(coalesce(p_limit, 30), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end $$;
revoke all on function public.admin_list_members(text, text, int, int) from public, anon, authenticated;
grant execute on function public.admin_list_members(text, text, int, int) to authenticated;

-- ===== 036 =====
--  - _gift_random_part: 미리 정해 둔 파츠가 있으면 "그걸" 지급해요 (팝업에서 본 아이템 = 받는 아이템)
-- 여러 번 실행해도 안전해요. (035 다음에 실행 / 030 이 먼저 실행돼 있어야 해요)
-- ============================================================

alter table public.profiles add column if not exists next_gift text;

-- 1) 아직 없는 유료 파츠 중 하나 고르기 (내부용)
create or replace function public._pick_gift(p_user uuid)
returns text language sql security definer set search_path = public as $$
  select i.id from public.avatar_items i
   where i.price > 0
     and not exists (select 1 from public.user_items u where u.user_id = p_user and u.item_id = i.id)
   order by random() limit 1;
$$;
revoke all on function public._pick_gift(uuid) from public, anon, authenticated;

-- 2) 팝업용: 내가 받을 아이템 id (내 것만, 로그인 필요)
create or replace function public.get_next_gift()
returns text language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_item text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select next_gift into v_item from public.profiles where id = v_uid;
  if v_item is not null and (
       not exists (select 1 from public.avatar_items where id = v_item and price > 0)
       or exists (select 1 from public.user_items where user_id = v_uid and item_id = v_item)) then
    v_item := null;   -- 사라졌거나 이미 가진 파츠면 다시 정해요
  end if;
  if v_item is null then
    v_item := public._pick_gift(v_uid);
    update public.profiles set next_gift = v_item where id = v_uid;
  end if;
  return v_item;   -- 유료 파츠를 다 가졌으면 null
end $$;
revoke all on function public.get_next_gift() from public, anon, authenticated;
grant execute on function public.get_next_gift() to authenticated;

-- 3) 실제 지급: 미리 정해 둔 파츠 우선 (030 의 함수를 이어서 교체)
create or replace function public._gift_random_part(p_user uuid)
returns text language plpgsql security definer set search_path = public as $$
declare v_item text;
begin
  select next_gift into v_item from public.profiles where id = p_user;
  if v_item is not null and (
       not exists (select 1 from public.avatar_items where id = v_item and price > 0)
       or exists (select 1 from public.user_items where user_id = p_user and item_id = v_item)) then
    v_item := null;
  end if;
  if v_item is null then v_item := public._pick_gift(p_user); end if;
  if v_item is null then return null; end if;   -- 유료 파츠를 이미 다 가진 경우
  insert into public.user_items (user_id, item_id) values (p_user, v_item) on conflict do nothing;
  update public.profiles set pending_gifts = array_append(pending_gifts, v_item), next_gift = null where id = p_user;
  return v_item;
end $$;
revoke all on function public._gift_random_part(uuid) from public, anon, authenticated;

-- ===== 037 =====
create or replace function public.get_next_gift()
returns text language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_old text; v_item text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select next_gift into v_old from public.profiles where id = v_uid;
  select i.id into v_item from public.avatar_items i
   where i.price > 0
     and i.id is distinct from v_old   -- 방금 본 것과 다른 걸 우선
     and not exists (select 1 from public.user_items u where u.user_id = v_uid and u.item_id = i.id)
   order by random() limit 1;
  if v_item is null then v_item := public._pick_gift(v_uid); end if;   -- 후보가 하나뿐이면 그대로
  update public.profiles set next_gift = v_item where id = v_uid;
  return v_item;   -- 유료 파츠를 다 가졌으면 null
end $$;
revoke all on function public.get_next_gift() from public, anon, authenticated;
grant execute on function public.get_next_gift() to authenticated;

-- ===== 038 =====
alter table public.profiles add column if not exists next_gift_at timestamptz;
alter table public.referrals add column if not exists gift_item text;

-- 예전에 가입한 추천(보상 전)은 예전 규칙 유지: 이 칸을 "처음 만들 때만" 표시해 둬요
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'referrals' and column_name = 'gift_legacy') then
    alter table public.referrals add column gift_legacy boolean not null default false;
    update public.referrals set gift_legacy = true where rewarded_at is null;
  end if;
end $$;

-- 1) 팝업에 보여 줄 때마다 새 랜덤 아이템 + 보여 준 시각 기록
create or replace function public.get_next_gift()
returns text language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_old text; v_item text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select next_gift into v_old from public.profiles where id = v_uid;
  select i.id into v_item from public.avatar_items i
   where i.price > 0
     and i.id is distinct from v_old
     and not exists (select 1 from public.user_items u where u.user_id = v_uid and u.item_id = i.id)
   order by random() limit 1;
  if v_item is null then v_item := public._pick_gift(v_uid); end if;
  update public.profiles set next_gift = v_item, next_gift_at = case when v_item is null then null else now() end where id = v_uid;
  return v_item;
end $$;
revoke all on function public.get_next_gift() from public, anon, authenticated;
grant execute on function public.get_next_gift() to authenticated;

-- 2) 추천이 등록되는 순간: 추천인이 24시간 안에 팝업에서 본 아이템을 붙여 둬요
create or replace function public._referral_attach_gift()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  select p.next_gift into new.gift_item
    from public.profiles p
   where p.id = new.referrer_id
     and p.next_gift is not null
     and p.next_gift_at >= now() - interval '24 hours';
  return new;   -- 조건이 안 맞으면 gift_item 은 비어 있어요
end $$;
revoke all on function public._referral_attach_gift() from public, anon, authenticated;
drop trigger if exists referral_attach_gift on public.referrals;
create trigger referral_attach_gift before insert on public.referrals
  for each row execute function public._referral_attach_gift();

-- 3) 실제 지급 (내부용): 지정한 파츠. 이미 가졌거나 없어졌으면 다른 랜덤 파츠
create or replace function public._grant_gift(p_user uuid, p_item text)
returns text language plpgsql security definer set search_path = public as $$
declare v_item text := p_item;
begin
  if v_item is not null and (
       not exists (select 1 from public.avatar_items where id = v_item and price > 0)
       or exists (select 1 from public.user_items where user_id = p_user and item_id = v_item)) then
    v_item := null;
  end if;
  if v_item is null then v_item := public._pick_gift(p_user); end if;
  if v_item is null then return null; end if;   -- 유료 파츠를 이미 다 가진 경우
  insert into public.user_items (user_id, item_id) values (p_user, v_item) on conflict do nothing;
  update public.profiles set pending_gifts = array_append(pending_gifts, v_item), next_gift = null, next_gift_at = null where id = p_user;
  return v_item;
end $$;
revoke all on function public._grant_gift(uuid, text) from public, anon, authenticated;

create or replace function public._gift_random_part(p_user uuid)
returns text language sql security definer set search_path = public as $$
  select public._grant_gift(p_user, null);
$$;
revoke all on function public._gift_random_part(uuid) from public, anon, authenticated;

-- 4) 추천인 보상: 포인트(기존 그대로) + 붙어 있는 아이템 (예전 가입분은 랜덤)
create or replace function public._pay_referrer(p_referred uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_ref uuid; v_gift text; v_legacy boolean;
begin
  update public.referrals set rewarded_at = now()
   where referred_id = p_referred and rewarded_at is null
  returning referrer_id, gift_item, gift_legacy into v_ref, v_gift, v_legacy;
  if v_ref is not null then
    perform public._add_points(v_ref, public.setting_int('referral_referrer_bonus', 1000), 'referral_referrer', p_referred);
    if v_legacy then
      perform public._grant_gift(v_ref, null);
    elsif v_gift is not null then
      perform public._grant_gift(v_ref, v_gift);
    end if;
  end if;
end $$;
revoke all on function public._pay_referrer(uuid) from public, anon, authenticated;

-- ===== 039 =====

do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'first_ad_gift_at') then
    alter table public.profiles add column first_ad_gift_at timestamptz;
    update public.profiles p set first_ad_gift_at = now() where exists (select 1 from public.posts x where x.author_id = p.id);   -- 예전에 광고를 올린 회원은 제외
  end if;
end $$;

-- 조건이 모두 맞으면 1번만 지급 (내부용)
create or replace function public._try_first_ad_gift(p_uid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  update public.profiles set first_ad_gift_at = now()
   where id = p_uid and first_ad_gift_at is null and extra_bonus_at is not null
     and exists (select 1 from public.posts where author_id = p_uid)
  returning id into v_id;
  if v_id is not null then perform public._grant_gift(p_uid, null); end if;
end $$;
revoke all on function public._try_first_ad_gift(uuid) from public, anon, authenticated;

create or replace function public._trg_first_ad_post()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public._try_first_ad_gift(new.author_id);
  return null;
end $$;
revoke all on function public._trg_first_ad_post() from public, anon, authenticated;
drop trigger if exists first_ad_gift_on_post on public.posts;
create trigger first_ad_gift_on_post after insert on public.posts
  for each row execute function public._trg_first_ad_post();

create or replace function public._trg_first_ad_profile()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public._try_first_ad_gift(new.id);
  return null;
end $$;
revoke all on function public._trg_first_ad_profile() from public, anon, authenticated;
drop trigger if exists first_ad_gift_on_profile on public.profiles;
create trigger first_ad_gift_on_profile after update of extra_bonus_at on public.profiles
  for each row when (new.extra_bonus_at is not null and old.extra_bonus_at is distinct from new.extra_bonus_at)
  execute function public._trg_first_ad_profile();

-- ===== 040 =====
-- ============================================================
create or replace function public.touch_seen()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  update public.profiles set last_seen_at = now()
   where id = auth.uid() and (last_seen_at is null or last_seen_at < now() - interval '4 minutes');
end $$;
revoke all on function public.touch_seen() from public, anon;
grant execute on function public.touch_seen() to authenticated;

-- ===== 041 =====
create or replace function public.touch_seen()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  update public.profiles set last_seen_at = now()
   where id = auth.uid() and (last_seen_at is null or last_seen_at < now() - interval '9 minutes');
end $$;
revoke all on function public.touch_seen() from public, anon;
grant execute on function public.touch_seen() to authenticated;

-- ===== 042 =====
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

-- ===== 043 =====
-- ============================================================
-- 043: 관리자 페이지 "댓글" 탭 — 모든 글의 모든 댓글을 최신순으로 한 곳에서 보기
--  · 관리자만 볼 수 있어요 (서버가 is_admin() 으로 확인. 일반 회원이 불러오면 거부)
--  · 숨김 처리된 글의 댓글도 보여요 (글 상태 표시)
--  · 검색: 댓글 내용 · 작성자 닉네임 · 글 내용, 30개씩 "더 보기"
--  · 댓글 삭제는 기존 규칙 그대로 (작성자 본인 또는 관리자만 가능 · 남이 지울 수 없음)
-- 여러 번 실행해도 안전해요. (042 다음에 실행)
-- ============================================================
drop function if exists public.admin_list_comments(text, int, int);
create function public.admin_list_comments(
  p_query text default null, p_limit int default 30, p_offset int default 0)
returns table (
  id uuid, post_id uuid, post_preview text, post_status text,
  author_id uuid, nickname text, content text, created_at timestamptz, total_count bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_lim int := least(greatest(coalesce(p_limit, 30), 1), 50);
  v_off int := greatest(coalesce(p_offset, 0), 0);
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if v_q is not null then v_q := replace(replace(replace(left(v_q, 40), '\', '\\'), '%', '\%'), '_', '\_'); end if;
  return query
  select c.id, c.post_id, left(p.content, 60), p.status, c.author_id, u.nickname, c.content, c.created_at,
         count(*) over () as total_count
    from public.comments c
    join public.posts p on p.id = c.post_id
    left join public.profiles u on u.id = c.author_id
   where v_q is null
      or c.content ilike '%' || v_q || '%'
      or u.nickname ilike '%' || v_q || '%'
      or p.content ilike '%' || v_q || '%'
   order by c.created_at desc
   limit v_lim offset v_off;
end $$;
revoke all on function public.admin_list_comments(text, int, int) from public, anon, authenticated;
grant execute on function public.admin_list_comments(text, int, int) to authenticated;
