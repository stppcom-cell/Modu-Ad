// 사진 업로드/주소 만들기. 사진은 "내 폴더(내 id/)"에만 올릴 수 있어요 (DB 규칙으로 강제).
import { sb } from '../lib/supabase.js';
import { state } from '../state.js';
import { makeVariants } from '../lib/image.js';

const BUCKET = 'post-images';

const uuid = () => (crypto.randomUUID ? crypto.randomUUID() : '10000000-1000-4000-8000-100000000000'.replace(/[018]/g, (c) => (c ^ (crypto.getRandomValues(new Uint8Array(1))[0] & (15 >> (c / 4)))).toString(16)));

export const publicUrl = (path) => `${state.config.SUPABASE_URL}/storage/v1/object/public/${BUCKET}/${path}`;
// 목록(피드)에서는 작은 썸네일만, 상세에서만 큰 사진을 불러와요
export const thumbPath = (path) => path.replace(/\.(webp|jpg)$/, '_t.$1');
export const thumbUrl = (path) => publicUrl(thumbPath(path));

/**
 * 사진 태그 만들기. 불러오기에 실패하면 자동으로 다른 크기(썸네일↔원본)로 한 번 더 시도하고,
 * 그래도 안 되면 깨진 그림 대신 "사진을 불러오지 못했어요" 칸을 보여줘요. (눌러서 다시 시도 가능)
 * @param {string} path  DB 에 저장된 사진 경로 (큰 사진)
 * @param {{thumb?: boolean, eager?: boolean, alt?: string}} o
 */
export function photoImg(path, { thumb = false, eager = false, alt = '' } = {}) {
  const urls = thumb ? [thumbUrl(path), publicUrl(path)] : [publicUrl(path), thumbUrl(path)];
  const img = document.createElement('img');
  let i = 0;
  img.alt = alt;
  img.decoding = 'async';
  img.loading = eager ? 'eager' : 'lazy';
  img.referrerPolicy = 'no-referrer';
  img.addEventListener('error', () => {
    i += 1;
    if (i < urls.length) { img.src = urls[i]; return; }
    img.classList.add('img-failed');
    img.alt = '사진을 불러오지 못했어요 (눌러서 다시 시도)';
    img.src = "data:image/svg+xml;utf8,%3Csvg xmlns='http://www.w3.org/2000/svg' width='400' height='300'%3E%3Crect width='400' height='300' fill='%23eef3ff'/%3E%3Ctext x='200' y='155' font-size='18' text-anchor='middle' fill='%236b7690' font-family='sans-serif'%3E사진을 불러오지 못했어요%3C/text%3E%3C/svg%3E";
    img.addEventListener('click', (e) => { if (!img.classList.contains('img-failed')) return; e.stopPropagation(); img.classList.remove('img-failed'); i = 0; img.src = `${urls[0]}?r=${Date.now()}`; }, { once: true });
  });
  img.src = urls[0];
  return img;
}

/** 사진 여러 장을 줄여서(큰 것+썸네일) 올리고, DB에 저장할 경로 목록을 돌려줘요 */
export async function uploadImages(files, onProgress) {
  const uid = state.profile.id;
  const paths = [];
  const uploaded = [];
  try {
    for (let i = 0; i < files.length; i += 1) {
      const { full, thumb, ext, mime } = await makeVariants(files[i]);
      const base = `${uid}/${uuid()}`;
      const opts = { contentType: mime, cacheControl: '31536000', upsert: false };
      const a = await sb().storage.from(BUCKET).upload(`${base}.${ext}`, full, opts);
      if (a.error) throw a.error;
      uploaded.push(`${base}.${ext}`);
      const b = await sb().storage.from(BUCKET).upload(`${base}_t.${ext}`, thumb, opts);
      if (b.error) throw b.error;
      uploaded.push(`${base}_t.${ext}`);
      paths.push(`${base}.${ext}`);
      onProgress?.(i + 1, files.length);
    }
  } catch (e) {
    await removeFiles(uploaded);   // 실패하면 이미 올린 것도 정리 (쓸모없는 파일이 용량을 차지하지 않게)
    throw e;
  }
  return paths;
}

export async function removeFiles(paths) {
  if (!paths.length) return;
  await sb().storage.from(BUCKET).remove(paths).catch(() => {});
}

export const removePostImages = (imagePaths) =>
  removeFiles(imagePaths.flatMap((p) => [p, thumbPath(p)]));
