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

export const TABS = [
  { id: 'personal', label: '개인' },
  { id: 'business', label: '소상공인' },
  { id: 'company', label: '기업' },
  { id: 'news', label: '소식' },
];
export const MEMBER_TYPES = [
  { id: 'personal', label: '개인', desc: '동네 이웃에게 알리고 싶어요' },
  { id: 'business', label: '소상공인', desc: '우리 가게를 홍보할래요' },
  { id: 'company', label: '기업', desc: '회사/브랜드를 알릴래요' },
];
export const tabLabel = (id) => TABS.find((t) => t.id === id)?.label || '';
export const categoryById = (id) => state.categories.find((c) => c.id === id);
