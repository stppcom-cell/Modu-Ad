// 앱 전체가 함께 쓰는 "현재 상태" 보관함
export const state = {
  config: null,
  session: null,      // 로그인 정보
  profile: null,      // 내 프로필(포인트 포함)
  categories: [],     // 관심분야 목록
  settings: {},       // 포인트 설정값 (서버 app_settings)
  homeCache: null,    // 홈 피드 임시 저장 (뒤로가기 때 다시 안 불러오게 → 데이터 절약)
};

export const bus = new EventTarget();
export const emit = (name, detail) => bus.dispatchEvent(new CustomEvent(name, { detail }));
export const on = (name, fn) => {
  const h = (e) => fn(e.detail);
  bus.addEventListener(name, h);
  return () => bus.removeEventListener(name, h);
};

export const categoryById = (id) => state.categories.find((c) => c.id === id);
