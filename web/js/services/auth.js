// 로그인/로그아웃/내 정보. (구글 로그인은 Supabase 가 처리하고, 비밀번호는 우리 서버에 저장되지 않아요)
import { sb } from '../lib/supabase.js';
import { state, emit } from '../state.js';

const isNative = () => !!(window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform());

function redirectUrl() {
  if (isNative()) return `${state.config.ANDROID_SCHEME}://login-callback`;
  return state.config.APP_URL || `${location.origin}${location.pathname}`;
}

// 로그인 방식 목록: 새 방식(예: 네이버)을 추가하고 싶으면 여기에 한 줄만 더하면 돼요 (Supabase 에서도 해당 방식을 켜야 해요)
const PROVIDERS = {
  google: { queryParams: { prompt: 'select_account' } },
  // 카카오: 이메일은 "비즈 앱"만 받을 수 있어서, 누구나 되는 닉네임 항목만 요청해요
  kakao: { scopes: 'profile_nickname' },
};

export async function signInWith(provider) {
  if (!PROVIDERS[provider]) throw new Error('unknown_provider');
  const { data, error } = await sb().auth.signInWithOAuth({
    provider,
    options: { redirectTo: redirectUrl(), skipBrowserRedirect: isNative(), ...PROVIDERS[provider] },
  });
  if (error) throw error;
  if (isNative() && data?.url) {
    // 안드로이드: 앱 안의 브라우저 창으로 로그인 → 끝나면 앱으로 돌아옴(딥링크)
    await window.Capacitor.Plugins.Browser.open({ url: data.url });
  }
}
export const signInWithGoogle = () => signInWith('google');
export const signInWithKakao = () => signInWith('kakao');

/** 안드로이드에서 로그인 후 앱으로 돌아올 때 처리 */
export function setupNativeDeepLinks() {
  if (!isNative()) return;
  const App = window.Capacitor.Plugins.App;
  App?.addListener('appUrlOpen', async ({ url }) => {
    if (!url || !url.startsWith(`${state.config.ANDROID_SCHEME}://`)) return;
    try {
      await window.Capacitor.Plugins.Browser?.close();
    } catch { /* 이미 닫힘 */ }
    const u = new URL(url.replace('#', '?'));
    const code = u.searchParams.get('code');
    if (code) await sb().auth.exchangeCodeForSession(code);
  });
  App?.addListener('backButton', ({ canGoBack }) => {
    if (canGoBack || location.hash.split('/')[1] !== 'home') history.back();
    else App.exitApp();
  });
}

export async function signOut() {
  await sb().auth.signOut({ scope: 'local' });   // 이 기기에서만 로그아웃 (폰 앱·다른 브라우저 로그인은 그대로)
  state.profile = null;
  state.homeCache = null;
}

export async function loadMyProfile() {
  const { data, error } = await sb().rpc('get_my_profile');
  if (error) throw error;
  state.profile = Array.isArray(data) ? data[0] || null : data;
  emit('profile', state.profile);
  return state.profile;
}

/** 서버가 알려 준 최신 포인트를 반영 */
export function setPoints(points) {
  if (state.profile && typeof points === 'number') {
    state.profile.points = points;
    emit('profile', state.profile);
  }
}

export async function refreshPoints() {
  await loadMyProfile();
  return state.profile?.points ?? 0;
}

/** 내 사진 파일 지우기 (내 폴더 삭제 권한이 있어요). 실패해도 탈퇴는 계속 진행 */
async function removeMyPhotos() {
  try {
    const { data } = await sb().from('posts').select('image_paths').eq('author_id', state.profile.id);
    const paths = (data || []).flatMap((r) => r.image_paths || []).flatMap((p) => [p, p.replace(/\.(webp|jpg)$/, '_t.$1')]);
    for (let i = 0; i < paths.length; i += 100) await sb().storage.from('post-images').remove(paths.slice(i, i + 100));
  } catch { /* 무시 */ }
}

/** 계정 삭제(회원 탈퇴): ① 서버 함수(delete-account)가 사진·DB·로그인 연동을 모두 지움
 *  ② 서버 함수가 없거나 실패하면 DB 함수(delete_my_account, 019)로 직접 탈퇴 */
export async function deleteMyAccount() {
  let done = false;
  try {
    const { data, error } = await sb().functions.invoke('delete-account', { body: { confirm: 'DELETE' } });
    done = !error && !!data?.ok;
  } catch { done = false; }
  if (!done) {
    await removeMyPhotos();
    const { error } = await sb().rpc('delete_my_account');
    if (error) throw error;
  }
  await sb().auth.signOut().catch(() => {});
  state.profile = null;
  state.homeCache = null;
}
