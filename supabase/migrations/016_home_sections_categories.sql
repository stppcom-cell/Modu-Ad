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
