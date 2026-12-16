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
