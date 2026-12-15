// 서버 에러 코드를 사용자에게 친절한 한국어로 바꿔 줘요. (내부 에러 내용을 화면에 그대로 보여주지 않아요)
const MESSAGES = {
  not_authenticated: '로그인이 필요해요.',
  not_onboarded: '가입 정보를 먼저 완성해 주세요.',
  already_onboarded: '이미 가입이 완료되어 있어요.',
  invalid_name: '이름은 1~30자로 입력해 주세요.',
  invalid_nickname: '닉네임은 2~12자의 한글·영문·숫자·_ 만 쓸 수 있어요.',
  nickname_taken: '이미 사용 중인 닉네임이에요.',
  invalid_region: '지역을 선택해 주세요.',
  invalid_tab: '서버(DB) 업데이트가 필요해요. Supabase 에서 018 SQL 을 먼저 실행해 주세요.',
  invalid_member_type: '서버(DB) 업데이트가 필요해요. Supabase 에서 018 SQL 을 먼저 실행해 주세요.',
  interests_required: '관심분야를 1개 이상 골라 주세요.',
  invalid_profile_extra: '성별·나이·업종 값이 올바르지 않아요.',
  invalid_interests: '관심분야는 최대 8개까지 고를 수 있어요.',
  invalid_avatar: '아바타 정보가 올바르지 않아요.',
  premium_item_locked: '아직 갖고 있지 않은 유료 아이템이 포함되어 있어요.',
  already_owned: '이미 가지고 있는 아이템이에요.',
  no_item: '없는 아이템이에요.',
  bad_price: '가격은 0~100000 사이로 입력해 주세요.',
  not_enough_points: '포인트가 부족해요. (광고 등록 300P · 끌어올리기 150P)',
  invalid_content: '내용을 1~2000자로 입력해 주세요.',
  invalid_category: '카테고리를 다시 선택해 주세요.',
  too_many_images: '사진은 최대 5장까지 올릴 수 있어요.',
  invalid_image_path: '사진 업로드에 문제가 있어요. 다시 시도해 주세요.',
  invalid_location: '위치 정보가 올바르지 않아요.',
  too_early: '글을 연 직후에는 잠시 기다려야 해요.',
  daily_cap: '오늘 받을 수 있는 열람 포인트를 모두 받았어요.',
  point_cap: '포인트가 가득 찼어요(최대 1,500P). 광고를 올려 포인트를 쓰면 다시 받을 수 있어요.',
  already_claimed: '이미 포인트를 받은 글이에요.',
  own_post: '내 글에서는 받을 수 없어요.',
  daily_post_limit: '하루에 올릴 수 있는 글(10개)을 모두 사용했어요.',
  post_not_found: '삭제되었거나 볼 수 없는 글이에요.',
  forbidden: '권한이 없어요.',
  bump_too_soon: '아직 끌어올릴 수 없어요. 마지막으로 올린 지 24시간이 지나야 해요.',
  invalid_image_order: '사진 순서를 바꾸지 못했어요. 다시 시도해 주세요.',
  invalid_amount: '포인트는 0이 아닌 숫자(최대 ±1,000,000)로 입력해 주세요.',
  user_not_found: '회원을 찾지 못했어요.',
  image_too_big: '사진 용량이 너무 커요. 다른 사진을 선택해 주세요.',
  image_decode_failed: '이 사진 형식은 열 수 없어요. (JPG/PNG/WebP 권장)',
  not_image: '사진 파일만 올릴 수 있어요.',
  no_profile: '회원 정보를 찾지 못했어요. 로그아웃 후 다시 로그인해 주세요.',
};

// 서버(DB) 설정이 아직 안 끝났을 때 나오는 오류들 (Supabase 에서 SQL 을 실행하지 않았거나 일부만 실행한 경우)
const SETUP_RE = /Could not find the function|PGRST20[2-9]|schema cache|relation .* does not exist|42P01|42883|does not exist/i;

export function friendlyError(e) {
  const msg = (e && (e.message || e.error_description || e.msg)) || String(e || '');
  const code = e && e.code ? String(e.code) : '';
  console.error('[앱 오류]', e);                       // 자세한 내용은 F12 → Console 에서 볼 수 있어요
  for (const key of Object.keys(MESSAGES)) if (msg.includes(key)) return MESSAGES[key];
  if (/Failed to fetch|NetworkError|load failed/i.test(msg)) return '인터넷 연결을 확인해 주세요.';
  if (SETUP_RE.test(msg) || SETUP_RE.test(code)) return '서버(DB)가 최신이 아니에요. Supabase SQL Editor 에서 018 → 019 → 020 SQL 파일을 번호 순서대로 실행했는지 확인해 주세요. (all_in_one.sql 은 새 DB 전용이라 다시 실행하면 안 돼요)';
  if (/row-level security|permission denied/i.test(msg)) return '권한이 없어요.';
  return `문제가 생겼어요. 잠시 후 다시 시도해 주세요.${code ? ` (오류코드 ${code})` : ''}`;
}
