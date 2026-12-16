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
