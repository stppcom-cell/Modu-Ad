create table avatar_items(id text primary key, price int not null check(price>=0));
create table wallets(user_id uuid primary key references auth.users on delete cascade, points int not null default 0 check(points>=0));
create table user_items(user_id uuid references auth.users on delete cascade, item_id text references avatar_items, primary key(user_id,item_id));
create table user_avatars(user_id uuid primary key references auth.users on delete cascade, state jsonb not null);
alter table avatar_items enable row level security;
alter table wallets enable row level security;
alter table user_items enable row level security;
alter table user_avatars enable row level security;
create policy a on avatar_items for select using (true);
create policy b on wallets for select using (auth.uid()=user_id);
create policy c on user_items for select using (auth.uid()=user_id);
create policy d on user_avatars for select to authenticated using (true);
create policy e on user_avatars for insert to authenticated with check (auth.uid()=user_id);
create policy f on user_avatars for update to authenticated using (auth.uid()=user_id) with check (auth.uid()=user_id);

create function buy_item(p_item text) returns void language plpgsql security definer set search_path='' as $$
declare v int;
begin
  select price into v from public.avatar_items where id=p_item;
  if v is null then raise exception 'no item'; end if;
  insert into public.user_items values(auth.uid(),p_item);
  update public.wallets set points=points-v where user_id=auth.uid() and points>=v;
  if not found then raise exception 'not enough points'; end if;
end $$;
revoke execute on function buy_item(text) from public, anon;
grant execute on function buy_item(text) to authenticated;

create function check_avatar() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if exists(select 1 from pg_catalog.jsonb_each_text(new.state) s join public.avatar_items i on i.id=s.value
    where i.price>0 and not exists(select 1 from public.user_items u where u.user_id=new.user_id and u.item_id=i.id))
  then raise exception 'not owned'; end if;
  return new;
end $$;
create trigger check_avatar before insert or update on user_avatars for each row execute function check_avatar();

insert into avatar_items(id,price) values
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
on conflict(id) do update set price=excluded.price;

-- 관리자 전용: 가격 변경 (관리자 id를 admins 표에 한 번 직접 등록)
create table admins(user_id uuid primary key references auth.users on delete cascade);
alter table admins enable row level security;
create function set_item_price(p_item text, p_price int) returns void language plpgsql security definer set search_path='' as $$
begin
  if not exists(select 1 from public.admins where user_id=auth.uid()) then raise exception 'admin only'; end if;
  if p_price<0 then raise exception 'bad price'; end if;
  update public.avatar_items set price=p_price where id=p_item;
end $$;
revoke execute on function set_item_price(text,int) from public, anon;
grant execute on function set_item_price(text,int) to authenticated;
