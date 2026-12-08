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
