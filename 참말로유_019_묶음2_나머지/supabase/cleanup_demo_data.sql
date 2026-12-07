-- ============================================================
-- cleanup_demo_data.sql : 시험/예시로 쌓인 데이터를 깨끗이 지우기  (⚠ 딱 1번만, 출시 전에 실행)
--
-- 지우는 것 : 모든 글, 댓글, 좋아요, 열람 기록, 신고, 차단, 친구추천 기록, 포인트 내역
-- 남기는 것 : 회원 계정(로그인/가입 정보), 지역/관심분야/아바타 목록, 설정값
-- 포인트    : 가입을 끝낸 회원은 모두 100P 로 맞추고, 연속 로그인 기록도 처음부터 다시 시작해요.
--
-- ※ 이 파일은 all_in_one.sql 에 들어 있지 않아요. (실수로 다시 실행해서 글이 지워지는 일을 막으려고)
-- ※ 사진 파일은 SQL 로는 못 지워요 → Supabase 왼쪽 메뉴 Storage → post-images → 폴더 선택 → 삭제
-- ============================================================
begin;

delete from public.reports;
delete from public.blocks;
delete from public.comments;
delete from public.likes;
delete from public.post_views;
delete from public.posts;
delete from public.point_ledger;
delete from public.referrals;

update public.profiles
   set points = case when onboarded then 100 else 0 end,
       login_streak = 0,
       last_login_bonus = null,
       referred_by = null;

insert into public.point_ledger (user_id, delta, reason)
select id, 100, 'signup_bonus' from public.profiles where onboarded;

commit;

-- (선택) 시험용으로 만든 로그인 계정까지 전부 지우고 싶다면, 아래 줄 앞의 -- 를 지우고 "내 계정만 남기도록" 이메일을 바꿔서 실행하세요.
-- delete from auth.users where email is distinct from '내이메일@gmail.com';
