-- ============================================================
-- 001_schema.sql  :  "모두의 광고" 데이터 테이블(표) 만들기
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
