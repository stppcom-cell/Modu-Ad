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
