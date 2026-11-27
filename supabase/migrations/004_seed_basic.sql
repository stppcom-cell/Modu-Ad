-- ============================================================
-- 004_seed_basic.sql : 기본 설정값 / 관심분야 / 아바타 아이템 목록 넣기
-- 포인트 금액을 바꾸고 싶으면 이 숫자만 고치면 돼요 (SQL Editor 에서 update 해도 됨).
-- ============================================================

insert into public.app_settings (key, value) values
  ('login_bonus', '50'),            -- 하루 1번 로그인 보상
  ('referral_bonus', '200'),        -- 친구 추천 시 추천인/가입자 각각
  ('referral_max', '30'),           -- 한 사람이 추천으로 받을 수 있는 최대 인원
  ('view_reward_unit', '10'),       -- 열람 보상 1단계당 포인트 (3단계 = 30P)
  ('daily_view_reward_cap', '10'),  -- 하루에 열람 보상을 받을 수 있는 글 수
  ('ad_cooldown_hours', '24'),      -- 무료 광고 등록 주기(시간). 48 로 바꾸면 이틀에 한 번
  ('extra_post_cost', '100'),       -- 무료 주기 전에 추가로 올릴 때 드는 포인트
  ('avatar_change_cost', '150')     -- 가입 후 아바타 변경 비용
on conflict (key) do update set value = excluded.value;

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
  ('life',    '생활/중고',   '#f59f45', 10),
  ('beauty',  '뷰티/미용',   '#ec7fb0', 11),
  ('edu',     '교육/과외',   '#7e8ce0', 12),
  ('health',  '운동/건강',   '#4cc38a', 13),
  ('shop',    '쇼핑',        '#e8836b', 14)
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
