// 사진 자동 리사이징·압축 (업로드 "전에" 폰/PC 안에서 처리 → 서버 저장공간과 전송 데이터 절약)
// - 원본(수 MB) → 긴 변 1080px, WebP 약 70% 품질 (보통 60~120KB)
// - 목록용 썸네일 320px (보통 8~15KB)  → 피드에서는 썸네일만 불러와서 데이터 사용량이 크게 줄어요
// - 다시 그려 저장하므로 사진 속 GPS 위치 정보(EXIF)가 자동으로 지워져요 (개인정보 보호)

export const FULL = { maxEdge: 1080, quality: 0.72 };
export const THUMB = { maxEdge: 320, quality: 0.65 };
const MAX_BYTES = 480 * 1024; // 서버 제한(500KB) 아래로

const toBlob = (canvas, type, q) => new Promise((res) => canvas.toBlob(res, type, q));

async function encode(bitmap, { maxEdge, quality }, mime) {
  let edge = maxEdge;
  let q = quality;
  for (let i = 0; i < 6; i += 1) {
    const scale = Math.min(1, edge / Math.max(bitmap.width, bitmap.height));
    const w = Math.max(1, Math.round(bitmap.width * scale));
    const hgt = Math.max(1, Math.round(bitmap.height * scale));
    const canvas = document.createElement('canvas');
    canvas.width = w;
    canvas.height = hgt;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#fff';
    ctx.fillRect(0, 0, w, hgt);
    ctx.drawImage(bitmap, 0, 0, w, hgt);
    const blob = await toBlob(canvas, mime, q);
    if (blob && blob.size <= MAX_BYTES) return blob;
    edge = Math.round(edge * 0.85);
    q = Math.max(0.4, q - 0.08);
  }
  throw new Error('image_too_big');
}

/** 사진 한 장 → { full, thumb, ext } */
export async function makeVariants(file) {
  if (!file || !file.type.startsWith('image/')) throw new Error('not_image');
  if (file.size > 25 * 1024 * 1024) throw new Error('image_too_big');
  let bitmap;
  try {
    bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' });
  } catch {
    throw new Error('image_decode_failed');
  }
  try {
    // WebP 지원 확인 (지원 안 하면 JPEG)
    const probe = document.createElement('canvas');
    probe.width = probe.height = 1;
    const webp = (await toBlob(probe, 'image/webp', 0.5))?.type === 'image/webp';
    const mime = webp ? 'image/webp' : 'image/jpeg';
    const ext = webp ? 'webp' : 'jpg';
    const full = await encode(bitmap, FULL, mime);
    const thumb = await encode(bitmap, THUMB, mime);
    return { full, thumb, ext, mime };
  } finally {
    bitmap.close?.();
  }
}

/** 미리보기용 임시 주소 (화면에서 지울 때 revoke 해 주세요) */
export const previewUrl = (blob) => URL.createObjectURL(blob);
