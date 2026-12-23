// 서버(DB) 기능 호출 모음. 화면 파일에서 직접 DB를 만지지 않고 여기를 통해서만 해요.
// 수정은 "바뀐 칸만" 보내요 (예: 글 수정 = 내용만, 닉네임 변경 = 닉네임만). 전체를 다시 저장하지 않아요.
import { sb } from '../lib/supabase.js';
import { state } from '../state.js';

async function rpc(name, args) {
  const { data, error } = await sb().rpc(name, args);
  if (error) throw error;
  return data;
}

// ----- 기본 데이터 (앱 시작 때 1번, 작아서 부담 없음) -----
export async function loadBasics() {
  const [cat, set] = await Promise.all([
    sb().from('categories').select('id,name,color').order('sort'),
    sb().from('app_settings').select('key,value'),
  ]);
  if (cat.error) throw cat.error;
  state.categories = cat.data || [];
  state.settings = Object.fromEntries((set.data || []).map((r) => [r.key, Number(r.value)]));
}

// ----- 피드 -----
export const getFeed = async (p) => withLiked(await rpc('get_feed', {
  p_tab: null, p_category: p.category ?? null, p_region: p.region ?? null, p_query: p.query ?? null,
  p_cursor_rank: p.cursorRank ?? null, p_cursor_at: p.cursorAt ?? null, p_limit: 20,
}));

// 목록의 글 중 "내가 하트를 누른 글"을 표시해요 (목록 1번당 조회 1번, 서버 규칙상 내 기록만 읽혀요)
async function withLiked(rows) {
  try {
    const uid = (await sb().auth.getSession()).data.session?.user?.id;
    if (!uid || !rows?.length) return rows;
    const { data } = await sb().from('likes').select('post_id').eq('user_id', uid).in('post_id', rows.map((r) => r.id));
    const mine = new Set((data || []).map((l) => l.post_id));
    rows.forEach((r) => { r.liked = mine.has(r.id); });
  } catch { /* 하트 표시를 못 가져와도 목록은 보여 줘요 */ }
  return rows;
}

export async function getPost(id) {
  const rows = await rpc('get_post', { p_id: id });
  return rows?.[0] || null;
}
export const getPublicProfile = async (id) => (await rpc('get_public_profile', { p_user: id }))?.[0] || null;
export const getComments = (postId) => rpc('get_comments', { p_post_id: postId });

// ----- 글 -----
export const getQuota = () => rpc('get_post_quota');
export const createPost = (p) => rpc('create_post', {
  p_tab: null,   // 탭(개인/소상공인/기업/소식) 개념 삭제 → 항상 null
  p_content: p.content, p_category: p.category ?? null, p_region_code: p.region ?? null,
  p_image_paths: p.imagePaths || [], p_place_name: p.placeName ?? null, p_lat: p.lat ?? null, p_lng: p.lng ?? null, p_contact: p.contact ?? null,
  p_reward_level: 0,   // 별 제도 폐지(서버는 값을 무시하고 0 저장)
});

// 글 수정: 내용 칸만 보냄 (RLS: 내 글만 수정 가능)
export async function updatePostContent(id, content) {
  const { error } = await sb().from('posts').update({ content }).eq('id', id);
  if (error) throw error;
}
// 글 수정: 바뀐 칸(내용·위치)만 보냄
export async function updatePost(id, fields) {
  const { error } = await sb().from('posts').update(fields).eq('id', id);
  if (error) throw error;
}
export const setPostRegion = (id, region) => rpc('set_post_region', { p_post_id: id, p_region: region });   // 'ALL' = 전국 (내 글만, 서버가 확인)
export const setPostImages = (id, paths) => rpc('set_post_images', { p_post_id: id, p_paths: paths });
export const reorderImages = (id, paths) => rpc('reorder_post_images', { p_post_id: id, p_paths: paths });
export const bumpPost = (id) => rpc('bump_post', { p_post_id: id });
export async function deletePost(id) {
  const { error } = await sb().from('posts').delete().eq('id', id);
  if (error) throw error;
}
/** 내가 올린 광고 개수 (숫자만 가져와서 가벼워요) */
export async function myPostCount() {
  const { count, error } = await sb().from('posts').select('id', { count: 'exact', head: true }).eq('author_id', state.profile.id);
  if (error) throw error;
  return count || 0;
}
export async function listMyPosts() {
  const { data, error } = await sb().from('posts')
    .select('id,content,status,image_paths,like_count,comment_count,view_count,created_at')
    .eq('author_id', state.profile.id).order('created_at', { ascending: false }).limit(50);
  if (error) throw error;
  return data;
}

