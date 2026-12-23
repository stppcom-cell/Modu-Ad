// 아바타 그림을 '사진(JPEG)'으로 바꿔서 보여줘요.
// 이유: 일부 폰 브라우저의 어두운 모드는 그림(SVG·아이콘)의 색을 뒤집어 눈·입이 안 보여요. 사진은 덜 건드려요.
// 그래서 배경색을 직접 칠하고 아주 옅은 점무늬를 섞어요. 배경색(bg)은 나중에 아이템으로 바꿀 수 있게 따로 받아요.
const DEFAULT_BG = '#d8e5f4';
const sources = new Map();   // 읽은 그림
const photos = new Map();    // 만든 사진 (같은 것은 다시 만들지 않아요)
const keep = (map, key, value) => { if (map.size > 300) map.clear(); map.set(key, value); return value; };

function source(svg) {
  return sources.get(svg) || keep(sources, svg, (() => {
    const img = new Image();
    img.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
    return img;
  })());
}

function makePhoto(img, w, h, bg) {
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  const g = c.getContext('2d');
  g.fillStyle = bg === 'transparent' ? DEFAULT_BG : bg;
  g.fillRect(0, 0, w, h);
  const data = g.getImageData(0, 0, w, h);
  for (let i = 0; i < data.data.length; i += 4) {
    for (let k = 0; k < 3; k++) data.data[i + k] += Math.random() * 28 - 14;
  }
  g.putImageData(data, 0, 0);
  const scale = Math.min(w / img.naturalWidth, h / img.naturalHeight);   // 머리부터 신발까지 전체가 들어가게
  const dw = img.naturalWidth * scale, dh = img.naturalHeight * scale;
  g.drawImage(img, (w - dw) / 2, (h - dh) / 2, dw, dh);
  return c.toDataURL('image/jpeg', 0.9);
}

/** 아바타 SVG 글자를 사진 <img> 로 바꿔 돌려줘요. w, h = 화면에 보이는 칸 크기(px), bg = 배경색 */
export function avatarPhoto(svg, w, h, bg = DEFAULT_BG) {
  const el = document.createElement('img');
  el.alt = '아바타';
  Object.assign(el.style, { width: `${w}px`, height: `${h}px`, display: 'block', margin: '0 auto', borderRadius: 'inherit' });
  const px = Math.max(Math.min(window.devicePixelRatio || 1, 3), 240 / w);   // 너무 작으면 '아이콘'으로 여겨질 수 있어요
  const pw = Math.round(w * px), ph = Math.round(h * px);
  const key = `${pw}x${ph}|${bg}|${svg}`;
  const img = source(svg);
  const paint = () => { el.src = photos.get(key) || keep(photos, key, makePhoto(img, pw, ph, bg)); };
  if (img.complete && img.naturalWidth) paint();
  else img.addEventListener('load', paint, { once: true });
  return el;
}

/** 아바타 팩(수정 금지)이 화면에 직접 넣은 SVG 를 사진으로 바꿔 줘요 (꾸미기 화면용) */
export function replaceAvatarSvgs(root) {
  root.querySelectorAll('svg[aria-label="아바타"]').forEach((el) => {
    const w = parseFloat(el.getAttribute('width'));
    const h = parseFloat(el.getAttribute('height'));
    if (!w || !h) return;
    const photo = avatarPhoto(el.outerHTML, w, h);
    photo.style.borderRadius = '18px';
    el.replaceWith(photo);
  });
}
