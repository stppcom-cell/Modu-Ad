// 아바타 그림을 'canvas(그림판)'에 그려요.
// 이유: 삼성 인터넷의 어두운 모드는 SVG 그림의 색을 제멋대로 바꾸지만(눈·입이 안 보임), canvas 는 바꾸지 않아요.
const cache = new Map(); // 같은 그림은 다시 읽지 않아요

function load(svg) {
  let img = cache.get(svg);
  if (!img) {
    if (cache.size > 300) cache.clear();
    img = new Image();
    img.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
    cache.set(svg, img);
  }
  return img;
}

/** 아바타 SVG 글자를 canvas 로 바꿔 돌려줘요. w, h = 화면에 보이는 크기(px) */
export function avatarCanvas(svg, w, h) {
  const c = document.createElement('canvas');
  const dpr = Math.min(window.devicePixelRatio || 1, 3);
  c.width = Math.round(w * dpr);
  c.height = Math.round(h * dpr);
  Object.assign(c.style, { width: `${w}px`, height: `${h}px`, display: 'block', margin: '0 auto' });
  c.setAttribute('role', 'img');
  c.setAttribute('aria-label', '아바타');
  const img = load(svg);
  const paint = () => c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
  if (img.complete && img.naturalWidth) paint();
  else img.addEventListener('load', paint, { once: true });
  return c;
}

/** 아바타 팩(수정 금지)이 화면에 직접 넣은 SVG 를 canvas 로 바꿔 줘요 (꾸미기 화면용) */
export function replaceAvatarSvgs(root) {
  root.querySelectorAll('svg[aria-label="아바타"]').forEach((el) => {
    const w = parseFloat(el.getAttribute('width'));
    const h = parseFloat(el.getAttribute('height'));
    if (w && h) el.replaceWith(avatarCanvas(el.outerHTML, w, h));
  });
}