// ----- 반응 -----
export const toggleLike = (postId) => rpc('toggle_like', { p_post_id: postId });
export const viewPost = (postId) => rpc('view_post', { p_post_id: postId });
export const notifyShare = (postId) => rpc('notify_share', { p_post_id: postId });   // 내 글을 공유했다고 글쓴이에게 알림(1사람 1글 1번)
export const claimViewReward = (postId) => rpc('claim_view_reward', { p_post_id: postId });
export const getViewRewardStatus = (postId) => rpc('get_view_reward_status', { p_post_id: postId });

export async function addComment(postId, content, parentId) {
  const { error } = await sb().from('comments').insert({ post_id: postId, author_id: state.profile.id, content, ...(parentId ? { parent_id: parentId } : {}) });
  if (error) throw error;
}
export const toggleCommentLike = (id) => rpc('toggle_comment_like', { p_comment_id: id });
export async function deleteComment(id) {
  const { error } = await sb().from('comments').delete().eq('id', id);
  if (error) throw error;
}
export async function reportPost(postId, reason, detail) {
  const { error } = await sb().from('reports').insert({ reporter_id: state.profile.id, post_id: postId, reason, detail: detail || null });
  if (error && !String(error.message).includes('duplicate')) throw error;
}
export async function blockUser(userId) {
  const { error } = await sb().from('blocks').insert({ blocker_id: state.profile.id, blocked_id: userId });
  if (error && !String(error.message).includes('duplicate')) throw error;
}

// ----- 포인트 / 프로필 / 아바타 -----
export const claimLoginBonus = () => rpc('claim_login_bonus');
export const completeOnboarding = (p) => rpc('complete_onboarding', {
  p_name: p.name, p_nickname: p.nickname, p_member_type: null, p_region_code: p.region,
  p_interests: p.interests, p_avatar: p.avatar, p_referral_code: p.referral || null,
});
export const updateProfile = (p) => rpc('update_profile', {
  p_nickname: p.nickname ?? null, p_region_code: p.region ?? null, p_interests: p.interests ?? null,
  p_gender: p.gender ?? null, p_age_group: p.ageGroup ?? null, p_industry: p.industry ?? null,
  p_name: p.name ?? null,   // 이름(실명): 비공개
  p_notify_comment: p.notifyComment ?? null, p_notify_share: p.notifyShare ?? null, p_notify_like: p.notifyLike ?? null,   // 알림 설정
});
export const isNicknameAvailable = (nick) => rpc('is_nickname_available', { p_nickname: nick });   // true/false 만 돌려줘요
export const getPointStatus = () => rpc('get_point_status');   // 한도·곧 사라질 포인트(서버에서 만료 정리도 해 줘요)
export const getNextGift = () => rpc('get_next_gift');   // 친구 추천 안내 팝업에 보여 줄 "받을 아이템" id
export const ackGifts = () => rpc('ack_gifts');   // 선물 팝업을 보여 준 뒤 "알림 완료" 처리
export const getNotifications = () => rpc('get_notifications');
export const markNotificationsRead = () => rpc('mark_notifications_read');

export async function listLedger() {
  const { data, error } = await sb().from('point_ledger').select('delta,reason,created_at').order('created_at', { ascending: false }).limit(30);
  if (error) throw error;
  return data;
}
export async function referralCount() {
  const { count, error } = await sb().from('referrals').select('referred_id', { count: 'exact', head: true }).eq('referrer_id', state.profile.id);
  if (error) throw error;
  return count || 0;
}

// ----- 관리자 -----
export const adminStats = () => rpc('admin_stats');
export const adminReports = () => rpc('admin_list_reports', { p_limit: 50 });
export const adminSetStatus = (id, status) => rpc('admin_set_post_status', { p_post_id: id, p_status: status });
export const adminMembers = (q, sort, offset) => rpc('admin_list_members', { p_query: q || null, p_sort: sort || 'seen', p_limit: 30, p_offset: offset || 0 });   // 관리자 회원관리 목록(서버가 관리자인지 확인)
export const adminComments = (q, offset) => rpc('admin_list_comments', { p_query: q || null, p_limit: 30, p_offset: offset || 0 });   // 관리자: 모든 글의 모든 댓글(서버가 관리자인지 확인)
export const adminUsers = (q) => rpc('admin_list_users', { p_query: q || null, p_limit: 30 });
export const adminGrant = (userId, delta, memo) => rpc('admin_grant_points', { p_user: userId, p_delta: delta, p_memo: memo || null });
export const adminHandled = (id) => rpc('admin_mark_report_handled', { p_report_id: id });
export const adminDeleteSearchTerm = (term) => rpc('admin_delete_search_term', { p_term: term });   // 인기 검색어 삭제(서버가 관리자인지 확인)

// ----- 홈 화면 섹션 (1번 호출로 전부) / 인기 검색어 기록 -----
export const getHomeSections = () => rpc('get_home_sections');
export const logSearch = (term) => rpc('log_search', { p_term: term });
