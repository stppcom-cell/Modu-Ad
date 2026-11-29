// 화면 시험용 가짜 Supabase (실제 서버 없이 화면 모양만 확인). 실제 앱에는 포함되지 않아요.
(() => {
  const uid = '11111111-1111-1111-1111-111111111111';
  const av = { face: 0, skin: 1, hair: 2, hairColor: 1, brow: 0, eye: 1, mouth: 1, blush: 1, top: 1, topColor: 2, cap: false, glasses: false, bag: false };
  const mk = (i, t, body, cat, rr, photos, lvl) => ({
    id: `00000000-0000-0000-0000-00000000000${i}`, author_id: i % 2 ? uid : '22222222-2222-2222-2222-222222222222',
    nickname: ['카페좋아', '헬스라이프', '우리동네빵집', '모두의광고러'][i % 4], avatar: av, tab: 'personal', category: cat,
    region_code: 'KR-11-680', region_name: '서울 강남구', preview: `${t}\n${body}`, content: `${t}\n${body}`,
    image_paths: Array.from({ length: photos }, (_, k) => `u/${i}_${k}.jpg`), place_name: '강남역 근처', reward_level: lvl,
    lat: 37.5, lng: 127.0, view_count: 10 * i, like_count: 12 * i, comment_count: i, created_at: new Date(Date.now() - i * 3600e3).toISOString(),
    region_rank: 0, liked: false, is_mine: i % 2 === 1, status: 'active',
  });
  const posts = [
    mk(1, '감성 카페 디저트 할인 이벤트!', '지금 바로 방문하시면 특별한 디저트를 만나보실 수 있어요!', 'food', 1, 3, 3),
    mk(2, '함께하는 PT 회원 모집합니다!', '1:1 맞춤 PT, 첫 달 무료 체험', 'health', 1, 1, 0),
    mk(3, '원룸 단기 임대합니다', '역세권 신축, 즉시 입주 가능', 'realty', 1, 2, 1),
    mk(4, '동네 빵집 신메뉴 출시', '갓 구운 소금빵이 나왔어요', 'food', 1, 0, 0),
  ];
  const profile = { id: uid, name: '홍길동', nickname: '모두의광고러', member_type: 'personal', region_code: 'KR-11-680', interests: ['food'], avatar: av, points: 1240, onboarded: true, login_streak: 3, last_login_date: '2000-01-01', referral_code: 'abc123', created_at: new Date().toISOString() };
  const cats = [['food', '맛집'], ['town', '우리동네'], ['event', '이벤트'], ['flea', '벼룩시장'], ['job', '구인구직'], ['realty', '부동산'], ['health', '운동/건강'], ['etc', '기타']].map(([id, name], i) => ({ id, name, color: '#1f5eff', sort: i }));
  const handlers = {
    get_my_profile: () => [profile], get_feed: () => posts, get_post: (a) => [posts.find((p) => p.id === a.p_id) || posts[0]],
    get_comments: () => [], get_post_quota: () => ({ cost: 100, points: 1240, can_post: true }), claim_login_bonus: () => ({ claimed: false }),
    view_post: () => 0,
  };
  const tables = { categories: cats, app_settings: [{ key: 'post_cost', value: 100 }, { key: 'view_reward_unit', value: 10 }, { key: 'avatar_change_cost', value: 150 }], profiles: [profile], posts, point_ledger: [] };
  const q = (rows) => { const o = { select: () => o, order: () => o, eq: () => o, limit: () => o, in: () => o, then: (res) => res({ data: rows, error: null }) }; return o; };
  window.supabase = { createClient: () => ({
    auth: { getSession: async () => ({ data: { session: { user: { id: uid } } } }), onAuthStateChange: () => ({ data: { subscription: { unsubscribe() {} } } }), signInWithOAuth: async () => ({}), signOut: async () => ({}) },
    rpc: async (n, a) => ({ data: (handlers[n] || (() => null))(a || {}), error: null }),
    from: (t) => q(tables[t] || []),
    storage: { from: () => ({ upload: async () => ({}), remove: async () => ({}) }) },
  }) };
})();
