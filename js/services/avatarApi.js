// 아바타 서버 통신: 가격표 / 내 보유 아이템 / 구매 / 저장 / (관리자) 가격 변경
// 모든 검사(포인트 부족, 사지 않은 유료 아이템, 관리자 확인)는 서버(DB)가 해요. 여기는 요청만 보내요.
import { sb } from '../lib/supabase.js';
import { state } from '../state.js';

const AS = () => window.AvatarSystem;

/** 서버 가격표를 아바타 팩에 반영 (관리자가 바꾼 가격이 화면에도 똑같이 보이도록). 팩 파일 자체는 건드리지 않아요 */
export async function loadPrices() {
  const { data, error } = await sb().from('avatar_items').select('id,price');
  if (error) throw error;
  const price = new Map((data || []).map((r) => [r.id, r.price]));
  AS().CATALOG.forEach((it) => { if (price.has(it.id)) it.price = price.get(it.id); });
}

/** 내가 산 아이템 id 목록 */
export async function loadOwned() {
  const { data, error } = await sb().from('user_items').select('item_id');
  if (error) throw error;
  return (data || []).map((r) => r.item_id);
}

/** 아이템 1개 구매 → 남은 포인트 */
export async function buyItem(id) {
  const { data, error } = await sb().rpc('buy_item', { p_item: id });
  if (error) throw error;
  return data;
}

/** 내 아바타 저장 (바뀐 한 줄만 저장) */
export async function saveAvatar(avatar) {
  const { error } = await sb().from('user_avatars').upsert({ user_id: state.profile.id, state: avatar });
  if (error) throw error;
}

/** (관리자) 아이템 가격 변경 */
export async function setItemPrice(id, price) {
  const { error } = await sb().rpc('set_item_price', { p_item: id, p_price: price });
  if (error) throw error;
}
