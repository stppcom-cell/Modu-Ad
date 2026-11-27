// 서버 에러 코드를 사용자에게 친절한 한국어로 바꿔 줘요. (내부 에러 내용을 화면에 그대로 보여주지 않아요)
const MESSAGES = {
  not_authenticated: '로그인이 필요해요.',
  not_onboarded: '가입 정보를 먼저 완성해 주세요.',
  already_onboarded: '이미 가입이 완료되어 있어요.',
  invalid_name: '이름은 1~30자로 입력해 주세요.',
  invalid_nickname: '닉네임은 2~12자의 한글·영문·숫자·_ 만 쓸 수 있어요.',
  nickname_taken: '이미 사용 중인 닉네임이에요.',
  invalid_member_type: '회원 유형을 선택해 주세요.',
  invalid_region: '지역을 선택해 주세요.',
  invalid_interests: '관심분야는 최대 8개까지 고를 수 있어요.',
  invalid_avatar: '아바타 정보가 올바르지 않아요.',
  premium_item_locked: '아직 갖고 있지 않은 유료 아이템이 포함되어 있어요.',
  not_enough_points: '포인트가 부족해요.',
  invalid_tab: '글을 올릴 탭을 선택해 주세요.',
  invalid_content: '내용을 1~2000자로 입력해 주세요.',
  invalid_category: '카테고리를 다시 선택해 주세요.',
  too_many_images: '사진은 최대 5장까지 올릴 수 있어요.',
  invalid_image_path: '사진 업로드에 문제가 있어요. 다시 시도해 주세요.',
  invalid_location: '위치 정보가 올바르지 않아요.',
  invalid_reward_level: '열람 보상 단계는 0~5 사이로 정해 주세요.',
  daily_post_limit: '하루에 올릴 수 있는 글(10개)을 모두 사용했어요.',
  post_not_found: '삭제되었거나 볼 수 없는 글이에요.',
  forbidden: '권한이 없어요.',
  image_too_big: '사진 용량이 너무 커요. 다른 사진을 선택해 주세요.',
  image_decode_failed: '이 사진 형식은 열 수 없어요. (JPG/PNG/WebP 권장)',
  not_image: '사진 파일만 올릴 수 있어요.',
};

export function friendlyError(e) {
  const msg = (e && (e.message || e.error_description || e.msg)) || String(e || '');
  for (const key of Object.keys(MESSAGES)) if (msg.includes(key)) return MESSAGES[key];
  if (/Failed to fetch|NetworkError|load failed/i.test(msg)) return '인터넷 연결을 확인해 주세요.';
  if (/row-level security|permission denied/i.test(msg)) return '권한이 없어요.';
  return '문제가 생겼어요. 잠시 후 다시 시도해 주세요.';
}
