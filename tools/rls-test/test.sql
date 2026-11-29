-- 보안 자동 시험: 공격을 시도해 보고 "막혀야 하는 것"이 막히는지 확인해요. 마지막에 PASS/FAIL 요약이 나와요.
create temp table results(name text, ok boolean);
grant all on results to public;
create or replace function pg_temp.t(p_name text, p_ok boolean) returns void language sql as $$ insert into results values (p_name, p_ok) $$;

do $$
declare
  A uuid := '11111111-1111-1111-1111-111111111111'; B uuid := '22222222-2222-2222-2222-222222222222';
  av jsonb := '{"face":0,"skin":3,"hair":2,"hairColor":0,"brow":1,"eye":4,"mouth":1,"blush":1,"top":0,"topColor":0,"cap":false,"glasses":true,"bag":false}';
  code text; pid uuid; cid uuid; n int; v text; pts int; C uuid := '33333333-3333-3333-3333-333333333333'; r json;
  procedure_dummy int;
begin
  insert into auth.users(id, raw_user_meta_data) values (A,'{"full_name":"에이"}'),(B,'{"name":"비"}');
  select referral_code into code from profiles where id=A;

  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  perform complete_onboarding('에이','에이사장','business','BS-01-01',array['food'],av,null);
  reset role;
  perform set_config('request.jwt.claim.sub', B::text, true); set local role authenticated;
  perform complete_onboarding('비','비님','personal','BS-01-02',array['food'],av,code);
  reset role;
  select points into pts from profiles where id=A; insert into results values ('가입 100P + 친구 추천 1000P (추천인)', pts=1100);
  select points into pts from profiles where id=B; insert into results values ('가입 100P + 친구 추천 500P (가입자)', pts=600);

  -- A 가 글 작성 (매번 100P)
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  pid := create_post('business','오늘 오픈한 카페예요','food','BS-01-01',array[A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.webp'],'카페',35.16,129.16,3);
  reset role; insert into results values ('A가 글을 올릴 수 있다', pid is not null);
  select points into pts from profiles where id=A; insert into results values ('글 1개 등록 = 100P 차감', pts=1000);
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  perform create_post('business','두번째 글','food',null,'{}',null,null,null,2);
  reset role; select points into pts from profiles where id=A; insert into results values ('두번째 글도 100P 차감', pts=900);

  -- ★ 남의 글 수정/삭제 시도 (B 가 A 의 글을)
  perform set_config('request.jwt.claim.sub', B::text, true); set local role authenticated;
  update posts set content='해킹당함' where id=pid; get diagnostics n = row_count;
  reset role; insert into results values ('★ 남이 쓴 글을 다른 사람이 수정할 수 없다', n=0 and (select content from posts where id=pid)='오늘 오픈한 카페예요');
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  delete from posts where id=pid; get diagnostics n = row_count;
  reset role; insert into results values ('★ 남이 쓴 글을 다른 사람이 삭제할 수 없다', n=0 and exists(select 1 from posts where id=pid));
  -- 글 소유자 바꿔치기
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
    update posts set author_id=B where id=pid; reset role; insert into results values ('글의 작성자를 바꿀 수 없다(칸 권한)', false);
  exception when others then reset role; insert into results values ('글의 작성자를 바꿀 수 없다(칸 권한)', true); end;
  -- 내 글은 내가 수정 가능
  set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
  update posts set content='수정함' where id=pid; get diagnostics n = row_count; reset role;
  insert into results values ('내 글은 내가 수정할 수 있다', n=1);
  update posts set content='오늘 오픈한 카페예요' where id=pid;

  -- ★ 댓글
  perform set_config('request.jwt.claim.sub', B::text, true); set local role authenticated;
  insert into comments(post_id,author_id,content) values (pid,B,'B의 댓글'); reset role;
  select id into cid from comments limit 1;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    insert into comments(post_id,author_id,content) values (pid,A,'A인 척'); reset role; insert into results values ('남의 이름으로 댓글을 쓸 수 없다', false);
  exception when others then reset role; insert into results values ('남의 이름으로 댓글을 쓸 수 없다', true); end;
  set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
  update comments set content='A가 B댓글 수정' where id=cid; get diagnostics n = row_count; reset role;
  insert into results values ('★ 남이 쓴 댓글을 수정할 수 없다', n=0 and (select content from comments where id=cid)='B의 댓글');
  set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
  delete from comments where id=cid; get diagnostics n = row_count; reset role;
  insert into results values ('★ 남이 쓴 댓글을 삭제할 수 없다', n=0 and exists(select 1 from comments where id=cid));
  select comment_count into n from posts where id=pid; insert into results values ('댓글 수가 자동으로 +1 된다', n=1);

  -- ★ 포인트/권한 조작
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    update profiles set points=99999 where id=B; reset role; insert into results values ('★ 내 포인트를 직접 올릴 수 없다', false);
  exception when others then reset role; insert into results values ('★ 내 포인트를 직접 올릴 수 없다', true); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    update profiles set is_admin=true where id=B; reset role; insert into results values ('★ 스스로 관리자가 될 수 없다', false);
  exception when others then reset role; insert into results values ('★ 스스로 관리자가 될 수 없다', true); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    insert into point_ledger(user_id,delta,reason) values (B,500,'cheat'); reset role; insert into results values ('포인트 내역을 위조할 수 없다', false);
  exception when others then reset role; insert into results values ('포인트 내역을 위조할 수 없다', true); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform name from profiles where id=A; reset role; insert into results values ('다른 사람의 이름(실명)을 조회할 수 없다', false);
  exception when others then reset role; insert into results values ('다른 사람의 이름(실명)을 조회할 수 없다', true); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform referral_code, points from profiles where id=A; reset role; insert into results values ('다른 사람의 포인트/추천코드를 조회할 수 없다', false);
  exception when others then reset role; insert into results values ('다른 사람의 포인트/추천코드를 조회할 수 없다', true); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform admin_stats(); reset role; insert into results values ('★ 관리자가 아니면 관리자 기능을 쓸 수 없다', false);
  exception when others then reset role; insert into results values ('★ 관리자가 아니면 관리자 기능을 쓸 수 없다', sqlerrm like '%forbidden%'); end;

  -- 입력 검사
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
    perform create_post('personal','남의 사진 경로','food',null,array[B::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.webp'],null,null,null,1); reset role; insert into results values ('남의 폴더 사진을 내 글에 붙일 수 없다', false);
  exception when others then reset role; insert into results values ('남의 폴더 사진을 내 글에 붙일 수 없다', sqlerrm like '%invalid_image_path%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
    perform create_post('personal','별점 9','food',null,'{}',null,null,null,9); reset role; insert into results values ('열람 보상 별점은 0~5만 가능', false);
  exception when others then reset role; insert into results values ('열람 보상 별점은 0~5만 가능', sqlerrm like '%invalid_reward_level%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
    perform create_post('personal','사진 6장','food',null,array['a','b','c','d','e','f'],null,null,null,1); reset role; insert into results values ('사진은 5장까지만', false);
  exception when others then reset role; insert into results values ('사진은 5장까지만', sqlerrm like '%too_many_images%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform change_avatar('{"hair":99}'::jsonb); reset role; insert into results values ('잘못된 아바타 값은 거부', false);
  exception when others then reset role; insert into results values ('잘못된 아바타 값은 거부', sqlerrm like '%invalid_avatar%'); end;

  -- 열람 보상: 중복 방지 + 글쓴이 포인트에서 차감
  select points into pts from profiles where id=A;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  n := view_post(pid); reset role; insert into results values ('글을 처음 열람하면 보상(별 3개=30P)', n=30);
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  n := view_post(pid); reset role; insert into results values ('같은 글을 또 열면 보상 없음(어뷰징 방지)', n=0);
  insert into results values ('보상은 글쓴이 포인트에서 차감', (select points from profiles where id=A)=pts-30);
  set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
  n := view_post(pid); reset role; insert into results values ('내 글을 열람해도 보상 없음', n=0);

  -- 로그인 보너스 (하루 1번 10P) + 연속 7일 +50P + 랜덤 당첨
  update app_settings set value='100000000' where key='lucky_big_odds';
  update app_settings set value='100000000' where key='lucky_small_odds';   -- 사실상 당첨 없음
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role;
  insert into results values ('로그인 보너스 첫 수령 +10P (연속 1일)', (r->>'claimed')::boolean and (r->>'total')::int=10 and (r->>'streak')::int=1);
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role; insert into results values ('같은 날 두 번째는 0P', not (r->>'claimed')::boolean and (r->>'total')::int=0);
  update profiles set last_login_bonus = kst_today()-1, login_streak = 6 where id=B;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role;
  insert into results values ('7일 연속 로그인 = 10P + 추가 50P', (r->>'total')::int=60 and (r->>'streak_bonus')::int=50 and (r->>'streak')::int=7);
  update profiles set last_login_bonus = kst_today()-3, login_streak = 5 where id=B;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role;
  insert into results values ('하루 빠지면 연속이 1일로 초기화', (r->>'streak')::int=1 and (r->>'streak_bonus')::int=0);
  update app_settings set value='1' where key='lucky_small_odds';           -- 작은 상 확률 100% 로 바꿔서 지급 확인
  update profiles set last_login_bonus = kst_today()-1, login_streak = 0 where id=B;
  select points into pts from profiles where id=B;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role;
  insert into results values ('랜덤 당첨 시 +30P 지급 (10 + 30)', (r->>'lucky')::int=30 and (r->>'total')::int=40 and (select points from profiles where id=B)=pts+40);
  update app_settings set value='55' where key='lucky_small_odds'; update app_settings set value='500' where key='lucky_big_odds';
  insert into results values ('내역에 가입/로그인/당첨 기록', exists(select 1 from point_ledger where user_id=B and reason='login_lucky') and exists(select 1 from point_ledger where user_id=B and reason='signup_bonus'));

  -- 포인트가 모자라면 글을 못 올린다
  insert into auth.users(id, raw_user_meta_data) values (C,'{"name":"씨"}');
  perform set_config('request.jwt.claim.sub', C::text, true); set local role authenticated;
  perform complete_onboarding('씨','씨님','personal','BS-01-01',array['food'],av,null); reset role;
  select points into pts from profiles where id=C; insert into results values ('가입만 해도 100P 지급', pts=100);
  set local role authenticated; perform set_config('request.jwt.claim.sub', C::text, true);
  perform create_post('personal','첫 글','food',null,'{}',null,null,null,0); reset role;
  select points into pts from profiles where id=C; insert into results values ('가입 포인트 100P 로 글 1개 등록 → 0P', pts=0);
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', C::text, true);
    perform create_post('personal','포인트 없음','food',null,'{}',null,null,null,0); reset role; insert into results values ('포인트가 모자라면 글 등록 불가', false);
  exception when others then reset role; insert into results values ('포인트가 모자라면 글 등록 불가', sqlerrm like '%not_enough_points%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', C::text, true);
    perform claim_login_bonus(); update profiles set login_streak=999 where id=C; reset role; insert into results values ('★ 연속 로그인 일수를 직접 조작할 수 없다', false);
  exception when others then reset role; insert into results values ('★ 연속 로그인 일수를 직접 조작할 수 없다', true); end;

  -- 로그인 안 한 사람(anon)
  begin set local role anon; perform 1 from posts; reset role; insert into results values ('로그인 안 하면 글을 볼 수 없다', false);
  exception when others then reset role; insert into results values ('로그인 안 하면 글을 볼 수 없다', true); end;
  begin set local role anon; perform * from get_feed(); reset role; insert into results values ('로그인 안 하면 피드 함수를 쓸 수 없다', false);
  exception when others then reset role; insert into results values ('로그인 안 하면 피드 함수를 쓸 수 없다', true); end;

  -- 신고 3건 → 자동 숨김
  insert into auth.users(id) select gen_random_uuid() from generate_series(1,3);
  insert into reports(reporter_id, post_id, reason) select id, pid, 'spam' from profiles where id not in (A,B);
  insert into results values ('서로 다른 3명이 신고하면 글이 자동 숨김', (select status from posts where id=pid)='hidden');
end $$;

select case when ok then 'PASS' else '** FAIL **' end as 결과, name from results order by ok, name;
select count(*) filter (where ok) || ' / ' || count(*) || ' 통과' as 요약 from results;
