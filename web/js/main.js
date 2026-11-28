// 앱 시작점: 설정 읽기 → Supabase 연결 → 로그인 상태 확인 → 화면 열기
import { h, add, fill } from './lib/dom.js';
import { state } from './state.js';
import { initSupabase, sb } from './lib/supabase.js';
import { loadBasics, claimLoginBonus } from './services/api.js';
import { loadMyProfile, setupNativeDeepLinks } from './services/auth.js';
import { route, startRouter, render as rerender } from './router.js';
import { toast } from './lib/dom.js';
import { friendlyError } from './lib/errors.js';
import { signOut } from './services/auth.js';

const app = document.getElementById('app');
const splash = document.getElementById('splash');
const hideSplash = () => splash?.remove();

route('/login', () => import('./views/login.js'));
route('/onboarding', () => import('./views/onboarding.js'));
route('/home', () => import('./views/home.js'));
route('/post/:id', () => import('./views/post.js'));
route('/compose', () => import('./views/compose.js'));
route('/rewards', () => import('./views/rewards.js'));
route('/avatar', () => import('./views/avatar.js'));
route('/me', () => import('./views/me.js'));

function setupScreen(msg) {
  hideSplash();
  fill(app, h('main', { class: 'pad', style: { paddingTop: '60px' } },
    h('h2', null, '⚙️ 연결 설정이 필요해요'),
    h('p', { style: { margin: '12px 0' } }, msg),
    h('p', { class: 'muted small' }, '1) .env 파일에 Supabase 주소/키 입력 → 2) node scripts/build-config.mjs 실행 → 3) 새로고침. 자세한 방법은 docs/01_시작하기.md 를 보세요.')));
}

// 친구 추천 링크(?ref=코드)로 들어오면 가입 때 자동 입력되도록 기억
try {
  const ref = new URLSearchParams(location.search).get('ref');
  if (ref && /^[0-9a-f]{8}$/i.test(ref)) sessionStorage.setItem('ref', ref.toLowerCase());
} catch { /* 저장소 사용 불가 시 무시 */ }

// 서버 연결 문제 화면 (원인을 숨기지 않고 보여줘요)
function errorScreen(e) {
  hideSplash();
  app.replaceChildren(h('main', { class: 'pad', style: { paddingTop: '60px', textAlign: 'center' } },
    h('h2', null, '😢 정보를 불러오지 못했어요'),
    h('p', { style: { margin: '12px 0' } }, friendlyError(e)),
    h('div', { class: 'row gap', style: { justifyContent: 'center' } },
      h('button', { class: 'btn primary', onclick: () => location.reload() }, '다시 시도'),
      h('button', { class: 'btn ghost', onclick: async () => { await signOut().catch(() => {}); location.reload(); } }, '로그아웃'))));
}

async function guard(path) {
  if (!state.session) return path === '/login' ? null : '/login';
  if (!state.profile?.onboarded) return path === '/onboarding' ? null : '/onboarding';
  if (path === '/login' || path === '/onboarding') return '/home';
  return null;
}

let bonusTried = false;
async function afterLogin() {
  if (bonusTried || !state.profile?.onboarded) return;
  bonusTried = true;
  try {
    const got = await claimLoginBonus();
    if (got > 0) { await loadMyProfile(); toast(`오늘의 로그인 보너스 +${got}P 🎁`); }
  } catch { /* 보너스 실패는 조용히 무시 */ }
}

async function boot() {
  let CONFIG;
  try {
    ({ CONFIG } = await import('./config.js'));
  } catch {
    return setupScreen('web/js/config.js 파일이 없어요. 먼저 설정 파일을 만들어 주세요.');
  }
  if (!CONFIG?.SUPABASE_URL || CONFIG.SUPABASE_URL.includes('xxxx')) return setupScreen('Supabase 주소/키가 아직 입력되지 않았어요.');
  state.config = CONFIG;

  try {
    await initSupabase(CONFIG);
  } catch {
    return setupScreen('Supabase 라이브러리를 불러오지 못했어요. 인터넷 연결을 확인해 주세요.');
  }
  setupNativeDeepLinks();

  const { data } = await sb().auth.getSession();
  state.session = data.session;
  if (state.session) {
    // 내 정보는 꼭 필요하니 실패하면 오류 화면, 기본 목록(관심분야 등)은 실패해도 앱은 열고 각 화면에서 안내/재시도
    const basics = loadBasics().catch(() => {});
    try { await loadMyProfile(); } catch (e) { return errorScreen(e); }
    await basics;
  } else {
    await loadBasics().catch(() => {});
  }

  sb().auth.onAuthStateChange(async (event, session) => {
    const had = !!state.session;
    state.session = session;
    if (event === 'SIGNED_IN' && !had) {
      // 구글 로그인 직후: 내 정보와 기본 데이터를 불러오고 화면 새로고침
      // 내 정보는 꼭 필요하니 실패하면 오류 화면, 기본 목록(관심분야 등)은 실패해도 앱은 열고 각 화면에서 안내/재시도
    const basics = loadBasics().catch(() => {});
    try { await loadMyProfile(); } catch (e) { return errorScreen(e); }
    await basics;
      await rerender();
      afterLogin();
    } else if (event === 'SIGNED_OUT') {
      state.profile = null;
      bonusTried = false;
      await rerender();
    }
  });

  await startRouter(app, guard);
  hideSplash();
  afterLogin();
}

boot().catch(() => setupScreen('앱을 시작하지 못했어요. 새로고침 해 주세요.'));

if ('serviceWorker' in navigator && location.protocol.startsWith('http')) {
  // 앱 파일을 기기에 저장해서 재방문 시 데이터 사용량을 줄여요 (sw.js)
  navigator.serviceWorker.register('sw.js').catch(() => {});
}
