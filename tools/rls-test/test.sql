-- 보안 자동 시험: 공격을 시도해 보고 "막혀야 하는 것"이 막히는지 확인해요. 마지막에 PASS/FAIL 요약이 나와요.
create temp table results(name text, ok boolean);
grant all on results to public;
create or replace function pg_temp.t(p_name text, p_ok boolean) returns void language sql as $$ insert into results values (p_name, p_ok) $$;

do $$
declare
  A uuid := '11111111-1111-1111-1111-111111111111'; B uuid := '22222222-2222-2222-2222-222222222222';
  av jsonb := '{"face":0,"skin":3,"hair":2,"hairColor":0,"brow":1,"eye":4,"mouth":1,"blush":1,"top":0,"topColor":0,"cap":false,"glasses":true,"bag":false}';
  code text; pid uuid; cid uuid; n int; v text; pts int; C uuid := '33333333-3333-3333-3333-333333333333'; r json;
  procedure_dummy int; r2 json;
begin
  insert into auth.users(id, raw_user_meta_data) values (A,'{"full_name":"에이"}'),(B,'{"name":"비"}');
  select referral_code into code from profiles where id=A;

  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  perform complete_onboarding('에이','에이사장','business','BS-01-01',array['biz'],av,null);
  reset role;
  perform set_config('request.jwt.claim.sub', B::text, true); set local role authenticated;
  perform complete_onboarding('비','비님','personal','BS-01-02',array['biz'],av,code);
  reset role;
  select points into pts from profiles where id=A; insert into results values ('020 가입 200P만 지급 (추천인 보상은 피추천인이 추가정보 입력/첫 광고 때)', pts=200);
  select points into pts from profiles where id=B; insert into results values ('020 가입 200 + 추천가입 500 = 700P (프로필 보너스 즉시 지급 없음)', pts=700);
  update profiles set points=1300 where id=A; update profiles set points=800 where id=B; update referrals set rewarded_at = now();   -- 아래 기존 시험이 같은 숫자로 이어지게 맞춤

  -- A 가 글 작성 (매번 300P)
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  pid := create_post('business','오늘 오픈한 카페예요','biz','BS-01-01',array[A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.webp'],'카페',35.16,129.16,3);
  reset role; insert into results values ('A가 글을 올릴 수 있다', pid is not null);
  select points into pts from profiles where id=A; insert into results values ('글 1개 등록 = 300P 차감', pts=1000);
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  perform create_post('business','두번째 글','biz',null,'{}',null,null,null,2);
  reset role; select points into pts from profiles where id=A; insert into results values ('두번째 글도 300P 차감', pts=700);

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
    perform create_post('personal','남의 사진 경로','biz',null,array[B::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.webp'],null,null,null,1); reset role; insert into results values ('남의 폴더 사진을 내 글에 붙일 수 없다', false);
  exception when others then reset role; insert into results values ('남의 폴더 사진을 내 글에 붙일 수 없다', sqlerrm like '%invalid_image_path%'); end;
  insert into results values ('별(열람 보상 단계) 제도 폐지: 별점을 보내도 0으로 저장', (select reward_level from posts where id=pid)=0);
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
    perform create_post('personal','사진 6장','biz',null,array['a','b','c','d','e','f'],null,null,null,1); reset role; insert into results values ('사진은 5장까지만', false);
  exception when others then reset role; insert into results values ('사진은 5장까지만', sqlerrm like '%too_many_images%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform change_avatar('{"hair":99}'::jsonb); reset role; insert into results values ('잘못된 아바타 값은 거부', false);
  exception when others then reset role; insert into results values ('잘못된 아바타 값은 거부', sqlerrm like '%invalid_avatar%'); end;

  -- 열람 포인트 버튼: 글당 1번, +4P, 3초 뒤 활성, 다른 회원 포인트는 안 깎임
  select points into pts from profiles where id=A;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  n := view_post(pid); reset role; insert into results values ('글을 열기만 하면 보상 없음(버튼을 눌러야 함)', n=0 and (select points from profiles where id=A)=pts);
  declare bp0 int; begin
  select points into bp0 from profiles where id=B;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform claim_view_reward(pid); reset role; insert into results values ('글 연 직후(3초 전)에는 보상 버튼 불가', false);
  exception when others then reset role; insert into results values ('글 연 직후(3초 전)에는 보상 버튼 불가', sqlerrm like '%too_early%'); end;
  update post_views set seen_at = now() - interval '10 seconds' where user_id=B and post_id=pid;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  n := claim_view_reward(pid); reset role; insert into results values ('3초 뒤 보상 버튼 = +4P', n=4 and (select points from profiles where id=B)=bp0+4);
  end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform claim_view_reward(pid); reset role; insert into results values ('같은 글에 보상 2번은 불가(어뷰징 방지)', false);
  exception when others then reset role; insert into results values ('같은 글에 보상 2번은 불가(어뷰징 방지)', sqlerrm like '%already_claimed%'); end;
  begin set local role anon; perform claim_view_reward(pid); reset role; insert into results values ('비회원은 보상 버튼 사용 불가', false);
  exception when others then reset role; insert into results values ('비회원은 보상 버튼 사용 불가', true); end;
  insert into results values ('보상은 글쓴이 포인트를 깎지 않는다(운영 지급)', (select points from profiles where id=A)=pts);
  set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
  begin perform claim_view_reward(pid); reset role; insert into results values ('내 글은 보상 받을 수 없음', false);
  exception when others then reset role; insert into results values ('내 글은 보상 받을 수 없음', sqlerrm like '%own_post%'); end;
  insert into results values ('열람 정책 상태 조회(받음·오늘 합계·정책값)', (select (get_view_reward_status(pid)->>'claimed')::boolean from (select 1) q) is not null);

  -- 로그인 보너스 (하루 1번 50P) + 연속 7일 +60P + 랜덤 당첨
  update app_settings set value='100000000' where key='lucky_big_odds';
  update app_settings set value='100000000' where key='lucky_small_odds';   -- 사실상 당첨 없음
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role;
  insert into results values ('로그인 보너스 첫 수령 +50P (연속 1일)', (r->>'claimed')::boolean and (r->>'total')::int=50 and (r->>'streak')::int=1);
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role; insert into results values ('같은 날 두 번째는 0P', not (r->>'claimed')::boolean and (r->>'total')::int=0);
  update profiles set last_login_bonus = kst_today()-1, login_streak = 6 where id=B;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role;
  insert into results values ('7일 연속 로그인 = 50P + 추가 60P', (r->>'total')::int=110 and (r->>'streak_bonus')::int=60 and (r->>'streak')::int=7);
  update profiles set last_login_bonus = kst_today()-3, login_streak = 5 where id=B;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role;
  insert into results values ('하루 빠지면 연속이 1일로 초기화', (r->>'streak')::int=1 and (r->>'streak_bonus')::int=0);
  update app_settings set value='1' where key='lucky_small_odds';           -- 작은 상 확률 100% 로 바꿔서 지급 확인
  update profiles set last_login_bonus = kst_today()-1, login_streak = 0 where id=B;
  select points into pts from profiles where id=B;
  set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
  r := claim_login_bonus(); reset role;
  insert into results values ('022 랜덤 당첨 시 그 날 합계 70P (기본 50 + 20)', (r->>'lucky')::int=20 and (r->>'total')::int=70 and (select points from profiles where id=B)=pts+70);
  update app_settings set value='100' where key='lucky_small_odds'; update app_settings set value='500' where key='lucky_big_odds';
  insert into results values ('내역에 가입/로그인/당첨 기록', exists(select 1 from point_ledger where user_id=B and reason='login_lucky') and exists(select 1 from point_ledger where user_id=B and reason='signup_bonus'));

  -- 포인트가 모자라면 글을 못 올린다
  insert into auth.users(id, raw_user_meta_data) values (C,'{"name":"씨"}');
  perform set_config('request.jwt.claim.sub', C::text, true); set local role authenticated;
  perform complete_onboarding('씨','씨님','personal','BS-01-01',array['biz'],av,null); reset role;
  select points into pts from profiles where id=C; insert into results values ('020 가입 200P 지급 (프로필 보너스는 추가정보 입력 때)', pts=200);
  update profiles set points=300 where id=C;
  set local role authenticated; perform set_config('request.jwt.claim.sub', C::text, true);
  perform create_post('personal','첫 글','biz',null,'{}',null,null,null,0); reset role;
  select points into pts from profiles where id=C; insert into results values ('가입 포인트 300P 로 글 1개 등록(300P) → 0P', pts=0);
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', C::text, true);
    perform create_post('personal','포인트 없음','biz',null,'{}',null,null,null,0); reset role; insert into results values ('포인트가 모자라면 글 등록 불가', false);
  exception when others then reset role; insert into results values ('포인트가 모자라면 글 등록 불가', sqlerrm like '%not_enough_points%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', C::text, true);
    perform claim_login_bonus(); update profiles set login_streak=999 where id=C; reset role; insert into results values ('★ 연속 로그인 일수를 직접 조작할 수 없다', false);
  exception when others then reset role; insert into results values ('★ 연속 로그인 일수를 직접 조작할 수 없다', true); end;

  -- 로그인 안 한 사람(anon)
  begin set local role anon; perform 1 from posts; reset role; insert into results values ('로그인 안 하면 글을 볼 수 없다', false);
  exception when others then reset role; insert into results values ('로그인 안 하면 글을 볼 수 없다', true); end;
  begin set local role anon; perform * from get_feed(); reset role; insert into results values ('비회원도 글 목록은 볼 수 있다(둘러보기)', true);
  exception when others then reset role; insert into results values ('비회원도 글 목록은 볼 수 있다(둘러보기)', false); end;
  begin set local role anon; perform * from get_post(pid); perform * from get_comments(pid); reset role; insert into results values ('비회원도 글/댓글 보기 가능', true);
  exception when others then reset role; insert into results values ('비회원도 글/댓글 보기 가능', false); end;
  begin set local role anon; perform create_post('personal','비회원 글','biz',null,'{}',null,null,null,0); reset role; insert into results values ('★ 비회원은 글을 쓸 수 없다', false);
  exception when others then reset role; insert into results values ('★ 비회원은 글을 쓸 수 없다', true); end;
  begin set local role anon; perform toggle_like(pid); reset role; insert into results values ('★ 비회원은 좋아요를 누를 수 없다', false);
  exception when others then reset role; insert into results values ('★ 비회원은 좋아요를 누를 수 없다', true); end;
  begin set local role anon; perform admin_list_users(); reset role; insert into results values ('★ 비회원은 회원목록을 볼 수 없다', false);
  exception when others then reset role; insert into results values ('★ 비회원은 회원목록을 볼 수 없다', true); end;

  -- ===== 012: 관리자 / 사진 순서 =====
  insert into auth.users(id, email, raw_user_meta_data) values ('44444444-4444-4444-4444-444444444444','stppcom@gmail.com','{"name":"관리"}');
  update profiles set is_admin = true where id = (select id from auth.users where lower(email)='stppcom@gmail.com');
  perform set_config('request.jwt.claim.sub','44444444-4444-4444-4444-444444444444', true); set local role authenticated;
  perform complete_onboarding('관리','관리자님','business','BS-01-01',array['biz'],av,null);
  reset role;
  update profiles set points = 0, is_admin = true where id='44444444-4444-4444-4444-444444444444';
  perform set_config('request.jwt.claim.sub','44444444-4444-4444-4444-444444444444', true); set local role authenticated;
  for n in 1..12 loop perform create_post('business','관리자 글 '||n,'biz','BS',null,'서울시 어딘가',null,null,0); end loop;
  reset role;
  select points into pts from profiles where id='44444444-4444-4444-4444-444444444444';
  insert into results values ('관리자는 포인트 0이어도 글을 12개 올릴 수 있다(무제한, 시/도 전체 노출)', pts=0 and (select count(*) from posts where author_id='44444444-4444-4444-4444-444444444444')=12);
  -- 일반 회원이 어느 단계 지역이든 글쓰기 (시/도 전체, 구 전체)
  update profiles set points = 1000 where id=A;
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  perform create_post('business','시전체','biz','BS',null,null,null,null,0);
  perform create_post('business','구전체','biz','BS-01',null,null,null,null,0);
  reset role; insert into results values ('노출지역을 시/도·구/군 단위로도 글 등록 가능', true);
  -- 일반 회원이 관리자 기능 사용 시도
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform admin_grant_points(B, 99999, 'x'); reset role; insert into results values ('★ 일반 회원은 포인트를 지급할 수 없다', false);
  exception when others then reset role; insert into results values ('★ 일반 회원은 포인트를 지급할 수 없다', sqlerrm like '%forbidden%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform admin_list_users(); reset role; insert into results values ('★ 일반 회원은 회원 목록을 볼 수 없다', false);
  exception when others then reset role; insert into results values ('★ 일반 회원은 회원 목록을 볼 수 없다', sqlerrm like '%forbidden%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    update profiles set is_admin = true where id = B; reset role; insert into results values ('★ 스스로 관리자가 될 수 없다', false);
  exception when others then reset role; insert into results values ('★ 스스로 관리자가 될 수 없다', true); end;
  -- 관리자 포인트 지급
  select points into pts from profiles where id=B;
  perform set_config('request.jwt.claim.sub','44444444-4444-4444-4444-444444444444', true); set local role authenticated;
  perform admin_grant_points(B, 700, '이벤트'); r := (select json_agg(x) from admin_list_users('비님') x);
  reset role;
  insert into results values ('관리자는 회원에게 포인트를 지급할 수 있다', (select points from profiles where id=B)=pts+700 and r::text like '%비님%');
  insert into results values ('지급 내역이 기록된다(admin_grant)', exists(select 1 from point_ledger where user_id=B and reason='admin_grant' and delta=700));
  begin set local role authenticated; perform set_config('request.jwt.claim.sub','44444444-4444-4444-4444-444444444444', true);
    perform admin_grant_points(B, -99999999, null); reset role; insert into results values ('지급 한도(±100만) 초과 거부', false);
  exception when others then reset role; insert into results values ('지급 한도(±100만) 초과 거부', sqlerrm like '%invalid_amount%'); end;
  -- 사진 순서 변경
  update posts set image_paths = array[A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1.webp', A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2.webp', A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3.webp'] where id=pid;
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  perform reorder_post_images(pid, array[A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3.webp', A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1.webp', A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2.webp']);
  reset role;
  insert into results values ('내 글 사진 순서를 바꿀 수 있다', (select image_paths[1] from posts where id=pid) like '%aaa3.webp');
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
    perform reorder_post_images(pid, array[A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3.webp', A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa9.webp', A::text||'/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2.webp']);
    reset role; insert into results values ('★ 순서 변경으로 다른 사진을 끼워 넣을 수 없다', false);
  exception when others then reset role; insert into results values ('★ 순서 변경으로 다른 사진을 끼워 넣을 수 없다', sqlerrm like '%invalid_image_order%'); end;
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform reorder_post_images(pid, (select image_paths from posts where id=pid)); reset role; insert into results values ('★ 남의 글 사진 순서를 바꿀 수 없다', false);
  exception when others then reset role; insert into results values ('★ 남의 글 사진 순서를 바꿀 수 없다', sqlerrm like '%forbidden%'); end;

  -- ===== 013: 끌어올리기 / 노출기간 =====
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', A::text, true);
    perform bump_post(pid); reset role; insert into results values ('24시간 안에는 끌어올릴 수 없다', false);
  exception when others then reset role; insert into results values ('24시간 안에는 끌어올릴 수 없다', sqlerrm like '%bump_too_soon%'); end;
  update posts set bumped_at = now() - interval '2 days' where id = pid;
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  perform bump_post(pid); reset role;
  insert into results values ('24시간이 지나면 끌어올릴 수 있다', (select bumped_at from posts where id=pid) > now() - interval '1 minute');
  begin set local role authenticated; perform set_config('request.jwt.claim.sub', B::text, true);
    perform bump_post(pid); reset role; insert into results values ('★ 남의 글은 끌어올릴 수 없다', false);
  exception when others then reset role; insert into results values ('★ 남의 글은 끌어올릴 수 없다', sqlerrm like '%forbidden%'); end;
  update posts set bumped_at = now() - interval '11 days' where id = pid;
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  insert into results values ('노출 기간(10일)이 지난 글은 목록에서 빠진다', not exists (select 1 from get_feed() where id = pid));
  insert into results values ('기간이 지나도 글 주소로는 열린다', exists (select 1 from get_post(pid)));
  reset role;
  update posts set bumped_at = now() where id = pid;

  -- ===== 014: 조회수 / 최신순 / 관리자 무제한 / 프로필 =====
  select view_count into n from posts where id=pid;
  set local role anon; perform view_post(pid); reset role;
  insert into results values ('비회원이 글을 열어도 조회수가 오른다', (select view_count from posts where id=pid) = n + 1);
  perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
  perform view_post(pid); reset role;
  insert into results values ('글쓴이가 열어도 조회수가 오른다(보상은 없음)', (select view_count from posts where id=pid) = n + 2);
  -- 관리자 글을 열람하면: 읽은 사람은 보상, 관리자 포인트는 그대로(무제한)
  declare apid uuid; bp int; ap int; begin
    perform set_config('request.jwt.claim.sub','44444444-4444-4444-4444-444444444444', true); set local role authenticated;
    apid := create_post('business','관리자 보상글','biz','BS',null,null,null,null,2); reset role;
    update profiles set points = 1000 where id=B;   -- 018: 보유 한도(1500P)에 걸리지 않게 낮춰 둠
    select points into bp from profiles where id=B;
    perform set_config('request.jwt.claim.sub', B::text, true); set local role authenticated;
    perform view_post(apid); reset role;
    update post_views set seen_at = now() - interval '10 seconds' where user_id=B and post_id=apid;
    -- 하루 한도: 한도를 4P로 낮추면 오늘 이미 4P를 받았으므로 거부
    update app_settings set value='4' where key='view_click_daily_cap';
    begin perform set_config('request.jwt.claim.sub', B::text, true); set local role authenticated;
      perform claim_view_reward(apid); reset role; insert into results values ('하루 한도를 넘으면 보상 불가', false);
    exception when others then reset role; insert into results values ('하루 한도를 넘으면 보상 불가', sqlerrm like '%daily_cap%'); end;
    update app_settings set value='20' where key='view_click_daily_cap';
    perform set_config('request.jwt.claim.sub', B::text, true); set local role authenticated;
    n := claim_view_reward(apid); reset role;
    select points into ap from profiles where id='44444444-4444-4444-4444-444444444444';
    insert into results values ('관리자 글 열람: 읽은 사람은 보상을 받는다', n > 0 and (select points from profiles where id=B) = bp + n);
    insert into results values ('관리자 포인트는 줄지 않는다(무제한)', ap = 0);
    -- 최신순: 방금 올린 관리자 글이 목록 맨 위 (테스트는 한 트랜잭션이라 시각을 직접 찍어 줘요)
    update posts set bumped_at = now() + interval '1 minute' where id = apid;
    perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
    insert into results values ('새로 올린 글이 목록 맨 위에 온다', (select id from get_feed() limit 1) = apid);
    reset role;
  end;
  begin set local role anon; perform * from get_public_profile(A); reset role; insert into results values ('글쓴이 프로필(공개 정보만) 조회 가능', (select count(*) from get_public_profile(A)) = 1 );
  exception when others then reset role; insert into results values ('글쓴이 프로필(공개 정보만) 조회 가능', false); end;

  -- ===== 015: 관리자 삭제 권한 =====
  declare dpid uuid; dcid uuid; ADM uuid := '44444444-4444-4444-4444-444444444444'; k int; begin
    perform set_config('request.jwt.claim.sub', B::text, true); set local role authenticated;
    dpid := create_post('business','삭제시험글','biz','BS',null,null,null,null,0);
    insert into comments(post_id, author_id, content) values (pid, B, '삭제시험댓글') returning id into dcid; reset role;
    -- 일반 회원(A)은 남의 글/댓글을 못 지움
    perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
    delete from comments where id = dcid; get diagnostics k = row_count; reset role;
    insert into results values ('일반 회원은 남의 댓글을 지울 수 없다', k = 0);
    perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
    delete from posts where id = dpid; get diagnostics k = row_count; reset role;
    insert into results values ('일반 회원은 남의 글을 지울 수 없다', k = 0);
    -- 관리자는 지울 수 있음
    perform set_config('request.jwt.claim.sub', ADM::text, true); set local role authenticated;
    delete from comments where id = dcid; get diagnostics k = row_count; reset role;
    insert into results values ('관리자는 남의 댓글을 지울 수 있다', k = 1);
    perform set_config('request.jwt.claim.sub', ADM::text, true); set local role authenticated;
    delete from posts where id = dpid; get diagnostics k = row_count; reset role;
    insert into results values ('관리자는 남의 글을 지울 수 있다', k = 1);
  end;

  -- ===== 016: 카테고리 6개 / 인기 검색어 / 홈 섹션 =====
  declare hs jsonb; begin
    insert into results values ('카테고리는 6개(동네가게·할인이벤트·모임·행사·서비스·취미·재능·기타)', (select count(*) from categories) = 6 and exists (select 1 from categories where id='hobby') and not exists (select 1 from categories where id='town'));
    perform set_config('request.jwt.claim.sub', '', true); set local role anon;
    perform log_search('붕어빵'); perform log_search('붕어빵'); perform log_search('<script>'); perform log_search('가');
    hs := get_home_sections(); reset role;
    insert into results values ('인기 검색어: 정상 검색어만 저장(특수문자·1글자 무시)', (select count(*) from search_terms) = 1 and hs->'searches' = '["붕어빵"]'::jsonb);
    insert into results values ('홈 섹션: 비회원도 불러오기 가능(핫한 글·TOP5)', jsonb_array_length(hs->'hot') > 0 and jsonb_array_length(hs->'top_views') > 0 and hs->'nearby' = 'null'::jsonb);
    begin set local role anon; perform count(*) from search_terms; reset role; insert into results values ('검색어 표는 직접 열람 불가', false);
    exception when others then reset role; insert into results values ('검색어 표는 직접 열람 불가', true); end;
    perform set_config('request.jwt.claim.sub', A::text, true); set local role authenticated;
    hs := get_home_sections(); reset role;
    insert into results values ('홈 섹션: 로그인하면 내 주변(지역) 정보 포함', hs->'nearby' ? 'count');
  end;

  -- ===== 017: 추천인 보상 시점 / 프로필완성 / 확장 구조 =====
  declare D uuid := '55555555-5555-5555-5555-555555555555'; E uuid := '66666666-6666-6666-6666-666666666666'; F uuid := '77777777-7777-7777-7777-777777777777';
          dcode text; d0 int; e0 int; begin
    insert into auth.users(id, raw_user_meta_data) values (D,'{"name":"디"}'),(E,'{"name":"이"}'),(F,'{"name":"에프"}');
    select referral_code into dcode from profiles where id=D;
    perform set_config('request.jwt.claim.sub', D::text, true); set local role authenticated;
    begin perform complete_onboarding('디','디님','personal','BS-01-01','{}',av,null); reset role;
      insert into results values ('020 관심분야 없이는 가입 불가', false);
    exception when others then reset role; insert into results values ('020 관심분야 없이는 가입 불가', sqlerrm like '%interests_required%'); end;
    perform set_config('request.jwt.claim.sub', D::text, true); set local role authenticated;
    perform complete_onboarding('디','디님','personal','BS-01-01',array['biz'],av,null); reset role;
    insert into results values ('020 관심분야 1개로 가입: +200P만 (프로필 보너스 즉시 지급 없음)', (select points from profiles where id=D)=200 and (select extra_bonus_at from profiles where id=D) is null);
    perform set_config('request.jwt.claim.sub', E::text, true); set local role authenticated;
    perform complete_onboarding('이','이님','personal','BS-01-01',array['biz'],av,dcode); reset role;
    insert into results values ('추천가입인은 가입 즉시 +500P (200+500)', (select points from profiles where id=E)=700);
    insert into results values ('피추천인이 추가정보 입력 전이면 추천인 보상 대기', (select points from profiles where id=D)=200);
    perform set_config('request.jwt.claim.sub', E::text, true); set local role authenticated;
    perform update_profile(null,null,null,'male',null,null); reset role;
    insert into results values ('020 성별만 입력하면 보너스 없음(성별·연령대·업종 모두 필요)', (select points from profiles where id=E)=700);
    perform set_config('request.jwt.claim.sub', E::text, true); set local role authenticated;
    perform update_profile(null,null,null,null,'20s','cafe'); reset role;
    insert into results values ('020 성별·연령대·업종 모두 입력 → +100P', (select points from profiles where id=E)=800);
    insert into results values ('피추천인 추가정보 입력 → 추천인 +1000P', (select points from profiles where id=D)=1200);
    perform set_config('request.jwt.claim.sub', E::text, true); set local role authenticated;
    perform update_profile(null,null,null,'female','30s','food'); reset role;
    insert into results values ('추가정보 보너스/추천인 보상은 1번만', (select points from profiles where id=E)=800 and (select points from profiles where id=D)=1200);
    -- 성별·연령대·업종은 비공개
    begin set local role authenticated; perform set_config('request.jwt.claim.sub', D::text, true);
      perform gender from profiles where id=E; reset role; insert into results values ('020 다른 회원의 성별·연령대·업종은 읽을 수 없다', false);
    exception when others then reset role; insert into results values ('020 다른 회원의 성별·연령대·업종은 읽을 수 없다', true); end;
    begin set local role authenticated; perform set_config('request.jwt.claim.sub', E::text, true);
      update profiles set gender='male' where id=E; reset role; insert into results values ('020 프로필 칸을 직접 고칠 수 없다(함수로만)', false);
    exception when others then reset role; insert into results values ('020 프로필 칸을 직접 고칠 수 없다(함수로만)', true); end;
    begin perform set_config('request.jwt.claim.sub', E::text, true); set local role authenticated;
      perform update_profile(null,null,null,'<b>x</b>',null,null); reset role; insert into results values ('020 이상한 값은 거부', false);
    exception when others then reset role; insert into results values ('020 이상한 값은 거부', sqlerrm like '%invalid_profile_extra%'); end;
    begin perform set_config('request.jwt.claim.sub', E::text, true); set local role authenticated;
      perform update_profile(null,null,'{}'); reset role; insert into results values ('020 관심분야를 0개로 줄일 수 없다', false);
    exception when others then reset role; insert into results values ('020 관심분야를 0개로 줄일 수 없다', sqlerrm like '%interests_required%'); end;
    -- 첫 광고로도 추천인 보상: F는 관심분야 없이 가입, 첫 광고 등록(300P 필요 → 지급)
    perform set_config('request.jwt.claim.sub', F::text, true); set local role authenticated;
    perform complete_onboarding('에프','에프님','personal','BS-01-01',array['biz'],av,dcode); reset role;
    update profiles set points = 1000 where id=F; update profiles set points = 100 where id=D;   -- 018: 추천인도 보유 한도(1500P) 안에서 받으므로 낮춰 둠
    d0 := (select points from profiles where id=D);
    perform set_config('request.jwt.claim.sub', F::text, true); set local role authenticated;
    perform create_post('personal','에프 첫 글','biz',null,'{}',null,null,null,0); reset role;
    insert into results values ('피추천인 첫 광고 → 추천인 +1000P', (select points from profiles where id=D)=d0+1000);
    insert into results values ('유료 부스트·충전 확장 구조(point_products) 준비, 기본 비활성', (select count(*) from point_products where active)=0 and (select count(*) from point_products)>=2);
    insert into results values ('끌어올리기 비용 설정(bump_cost) = 150 (018)', (select value from app_settings where key='bump_cost')='150');
  end;

  -- ===== 018: 탭·회원유형 삭제 / 끌어올리기 150P / 하트 알림 / 포인트 만료·한도 =====
  declare G uuid := '88888888-8888-8888-8888-888888888881'; H uuid := '88888888-8888-8888-8888-888888888882'; I uuid := '88888888-8888-8888-8888-888888888883';
          gpost uuid; st json; nn json; x int; ok boolean; begin
    insert into auth.users(id, raw_user_meta_data) values (G,'{"name":"지"}'),(H,'{"name":"에이치"}'),(I,'{"name":"아이"}');
    -- (1) 회원 유형·탭 없이 가입/글쓰기
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated;
    perform complete_onboarding('지','지님',null,'BS-01-01',array['biz'],av,null); reset role;
    insert into results values ('018 회원 유형 없이 가입 (+200P)', (select points from profiles where id=G)=200 and (select member_type from profiles where id=G) is null);
    update profiles set points = 300 where id=G;
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated;
    gpost := create_post(null,'탭 없는 글','biz',null,'{}',null,null,null,0); reset role;
    insert into results values ('018 탭 없이 글 등록 가능 (300P 차감)', (select points from profiles where id=G)=0 and exists(select 1 from posts where id=gpost));
    perform set_config('request.jwt.claim.sub', H::text, true); set local role authenticated;
    perform complete_onboarding('에이치','에이치님','personal','BS-01-01',array['biz'],av,null); reset role;
    perform set_config('request.jwt.claim.sub', I::text, true); set local role authenticated;
    perform complete_onboarding('아이','아이님','personal','BS-01-01',array['biz'],av,null); reset role;

    -- (2) 정책 숫자
    insert into results values ('018 정책값: 끌어올리기 150P / 랜덤 70P 1/100 / 한도 1500 / 소멸 14일',
      (select value from app_settings where key='bump_cost')='150' and (select value from app_settings where key='lucky_small_odds')='100'
      and (select value from app_settings where key='point_cap')='1500' and (select value from app_settings where key='point_expire_days')='14');

    -- (3) 끌어올리기 150P, 24시간 1회
    delete from point_ledger where user_id=G; update profiles set points = 1000 where id=G;
    update posts set created_at = now() - interval '2 days', bumped_at = null where id=gpost;
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated;
    perform bump_post(gpost); reset role;
    insert into results values ('018 끌어올리기 = -150P', (select points from profiles where id=G)=850);
    begin perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated;
      perform bump_post(gpost); reset role; insert into results values ('018 24시간 안 재끌어올리기 거부', false);
    exception when others then reset role; insert into results values ('018 24시간 안 재끌어올리기 거부', sqlerrm like '%bump_too_soon%'); end;
    update posts set bumped_at = now() - interval '2 days' where id=gpost; update profiles set points = 100 where id=G;
    begin perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated;
      perform bump_post(gpost); reset role; insert into results values ('018 포인트 부족하면 끌어올리기 거부', false);
    exception when others then reset role; insert into results values ('018 포인트 부족하면 끌어올리기 거부', sqlerrm like '%not_enough_points%'); end;

    -- (4) 하트 알림: 같은 글 하트는 한 줄로 묶음
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated;
    perform toggle_like(gpost); reset role;
    insert into results values ('018 내 글에 내가 누른 하트는 알림 없음', not exists(select 1 from notifications where user_id=G));
    perform set_config('request.jwt.claim.sub', H::text, true); set local role authenticated; perform toggle_like(gpost); reset role;
    perform set_config('request.jwt.claim.sub', I::text, true); set local role authenticated; perform toggle_like(gpost); reset role;
    perform set_config('request.jwt.claim.sub', H::text, true); set local role authenticated; perform toggle_like(gpost); perform toggle_like(gpost); reset role;   -- 껐다 켜기
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; nn := get_notifications(); reset role;
    insert into results values ('018 하트 2명(껐다 켜도 1번) → 알림 1줄에 2개로 묶임',
      (nn->>'unread')::int=1 and json_array_length(nn->'items')=1 and (nn->'items'->0->>'count')::int=2);
    perform set_config('request.jwt.claim.sub', H::text, true); set local role authenticated; nn := get_notifications(); reset role;
    insert into results values ('018 남의 알림은 볼 수 없다', (nn->>'unread')::int=0 and json_array_length(nn->'items')=0);
    begin set local role authenticated; perform set_config('request.jwt.claim.sub', G::text, true);
      perform count(*) from notifications; reset role; insert into results values ('018 알림 표는 직접 열람 불가(RLS)', false);
    exception when others then reset role; insert into results values ('018 알림 표는 직접 열람 불가(RLS)', true); end;
    begin set local role authenticated; perform set_config('request.jwt.claim.sub', H::text, true);
      update notifications set read_at = now(); reset role; insert into results values ('018 알림 직접 수정 불가', false);
    exception when others then reset role; insert into results values ('018 알림 직접 수정 불가', true); end;
    begin set local role anon; perform get_notifications(); reset role; insert into results values ('018 비회원은 알림 함수 호출 불가', false);
    exception when others then reset role; insert into results values ('018 비회원은 알림 함수 호출 불가', true); end;
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; perform mark_notifications_read(); nn := get_notifications(); reset role;
    insert into results values ('018 읽음 처리하면 안 읽은 알림 0', (nn->>'unread')::int=0);
    perform set_config('request.jwt.claim.sub', I::text, true); set local role authenticated; perform toggle_like(gpost); perform toggle_like(gpost); reset role;
    insert into results values ('018 이미 알린 사람의 하트는 다시 알리지 않음', (select count(*) from notifications where user_id=G and read_at is null)=0);

    -- (5) 포인트 만료: 14일 뒤 소멸
    delete from point_ledger where user_id=G; update profiles set points = 0 where id=G;
    perform _add_points(G, 100, 'lot_a'); perform _add_points(G, 200, 'lot_b');
    insert into results values ('018 적립은 14일 뒤 소멸로 기록', (select count(*) from point_ledger where user_id=G and remaining>0 and expires_at > now() + interval '13 days' and expires_at < now() + interval '15 days')=2);
    update point_ledger set expires_at = now() - interval '1 second' where user_id=G and reason='lot_a';
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; perform get_my_profile(); reset role;
    insert into results values ('018 만료된 100P 소멸 (300→200) + 내역 기록', (select points from profiles where id=G)=200 and exists(select 1 from point_ledger where user_id=G and reason='point_expired' and delta=-100));
    update point_ledger set expires_at = now() + interval '1 day' where user_id=G and reason='lot_b';
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; st := get_point_status(); reset role;
    insert into results values ('018 만료 임박 안내(3일 안 200P)', (st->>'expiring')::int=200 and (st->>'cap')::int=1500 and not (st->>'at_cap')::boolean);

    -- (6) 임박한 포인트부터 먼저 사용
    delete from point_ledger where user_id=G; update profiles set points = 0 where id=G;
    perform _add_points(G, 100, 'lot_x'); perform _add_points(G, 100, 'lot_y'); perform _add_points(G, 100, 'lot_z');
    update point_ledger set expires_at = now() + interval '2 days' where user_id=G and reason='lot_x';
    update point_ledger set expires_at = now() + interval '10 days' where user_id=G and reason='lot_y';
    update point_ledger set expires_at = now() + interval '1 day' where user_id=G and reason='lot_z';
    perform _add_points(G, -150, 'spend_test');
    insert into results values ('018 임박 포인트부터 차감 (z 100 → x 50 → y 그대로)',
      (select remaining from point_ledger where user_id=G and reason='lot_z')=0 and (select remaining from point_ledger where user_id=G and reason='lot_x')=50
      and (select remaining from point_ledger where user_id=G and reason='lot_y')=100 and (select points from profiles where id=G)=150);

    -- (7) 최대 보유 1,500P
    delete from point_ledger where user_id=G; update profiles set points = 1450 where id=G;
    perform _add_points(G, 100, 'cap_a');
    insert into results values ('018 한도 1,500P: 넘치는 만큼은 받지 않음 (1450+100 → 1500)', (select points from profiles where id=G)=1500 and (select delta from point_ledger where user_id=G and reason='cap_a')=50);
    perform _add_points(G, 10, 'cap_b');
    insert into results values ('018 한도에 도달하면 더 받지 않음', (select points from profiles where id=G)=1500 and not exists(select 1 from point_ledger where user_id=G and reason='cap_b'));
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; st := get_point_status(); reset role;
    insert into results values ('018 한도 도달 상태를 화면에 알려 줌(at_cap)', (st->>'at_cap')::boolean);
    update profiles set last_login_bonus = kst_today() - 1, login_streak = 0 where id=G;
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; st := claim_login_bonus(); reset role;
    insert into results values ('018 한도 도달 시 출석체크는 완료 처리 + 0P + capped 안내', (st->>'claimed')::boolean and (st->>'total')::int=0 and (st->>'capped')::boolean and (select points from profiles where id=G)=1500);
    update posts set author_id = I where id = gpost;     -- 다른 사람 글로 열람 보상 시험
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; perform view_post(gpost); reset role;
    update post_views set seen_at = now() - interval '10 seconds' where user_id=G and post_id=gpost;
    begin perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated;
      perform claim_view_reward(gpost); reset role; insert into results values ('018 한도 도달 시 열람 포인트 거부', false);
    exception when others then reset role; insert into results values ('018 한도 도달 시 열람 포인트 거부(point_cap)', sqlerrm like '%point_cap%'); end;
    update profiles set points = 1498 where id=G;
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; x := claim_view_reward(gpost); reset role;
    insert into results values ('018 한도 직전엔 남은 만큼만(+2P)', x=2 and (select points from profiles where id=G)=1500);
    -- 출석 랜덤: 확률 100%로 바꾸면 기본 + 랜덤이 둘 다 지급됨 (한도 아래일 때)
    update profiles set points = 100, last_login_bonus = kst_today() - 1, login_streak = 0 where id=G;
    update app_settings set value='1' where key='lucky_small_odds';
    perform set_config('request.jwt.claim.sub', G::text, true); set local role authenticated; st := claim_login_bonus(); reset role;
    update app_settings set value='100' where key='lucky_small_odds';
    insert into results values ('022 출석 랜덤 70P는 더해지는 게 아니라 하루 합계', (st->>'total')::int=70 and (st->>'lucky')::int=20 and (select points from profiles where id=G)=170);
    insert into results values ('018 기존 회원 포인트 이월 처리(1회) 기록', (select value from app_settings where key='lots_migrated')='1');
    insert into results values ('018 새 함수 권한: 내부 함수는 일반 회원이 못 부름', not has_function_privilege('authenticated','public._add_points(uuid,int,text,uuid,jsonb,boolean)','execute') and not has_function_privilege('authenticated','public._expire_points(uuid)','execute'));
  end;

  -- ===== 019: 회원 탈퇴(DB 직접) =====
  declare W uuid := '99999999-9999-9999-9999-999999999991'; V uuid := '99999999-9999-9999-9999-999999999992'; wpost uuid; begin
    insert into auth.users(id, raw_user_meta_data) values (W,'{"name":"떠날사람"}'),(V,'{"name":"남는사람"}');
    perform set_config('request.jwt.claim.sub', W::text, true); set local role authenticated;
    perform complete_onboarding('떠','떠날이','personal','BS-01-01',array['biz'],av,null); reset role;
    perform set_config('request.jwt.claim.sub', V::text, true); set local role authenticated;
    perform complete_onboarding('남','남는이','personal','BS-01-01',array['biz'],av,null); reset role;
    update profiles set points = 300 where id=W;
    perform set_config('request.jwt.claim.sub', W::text, true); set local role authenticated;
    wpost := create_post(null,'탈퇴 전 글','biz',null,'{}',null,null,null,0); reset role;
    perform set_config('request.jwt.claim.sub', V::text, true); set local role authenticated; perform toggle_like(wpost); reset role;
    begin set local role anon; perform delete_my_account(); reset role; insert into results values ('019 비회원은 탈퇴 함수 호출 불가', false);
    exception when others then reset role; insert into results values ('019 비회원은 탈퇴 함수 호출 불가', true); end;
    perform set_config('request.jwt.claim.sub', W::text, true); set local role authenticated; perform delete_my_account(); reset role;
    insert into results values ('019 탈퇴: 내 계정·프로필·글·알림이 모두 삭제', not exists(select 1 from auth.users where id=W) and not exists(select 1 from profiles where id=W)
      and not exists(select 1 from posts where id=wpost) and not exists(select 1 from notifications where post_id=wpost));
    insert into results values ('019 탈퇴해도 다른 회원 계정은 그대로', exists(select 1 from auth.users where id=V) and exists(select 1 from profiles where id=V));
  end;

  -- ===== 021: 닉네임 중복 확인 =====
  declare N1 uuid := '99999999-9999-9999-9999-999999999993'; N2 uuid := '99999999-9999-9999-9999-999999999994'; begin
    insert into auth.users(id, raw_user_meta_data) values (N1,'{"name":"엔원"}'),(N2,'{"name":"엔투"}');
    perform set_config('request.jwt.claim.sub', N1::text, true); set local role authenticated;
    perform complete_onboarding('엔원','중복닉','personal','BS-01-01',array['biz'],av,null); reset role;
    perform set_config('request.jwt.claim.sub', N2::text, true); set local role authenticated;
    insert into results values ('021 쓰고 있는 닉네임은 사용 불가 (대소문자 무시)', not is_nickname_available('중복닉'));
    insert into results values ('021 안 쓰는 닉네임은 사용 가능', is_nickname_available('새닉네임'));
    insert into results values ('021 형식이 틀린 닉네임은 사용 불가', not is_nickname_available('a'));
    reset role;
    perform set_config('request.jwt.claim.sub', N1::text, true); set local role authenticated;
    insert into results values ('021 내 닉네임은 사용 가능으로 처리', is_nickname_available('중복닉'));
    reset role;
    begin set local role anon; perform is_nickname_available('가나다'); reset role; insert into results values ('021 비회원은 호출 불가', false);
    exception when others then reset role; insert into results values ('021 비회원은 호출 불가', true); end;
  end;

  -- 신고 3건 → 자동 숨김
  insert into auth.users(id) select gen_random_uuid() from generate_series(1,3);
  insert into reports(reporter_id, post_id, reason) select id, pid, 'spam' from profiles where id not in (A,B);
  insert into results values ('서로 다른 3명이 신고하면 글이 자동 숨김', (select status from posts where id=pid)='hidden');
end $$;

select case when ok then 'PASS' else '** FAIL **' end as 결과, name from results order by ok, name;
select count(*) filter (where ok) || ' / ' || count(*) || ' 통과' as 요약 from results;
