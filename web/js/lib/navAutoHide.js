// 아래 메뉴 자동 숨김(폰/태블릿): 화면을 아래로 내리면 메뉴가 사라져서 화면이 길게 보이고,
// 맨 위로 올리면 다시 나타나요. (PC 왼쪽 메뉴는 그대로)
const TOP_PX = 12;   // 이 정도(px) 이하면 "맨 위"로 봐요

export function setupNavAutoHide() {
  const body = document.body;
  let ticking = false;
  const update = () => {
    ticking = false;
    body.classList.toggle('nav-hidden', (window.scrollY || document.documentElement.scrollTop || 0) > TOP_PX);
  };
  const onScroll = () => { if (!ticking) { ticking = true; requestAnimationFrame(update); } };
  window.addEventListener('scroll', onScroll, { passive: true });
  window.addEventListener('hashchange', () => setTimeout(update, 60));   // 화면이 바뀌면 다시 계산
  update();
}
