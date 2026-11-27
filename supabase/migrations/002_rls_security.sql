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
