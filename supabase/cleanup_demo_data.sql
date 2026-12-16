-- ============================================================
-- cleanup_demo_data.sql (v2, 2026-12) : 개발 중 쌓인 시험/예시 데이터를 깨끗이 지우기
-- ⚠ 출시 전에 딱 1번만 실행하세요. (정식 출시 뒤에 실행하면 실제 사용자의 글이 모두 지워져요!)
--
-- 지우는 것 : 모든 글, 댓글, 좋아요, 열람 기록, 신고, 차단, 알림, 인기검색어, 친구추천 기록, 포인트 내역
-- 남기는 것 : 회원 계정(로그인/가입 정보·프로필), 지역/관심분야/아바타 목록, 설정값, 관리자 권한
-- 포인트    : 가입을 끝낸 회원(관리자 제외)의 포인트를 지우고, 현재 정책의 가입 보너스(설정값 signup_bonus, 기본 200P)를 다시 줘요.
--             연속 출석·프로필 추가정보 보너스·광고 등록 시각도 처음 상태로 돌려요.
--
-- ※ 이 파일은 all_in_one.sql 에 들어 있지 않아요. (실수로 다시 실행해서 글이 지워지는 일을 막으려고)
-- ※ 사진 파일은 SQL 로는 못 지워요 → Supabase 왼쪽 메뉴 Storage → post-images → 폴더 선택 → 삭제
-- ============================================================
begin;

delete from public.reports;
delete from public.blocks;
delete from public.comments;
delete from public.like_notified;
delete from public.likes;
delete from public.notifications;
delete from public.post_views;
delete from public.search_terms;
delete from public.posts;
delete from public.point_ledger;
delete from public.referrals;

update public.profiles
   set points = 0,
       login_streak = 0,
       last_login_bonus = null,
       last_free_post_at = null,
       profile_bonus_at = null,
       extra_bonus_at = null,
       referred_by = null;

-- 가입을 끝낸 회원(관리자 제외)에게 현재 정책의 가입 보너스를 다시 지급
select public._add_points(id, public.setting_int('signup_bonus', 200), 'signup_bonus')
  from public.profiles
 where onboarded and not is_admin;

commit;

-- (선택) 시험용으로 만든 로그인 계정까지 전부 지우고 싶다면, 아래 줄 앞의 -- 를 지우고 "내 계정만 남기도록" 이메일을 바꿔서 실행하세요.
-- delete from auth.users where email is distinct from '내이메일@gmail.com';
