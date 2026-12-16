// 아주 단순한 주소(#/home 등) 기반 화면 전환기
import { emit } from './state.js';
const routes = new Map();
let cleanup = null;
let root = null;
let guard = null;

export function route(pattern, loader) {
  // 예: '/post/:id'
  const keys = [];
  const re = new RegExp('^' + pattern.replace(/:([a-z]+)/g, (_, k) => (keys.push(k), '([^/]+)')) + '$');
  routes.set(pattern, { re, keys, loader });
}

export function startRouter(rootEl, guardFn) {
  root = rootEl;
  guard = guardFn;
  window.addEventListener('hashchange', render);
  return render();
}

export const go = (path, { replace = false } = {}) => {
  if (replace) location.replace(`#${path}`);
  else location.hash = path;
};
export const back = (fallback = '/home') => (history.length > 1 ? history.back() : go(fallback, { replace: true }));
export const currentPath = () => location.hash.replace(/^#/, '') || '/';

export async function render() {
  const raw = currentPath();
  const [path, qs] = raw.split('?');
  const redirect = guard ? await guard(path) : null;
  if (redirect && redirect !== path) return go(redirect, { replace: true });

  for (const { re, keys, loader } of routes.values()) {
    const m = path.match(re);
    if (!m) continue;
    const params = Object.fromEntries(keys.map((k, i) => [k, decodeURIComponent(m[i + 1])]));
    const query = Object.fromEntries(new URLSearchParams(qs || ''));
    cleanup?.();
    cleanup = null;
    root.replaceChildren();
    const mod = await loader();
    const out = await mod.render({ params, query });
    if (out?.el) root.append(out.el);
    cleanup = out?.cleanup || null;
    window.scrollTo(0, out?.scroll || 0);
    emit('route');   // 위쪽 메뉴(PC) 등이 화면이 바뀐 걸 알 수 있게
    return null;
  }
  return go('/home', { replace: true });
}
